import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'pm3_output_parser.dart';

/// 命令执行结果
class Pm3CommandResult {
  final String command;
  final List<String> lines;
  final bool timedOut;
  final bool cancelled;
  final bool processExited;

  const Pm3CommandResult({
    required this.command,
    required this.lines,
    this.timedOut = false,
    this.cancelled = false,
    this.processExited = false,
  });

  String get fullText => lines.join('\n');
}

/// 先礼后兵终止结果
class TerminateCommandResult {
  final bool gracefulExited;
  final bool reconnected;
  final int attemptsUsed;

  const TerminateCommandResult({
    required this.gracefulExited,
    required this.reconnected,
    this.attemptsUsed = 0,
  });
}

/// Proxmark3.exe 子进程通信服务
///
/// 通过常驻子进程 + stdin/stdout/stderr 管道交互：
/// - 启动环境变量与官方 setup.bat / pm3.bat 完全对齐（HOME / QT_PLUGIN_PATH / PATH / MSYSTEM）
/// - 工作目录固定设为 proxmark3.exe 所在目录
/// - 支持实时流式回调每一行输出（stdout & stderr 独立捕获）
/// - 连接失败时完整保留进程原始报错文本与退出码，供界面直接展示
class Pm3ProcessService {
  Process? _process;
  StreamSubscription<String>? _stdoutSub;
  StreamSubscription<String>? _stderrSub;

  final StreamController<String> _rawLineController =
      StreamController<String>.broadcast();
  Stream<String> get rawLineStream => _rawLineController.stream;

  bool _isConnected = false;
  bool get isConnected => _isConnected;

  String? _connectedPort;
  String? get connectedPort => _connectedPort;

  String? _clientPath;
  String? get clientPath => _clientPath;

  String? _lastConnectError;
  String? get lastConnectError => _lastConnectError;

  List<String> _lastConnectRawLines = [];
  List<String> get lastConnectRawLines => List.unmodifiable(_lastConnectRawLines);

  bool _commandInFlight = false;
  bool get isBusy => _commandInFlight;

  Completer<Pm3CommandResult>? _currentCompleter;
  List<String> _currentLines = [];
  String _currentCommand = '';
  void Function(String line)? _currentLineCallback;
  String? _currentSentinel;
  Timer? _timeoutTimer;

  /// 自动定位内置或同级目录的 proxmark3.exe
  static Future<String?> findDefaultClientPath() async {
    final exeDir = p.dirname(Platform.resolvedExecutable);
    final candidates = [
      p.join(exeDir, 'pm3_client', 'proxmark3.exe'),
      p.join(exeDir, 'proxmark3.exe'),
      p.join(Directory.current.path, 'pm3_client', 'proxmark3.exe'),
      p.join(Directory.current.path, 'proxmark3.exe'),
    ];
    for (final path in candidates) {
      if (await File(path).exists()) {
        return path;
      }
    }
    return null;
  }

  /// 构造与官方 setup.bat 完全一致的子进程环境变量
  static Map<String, String> buildClientEnvironment(String workingDir) {
    final env = Map<String, String>.from(Platform.environment);
    final homeDir = workingDir.endsWith(r'\') ? workingDir : '$workingDir\\';
    final libsDir = p.join(workingDir, 'libs');
    final libsSlash = libsDir.endsWith(r'\') ? libsDir : '$libsDir\\';
    final shellDir = p.join(libsDir, 'shell');
    final shellSlash = shellDir.endsWith(r'\') ? shellDir : '$shellDir\\';

    final existingPath = env['PATH'] ?? env['Path'] ?? '';
    final mergedPath = '$workingDir;$libsSlash;$shellSlash;$existingPath';

    env['HOME'] = homeDir;
    env['QT_PLUGIN_PATH'] = libsSlash;
    env['QT_QPA_PLATFORM_PLUGIN_PATH'] = libsSlash;
    env['PATH'] = mergedPath;
    env['MSYSTEM'] = 'MINGW64';
    return env;
  }

  /// 启动 proxmark3.exe 并连接到指定 COM 口
  Future<bool> connect({
    required String port,
    String? customClientPath,
    void Function(String line)? onLogLine,
    Duration timeout = const Duration(seconds: 12),
  }) async {
    await disconnect();
    _lastConnectError = null;
    _lastConnectRawLines = [];

    final exePath = customClientPath ?? await findDefaultClientPath();
    if (exePath == null || !await File(exePath).exists()) {
      _lastConnectError =
          '未找到 proxmark3.exe，请确认程序目录包含 pm3_client\\proxmark3.exe 或在设置中指定路径。';
      throw Exception(_lastConnectError);
    }

    _clientPath = exePath;
    final workingDir = p.dirname(exePath);
    final env = buildClientEnvironment(workingDir);

    // 与官方 pm3.bat / setup.bat 对齐：工作目录设为 exe 所在目录，注入 libs/shell PATH 与 HOME
    _process = await Process.start(
      exePath,
      ['-p', port, '-f', '--incognito'],
      workingDirectory: workingDir,
      environment: env,
      mode: ProcessStartMode.normal,
      runInShell: false,
    );

    final initCompleter = Completer<bool>();
    final List<String> bootLines = [];
    final List<String> errorLines = [];
    int? exitCodeObserved;
    bool probeSent = false;
    final bootToken = '__PM3_BOOT_OK_${DateTime.now().microsecondsSinceEpoch}__';

    void sendBootProbe() {
      if (probeSent || _process == null || initCompleter.isCompleted) return;
      probeSent = true;
      try {
        _process!.stdin.writeln('rem $bootToken');
        unawaited(_process!.stdin.flush());
      } catch (_) {}
    }

    void completeWithDelay(bool success) {
      if (initCompleter.isCompleted) return;
      if (success) {
        initCompleter.complete(true);
      } else {
        // 留 150ms 让同一批 stderr/stdout 行全部冲刷进来，便于完整展示原始报错
        Future.delayed(const Duration(milliseconds: 150), () {
          if (!initCompleter.isCompleted) {
            initCompleter.complete(false);
          }
        });
      }
    }

    void handleLine(String rawLine, bool isErr) {
      final subLines = rawLine.split('\r');
      for (final sub in subLines) {
        final clean = Pm3OutputParser.stripAnsi(sub);
        if (clean.trim().isEmpty) continue;

        final display = isErr ? '[stderr] $clean' : clean;
        _rawLineController.add(display);
        onLogLine?.call(display);

        // 连接握手阶段
        if (!initCompleter.isCompleted) {
          bootLines.add(display);
          final lower = clean.toLowerCase();

          // 1. 收到探活哨兵回显 -> 确认双向通道已完全就绪
          if (clean.contains(bootToken)) {
            completeWithDelay(true);
            return;
          }

          // 2. 明确的致命错误特征
          final isFatal = isErr ||
              lower.contains('[!!]') ||
              lower.contains('[!] error') ||
              lower.contains('error: invalid serial port') ||
              lower.contains('error: cannot open') ||
              lower.contains('error: cannot communicate') ||
              lower.contains('failed to open') ||
              lower.contains('capabilities structure version') ||
              lower.contains('no port');
          if (isFatal) {
            errorLines.add(clean);
            if (lower.contains('error:') ||
                lower.contains('cannot communicate') ||
                lower.contains('invalid serial port') ||
                lower.contains('cannot open')) {
              completeWithDelay(false);
            }
            continue;
          }

          // 3. 看到串口已打开或已建立 USB-CDC 通信，立即发送哨兵确认交互就绪
          if (lower.contains('communicating with pm3') ||
              lower.contains('pm3 -->') ||
              lower.contains('[usb')) {
            sendBootProbe();
          }
        }

        // 正在执行命令时的行分发
        if (_currentCompleter != null && !_currentCompleter!.isCompleted) {
          if (_currentSentinel != null &&
              _isSentinelCompletionLine(clean, _currentSentinel!)) {
            _finishCurrentCommand();
            return;
          }
          _currentLines.add(clean);
          _currentLineCallback?.call(clean);
        }
      }
    }

    final stdoutBuf = StringBuffer();
    final stderrBuf = StringBuffer();

    void handleChunk(String chunk, StringBuffer buf, bool isErr) {
      buf.write(chunk);
      final text = buf.toString();
      final lastSep = text.lastIndexOf(RegExp(r'[\r\n]'));
      if (lastSep == -1) return;
      final ready = text.substring(0, lastSep);
      final remainder = text.substring(lastSep + 1);
      buf.clear();
      buf.write(remainder);
      for (final sub in ready.split(RegExp(r'\r\n|\n|\r'))) {
        handleLine(sub, isErr);
      }
    }

    _stdoutSub = _process!.stdout
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(
          (chunk) => handleChunk(chunk, stdoutBuf, false),
          onDone: () {
            if (stdoutBuf.isNotEmpty) {
              handleLine(stdoutBuf.toString(), false);
              stdoutBuf.clear();
            }
            _handleProcessExit();
          },
        );

    _stderrSub = _process!.stderr
        .transform(const Utf8Decoder(allowMalformed: true))
        .listen(
          (chunk) => handleChunk(chunk, stderrBuf, true),
          onDone: () {
            if (stderrBuf.isNotEmpty) {
              handleLine(stderrBuf.toString(), true);
              stderrBuf.clear();
            }
          },
        );

    // 监听进程意外退出（包括 DLL 缺失 -1073741515、串口拒绝访问、固件不匹配等）
    unawaited(_process!.exitCode.then((code) {
      exitCodeObserved = code;
      if (!initCompleter.isCompleted) {
        completeWithDelay(false);
      }
      _handleProcessExit();
    }));

    // 兜底：若 1.2 秒后进程仍存活且未收到明确成功/失败，主动发送探活哨兵
    final bootTimer = Timer(const Duration(milliseconds: 1200), () {
      sendBootProbe();
    });

    final timeoutGuard = Timer(timeout, () {
      if (!initCompleter.isCompleted) {
        errorLines.add('等待 proxmark3.exe 握手超时（${timeout.inSeconds} 秒）');
        initCompleter.complete(false);
      }
    });

    final ok = await initCompleter.future;
    bootTimer.cancel();
    timeoutGuard.cancel();

    _lastConnectRawLines = List.unmodifiable(bootLines);

    if (ok) {
      _isConnected = true;
      _connectedPort = port;
      _lastConnectError = null;
    } else {
      _lastConnectError = _formatConnectFailure(
        port: port,
        exitCode: exitCodeObserved,
        errorLines: errorLines,
        bootLines: bootLines,
      );
      await disconnect();
    }
    return ok;
  }

  static String _formatConnectFailure({
    required String port,
    required int? exitCode,
    required List<String> errorLines,
    required List<String> bootLines,
  }) {
    final buf = StringBuffer('连接 $port 失败');
    if (exitCode != null) {
      if (exitCode == -1073741515 || exitCode == 0xC0000135) {
        buf.write('（进程退出码 0xC0000135：缺少运行所需的 DLL，请检查 pm3_client\\libs 目录是否完整）');
      } else {
        buf.write('（进程退出码 $exitCode）');
      }
    }

    final details = errorLines.isNotEmpty
        ? errorLines
        : bootLines.where((l) => l.trim().isNotEmpty).toList();
    if (details.isNotEmpty) {
      // 保留完整关键原始输出（最多 16 行），便于排查不同主机驱动/USB 差异
      final snippet = details.take(16).join('\n');
      buf.write('\n原始输出：\n$snippet');
    } else {
      buf.write('（proxmark3.exe 未输出任何内容即退出，请确认串口未被其他程序占用）');
    }
    return buf.toString();
  }

  /// 执行一条 PM3 命令并实时回调每一行输出
  Future<Pm3CommandResult> runCommand(
    String command, {
    void Function(String line)? onLine,
    Duration timeout = const Duration(seconds: 60),
  }) async {
    if (!_isConnected || _process == null) {
      throw StateError('设备未连接，无法执行命令: $command');
    }
    if (_commandInFlight) {
      throw StateError('上一条命令仍在执行中，请稍候。');
    }

    _commandInFlight = true;
    _currentCommand = command;
    _currentLines = [];
    _currentLineCallback = onLine;
    final token = '__PM3_DONE_${DateTime.now().microsecondsSinceEpoch}__';
    _currentSentinel = token;
    final completer = Completer<Pm3CommandResult>();
    _currentCompleter = completer;

    _timeoutTimer = Timer(timeout, () {
      if (!completer.isCompleted) {
        _finishCurrentCommand(timedOut: true);
      }
    });

    try {
      _process!.stdin.write('$command\nrem $token\n');
      await _process!.stdin.flush();
    } catch (e) {
      _timeoutTimer?.cancel();
      _commandInFlight = false;
      _currentCompleter = null;
      rethrow;
    }

    return completer.future;
  }

  /// 向正在运行的子进程写入一行 stdin 输入（用于交互式命令）
  Future<void> sendStdinLine(String input) async {
    if (!_isConnected || _process == null) return;
    _process!.stdin.writeln(input);
    await _process!.stdin.flush();
    _rawLineController.add('> $input');
  }

  /// 向正在运行的子进程发送回车（退出 hf tune / lf tune 等持续监测模式）
  /// 若 800ms 内进程未因 stdin 回车退出，则复用统一的强杀进程树 + 快速重连路径。
  Future<void> sendEnter() async {
    if (!_isConnected || _process == null) return;
    try {
      _process!.stdin.write('\r\n');
      await _process!.stdin.flush();
    } catch (_) {}
    _rawLineController.add('> [Enter]');

    for (int i = 0; i < 8; i++) {
      if (!_commandInFlight) return;
      await Future.delayed(const Duration(milliseconds: 100));
    }

    if (_commandInFlight) {
      await forceKillProcess(reconnect: true);
    }
  }

  /// 默认重连退避间隔：4 次共 4.0 秒，兼容不同 Windows 主机 USB CDC 驱动释放串口的延迟差异
  static const List<Duration> defaultReconnectDelays = [
    Duration(milliseconds: 500),
    Duration(milliseconds: 800),
    Duration(milliseconds: 1200),
    Duration(milliseconds: 1500),
  ];

  /// 通用串口重连重试辅助（支持测试注入延迟列表与连接回调）
  static Future<({bool ok, int attempts})> reconnectWithRetry({
    required Future<bool> Function() attemptConnect,
    List<Duration> delays = defaultReconnectDelays,
  }) async {
    for (var i = 0; i < delays.length; i++) {
      await Future.delayed(delays[i]);
      try {
        if (await attemptConnect()) {
          return (ok: true, attempts: i + 1);
        }
      } catch (_) {}
    }
    return (ok: false, attempts: delays.length);
  }

  /// 两段式「先礼后兵」终止当前运行中的命令：
  /// 1. 先发送换行尝试让 proxmark3.exe 自行退出当前模式并保持会话不断连（等待 1.5 秒）
  /// 2. 若 1.5 秒内仍未结束，则自动降级为 taskkill /F /T /PID 进程树强杀 + 多次退避重连
  Future<TerminateCommandResult> gracefulThenForceTerminate({
    Duration gracefulTimeout = const Duration(milliseconds: 1500),
  }) async {
    if (!_commandInFlight) {
      return const TerminateCommandResult(
        gracefulExited: true,
        reconnected: true,
      );
    }

    if (_isConnected && _process != null) {
      try {
        _process!.stdin.write('\r\n');
        await _process!.stdin.flush();
      } catch (_) {}
      _rawLineController.add('> [尝试正常退出命令]');

      final steps = (gracefulTimeout.inMilliseconds / 100).ceil().clamp(1, 30);
      for (int i = 0; i < steps; i++) {
        if (!_commandInFlight) {
          return TerminateCommandResult(
            gracefulExited: true,
            reconnected: _isConnected,
          );
        }
        await Future.delayed(const Duration(milliseconds: 100));
      }
    }

    final ok = await forceKillProcess(reconnect: true);
    return TerminateCommandResult(
      gracefulExited: false,
      reconnected: ok,
      attemptsUsed: defaultReconnectDelays.length,
    );
  }

  /// 强制终止当前正在运行的 proxmark3.exe 进程树（taskkill /F /T /PID）
  /// 终止后按退避间隔多次重试重连同一串口，给慢速 USB 驱动足够时间释放句柄。
  Future<bool> forceKillProcess({bool reconnect = true}) async {
    final port = _connectedPort;
    final client = _clientPath;
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    if (_currentCompleter != null && !_currentCompleter!.isCompleted) {
      _finishCurrentCommand(cancelled: true);
    }
    await _killProcessTree();
    _isConnected = false;
    _connectedPort = null;
    _commandInFlight = false;

    if (reconnect && port != null) {
      final res = await reconnectWithRetry(
        attemptConnect: () => connect(port: port, customClientPath: client),
      );
      return res.ok;
    }
    return false;
  }

  /// 通过 Windows taskkill /F /T /PID 彻底终止主进程及全部子进程，并等待句柄释放
  Future<void> _killProcessTree() async {
    final proc = _process;
    final pid = proc?.pid;
    _process = null;

    await _stdoutSub?.cancel();
    await _stderrSub?.cancel();
    _stdoutSub = null;
    _stderrSub = null;

    if (pid != null) {
      if (Platform.isWindows) {
        try {
          await Process.run(
            'taskkill',
            ['/F', '/T', '/PID', '$pid'],
            stdoutEncoding: const Utf8Codec(allowMalformed: true),
            stderrEncoding: const Utf8Codec(allowMalformed: true),
          ).timeout(const Duration(seconds: 3));
        } catch (_) {}
      }
      try {
        proc?.kill(ProcessSignal.sigkill);
      } catch (_) {}
      try {
        await proc?.exitCode.timeout(const Duration(milliseconds: 1200));
      } catch (_) {}
    }
  }

  /// 区分“回显的输入命令行 (`pm3 --> rem __PM3_DONE__`)”与“实际执行后的输出 (`remark: __PM3_DONE__`)”
  static bool _isSentinelCompletionLine(String clean, String token) {
    if (!clean.contains(token)) return false;
    // 跳过 readline 回显的命令行本身
    if (clean.contains('pm3 -->') || clean.trimLeft().startsWith('rem ')) {
      return false;
    }
    return clean.contains('remark: $token') || clean.trim() == token;
  }

  /// 取消当前正在执行的耗时命令（先尝试发送回车，超时后自动强杀并退避重连）
  Future<void> abortCurrentCommand() async {
    if (!_commandInFlight || _currentCompleter == null) return;
    await gracefulThenForceTerminate();
  }

  void _finishCurrentCommand({
    bool timedOut = false,
    bool cancelled = false,
    bool processExited = false,
  }) {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    final completer = _currentCompleter;
    final result = Pm3CommandResult(
      command: _currentCommand,
      lines: List.unmodifiable(_currentLines),
      timedOut: timedOut,
      cancelled: cancelled,
      processExited: processExited,
    );
    _currentCompleter = null;
    _currentLineCallback = null;
    _currentSentinel = null;
    _commandInFlight = false;
    if (completer != null && !completer.isCompleted) {
      completer.complete(result);
    }
  }

  void _handleProcessExit() {
    _isConnected = false;
    _connectedPort = null;
    if (_currentCompleter != null && !_currentCompleter!.isCompleted) {
      _finishCurrentCommand(processExited: true);
    }
  }

  Future<void> disconnect() async {
    _timeoutTimer?.cancel();
    _timeoutTimer = null;
    if (_currentCompleter != null && !_currentCompleter!.isCompleted) {
      _finishCurrentCommand(cancelled: true);
    }
    final proc = _process;
    if (proc != null) {
      try {
        proc.stdin.writeln('exit');
        await proc.stdin.flush();
        await proc.exitCode.timeout(const Duration(milliseconds: 400));
      } catch (_) {}
    }
    await _killProcessTree();
    _isConnected = false;
    _connectedPort = null;
    _commandInFlight = false;
  }

  void dispose() {
    unawaited(disconnect());
    _rawLineController.close();
  }
}

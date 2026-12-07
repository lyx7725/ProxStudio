import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/attack_progress.dart';
import '../models/com_port_info.dart';
import '../models/dump_snapshot.dart';
import '../models/key_entry.dart';
import '../models/mifare_card.dart';
import '../models/operation_log_entry.dart';
import '../models/pipeline_model.dart';
import '../models/pm3_command_spec.dart';
import '../models/terminal_line.dart';
import '../services/dump_file_service.dart';
import '../services/key_store_service.dart';
import '../services/pm3_command_registry.dart';
import '../services/pm3_output_parser.dart';
import '../services/pm3_process_service.dart';
import '../services/serial_port_service.dart';
import '../theme/app_theme.dart';

class ToastMessage {
  final String text;
  final bool isError;
  final DateTime createdAt;

  ToastMessage({
    required this.text,
    this.isError = false,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();
}

class Pm3Provider extends ChangeNotifier {
  static const String _prefClientPathKey = 'pm3_gui_custom_client_path';
  static const String _prefLastPortKey = 'pm3_gui_last_port';
  static const String _prefThemeModeKey = 'pm3_gui_theme_mode_v1';
  static const String _prefUiFontKey = 'pm3_gui_ui_font_v1';
  static const String _prefCmdListWidthKey = 'pm3_gui_cmd_list_width_v1';
  static const String _prefCmdDetailRatioKey = 'pm3_gui_cmd_detail_ratio_v1';
  static const String _prefPipelineLeftWKey = 'pm3_gui_pipeline_left_w_v1';
  static const String _prefDiffLeftWKey = 'pm3_gui_diff_left_w_v1';
  static const String _prefLfOutputHKey = 'pm3_gui_lf_output_h_v1';
  static const String _prefHfOutputHKey = 'pm3_gui_hf_output_h_v1';
  static const String _prefSidePanelWKey = 'pm3_gui_side_panel_w_v1';
  static const String _prefSidePanelOpenKey = 'pm3_gui_side_panel_open_v1';
  static const String _prefBottomPanelHKey = 'pm3_gui_bottom_panel_h_v1';
  static const String _prefActivityIdxKey = 'pm3_gui_activity_idx_v1';
  static const String _prefFavCmdsKey = 'pm3_gui_fav_commands_v1';
  static const String _prefRecentPortsKey = 'pm3_gui_recent_ports_v1';
  static const String _prefPipelinesKey = 'pm3_gui_pipelines_v1';
  static const String _prefSnapshotsKey = 'pm3_gui_dump_snapshots_v1';
  static const String appVersion = 'v1.0.0';
  static const String githubRepoUrl = 'https://github.com/lyx7725/ProxStudio';

  final Pm3ProcessService _pm3 = Pm3ProcessService();
  final KeyStoreService _keyStore = KeyStoreService();

  // --- 主题与字体设?---
  ThemeMode themeMode = ThemeMode.system;
  UiFontChoice uiFont = UiFontChoice.systemDefault;
  double commandListWidth = 380.0;
  double commandDetailRatio = 0.55;
  double pipelineLeftWidth = 300.0;
  double diffLeftWidth = 300.0;
  double lfOutputHeight = 200.0;
  double hfOutputHeight = 240.0;

  // --- VS Code 工作台布屢状?---
  double sidePanelWidth = 280.0;
  bool sidePanelOpen = true;
  double bottomPanelHeight = 180.0;
  bool bottomPanelOpen = false;
  int activeActivityIndex = 1; // 默认聚焦 Mifare 工作台
  Map<String, String> lastStructuredSummary = {};

  // --- 连接与设备状?---
  List<ComPortInfo> ports = [];
  String? selectedPort;
  bool isScanningPorts = false;
  bool isConnecting = false;
  bool get isConnected => _pm3.isConnected;
  String? get connectedPort => _pm3.connectedPort;
  String? customClientPath;
  String? detectedClientPath;
  String? firmwareVersion;

  // --- 耗时操作视觉反馈 ---
  bool isBusy = false;
  String busyMessage = '';
  double? busyProgress;

  // --- 卡片与扇区状?---
  MifareCard card = MifareCard.empty();
  int selectedSectorIndex = 0;

  // --- 破解攻击状?---
  AttackProgress attackProgress = const AttackProgress();

  // --- 密钥?---
  List<KeyEntry> keys = [];

  // --- 命令中心 / 收藏?/ 朢近设?/ 批处?/ 历史快照 ---
  List<Pm3CommandSpec> commandCatalog = [];
  bool isLoadingCatalog = false;
  List<String> favoriteCommands = [];
  List<String> recentConnectedPorts = [];
  List<PipelineWorkflow> savedWorkflows = [];
  List<DumpSnapshot> dumpSnapshots = [];
  Pm3CommandSpec? pendingCommandToOpen;
  int requestedNavIndex = 0;

  // --- 操作日志 & 终端日志 ---
  final List<OperationLogEntry> operationLogs = [];
  final List<TerminalLine> terminalLines = [];
  final List<String> commandHistory = [];

  // --- 右下?Toast 提示 ---
  ToastMessage? activeToast;
  Timer? _toastTimer;

  // --- 状提?错误 ---
  String? lastError;
  String? lastSuccess;

  StreamSubscription<String>? _rawLineSub;

  Pm3Provider() {
    _rawLineSub = _pm3.rawLineStream.listen((line) {
      _appendTerminal(TerminalLineKind.stdout, line);
      final parsedFw = Pm3OutputParser.parseFirmwareVersion([line]);
      if (parsedFw != null && parsedFw != firmwareVersion) {
        firmwareVersion = parsedFw;
        notifyListeners();
      }
    });
  }

  Future<void> init() async {
    final prefs = await SharedPreferences.getInstance();
    customClientPath = prefs.getString(_prefClientPathKey);
    final lastPort = prefs.getString(_prefLastPortKey);
    final savedTheme = prefs.getString(_prefThemeModeKey);
    themeMode = switch (savedTheme) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
    final savedFont = prefs.getString(_prefUiFontKey);
    uiFont = UiFontChoice.values.firstWhere(
      (e) => e.name == savedFont,
      orElse: () => UiFontChoice.systemDefault,
    );
    final savedCmdW = prefs.getDouble(_prefCmdListWidthKey);
    if (savedCmdW != null && savedCmdW >= 260 && savedCmdW <= 680) {
      commandListWidth = savedCmdW;
    }
    final savedCmdRatio = prefs.getDouble(_prefCmdDetailRatioKey);
    if (savedCmdRatio != null && savedCmdRatio >= 0.2 && savedCmdRatio <= 0.8) {
      commandDetailRatio = savedCmdRatio;
    }
    final savedPipeW = prefs.getDouble(_prefPipelineLeftWKey);
    if (savedPipeW != null && savedPipeW >= 240 && savedPipeW <= 540) {
      pipelineLeftWidth = savedPipeW;
    }
    final savedDiffW = prefs.getDouble(_prefDiffLeftWKey);
    if (savedDiffW != null && savedDiffW >= 240 && savedDiffW <= 540) {
      diffLeftWidth = savedDiffW;
    }
    final savedLfH = prefs.getDouble(_prefLfOutputHKey);
    if (savedLfH != null && savedLfH >= 120 && savedLfH <= 560) {
      lfOutputHeight = savedLfH;
    }
    final savedHfH = prefs.getDouble(_prefHfOutputHKey);
    if (savedHfH != null && savedHfH >= 120 && savedHfH <= 560) {
      hfOutputHeight = savedHfH;
    }
    final savedSideW = prefs.getDouble(_prefSidePanelWKey);
    if (savedSideW != null && savedSideW >= 200 && savedSideW <= 520) {
      sidePanelWidth = savedSideW;
    }
    sidePanelOpen = prefs.getBool(_prefSidePanelOpenKey) ?? true;
    final savedBottomH = prefs.getDouble(_prefBottomPanelHKey);
    if (savedBottomH != null && savedBottomH >= 100 && savedBottomH <= 480) {
      bottomPanelHeight = savedBottomH;
    }
    activeActivityIndex =
        (prefs.getInt(_prefActivityIdxKey) ?? 1).clamp(0, 8);

    detectedClientPath = await Pm3ProcessService.findDefaultClientPath();
    keys = await _keyStore.loadKeys();
    favoriteCommands = prefs.getStringList(_prefFavCmdsKey) ?? [];
    recentConnectedPorts = prefs.getStringList(_prefRecentPortsKey) ?? [];
    _loadWorkflowsAndSnapshots(prefs);

    await refreshPorts(preferredPort: lastPort);
    _recordLog('系统', '初始化完', '已加 ${keys.length} 条密', OperationLogStatus.info);
    notifyListeners();

    // 后台异步加载完整官方命令树（不阻塞首屏启动）
    unawaited(refreshCommandCatalog());
  }

  void _loadWorkflowsAndSnapshots(SharedPreferences prefs) {
    final rawWf = prefs.getString(_prefPipelinesKey);
    if (rawWf != null && rawWf.isNotEmpty) {
      try {
        final list = jsonDecode(rawWf) as List<dynamic>;
        savedWorkflows = list
            .whereType<Map<String, dynamic>>()
            .map(PipelineWorkflow.fromJson)
            .toList();
      } catch (_) {}
    }
    if (savedWorkflows.isEmpty) {
      savedWorkflows = [
        const PipelineWorkflow(
          id: 'builtin_m1_full',
          name: 'M1 卡标准全流程（读卡→验密→全卡读取）',
          steps: [
            PipelineStep(id: 's1', kind: PipelineStepKind.readCardInfo),
            PipelineStep(id: 's2', kind: PipelineStepKind.verifyKeys),
            PipelineStep(id: 's3', kind: PipelineStepKind.readAllSectors),
          ],
        ),
      ];
    }

    final rawSnaps = prefs.getString(_prefSnapshotsKey);
    if (rawSnaps != null && rawSnaps.isNotEmpty) {
      try {
        final list = jsonDecode(rawSnaps) as List<dynamic>;
        dumpSnapshots = list
            .whereType<Map<String, dynamic>>()
            .map(DumpSnapshot.fromJson)
            .toList();
      } catch (_) {}
    }
  }

  Future<void> refreshCommandCatalog() async {
    final exe = effectiveClientPath;
    if (exe == null) return;
    isLoadingCatalog = true;
    notifyListeners();
    try {
      commandCatalog = await Pm3CommandRegistry.loadFromClient(exe);
      _recordLog(
        '命令中心',
        '索引官方命令',
        '共解 ${commandCatalog.length} 条命',
        OperationLogStatus.info,
      );
    } catch (_) {
    } finally {
      isLoadingCatalog = false;
      notifyListeners();
    }
  }

  Future<void> toggleFavoriteCommand(String fullCmd) async {
    if (favoriteCommands.contains(fullCmd)) {
      favoriteCommands = favoriteCommands.where((c) => c != fullCmd).toList();
      showToast('已从侧边栏取消收藏：$fullCmd');
    } else {
      favoriteCommands = [...favoriteCommands, fullCmd];
      showToast('已收藏到侧边栏：$fullCmd');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_prefFavCmdsKey, favoriteCommands);
    notifyListeners();
  }

  /// 执行任意命令并返回完整结果（供命令中心LF/HF 工作台使用）
  Future<Pm3CommandResult?> executeCommandWithResult(
    String rawCommand, {
    String category = '命令',
    String actionName = '执行命令',
    void Function(String line)? onLine,
    Duration timeout = const Duration(seconds: 45),
  }) async {
    final cmd = rawCommand.trim();
    if (cmd.isEmpty) return null;
    if (!commandHistory.contains(cmd)) {
      commandHistory.add(cmd);
    }
    _appendTerminal(TerminalLineKind.command, cmd);

    if (!isConnected) {
      _appendTerminal(TerminalLineKind.stderr, '设备未连接，请先连接 Proxmark3');
      showToast('执行失败：设备未连接', isError: true);
      return null;
    }

    _setBusy(true, '正在执行: $cmd');
    if (!bottomPanelOpen) {
      bottomPanelOpen = true;
      notifyListeners();
    }
    lastStructuredSummary = {};
    try {
      final res = await _pm3.runCommand(
        cmd,
        onLine: onLine,
        timeout: timeout,
      );
      lastStructuredSummary = Pm3CommandRegistry.extractStructuredSummary(res.lines);
      _recordLog(category, actionName, cmd, OperationLogStatus.success);
      showToast(
        res.cancelled
            ? '命令已中断：$cmd'
            : (res.timedOut ? '命令执行超时：$cmd' : '命令执行完成：$cmd'),
        isError: res.timedOut,
      );
      return res;
    } catch (e) {
      _appendTerminal(TerminalLineKind.stderr, '执行异常: $e');
      _recordLog(category, actionName, '$cmd ($e)', OperationLogStatus.failed);
      showToast('命令执行失败：$e', isError: true);
      return null;
    } finally {
      _setBusy(false);
    }
  }



  /// 向正在运行的 proxmark3.exe 子进程发送一行文本输
  Future<void> sendStdinInput(String input) async {
    if (!isConnected) return;
    try {
      await _pm3.sendStdinLine(input);
    } catch (e) {
      showToast('发输入失败：$e', isError: true);
    }
  }

  /// 向正在运行的 proxmark3.exe 子进程发送回车（逢出持续监测类命令
  Future<void> sendStdinEnter() async {
    if (!isConnected) return;
    try {
      await _pm3.sendEnter();
    } catch (e) {
      showToast('发回车失败：$e', isError: true);
    }
  }

  /// 强制终止卡死的命令进程树（taskkill /F /T /PID）并自动重连同一串口保持在线
  Future<void> forceTerminateProcess() async {
    final prevPort = connectedPort ?? selectedPort ?? '';
    final ok = await _pm3.forceKillProcess(reconnect: true);
    attackProgress = attackProgress.copyWith(
      running: false,
      stageText: ok ? '已终止卡死命令并恢复连接' : '进程已被强制终止',
    );
    _setBusy(false);
    if (ok) {
      _appendTerminal(
        TerminalLineKind.system,
        '已强制终止卡死进程并自动重连 ($prevPort)',
      );
      _recordLog(
        '连接',
        '强制终止并重',
        '已终止卡死命令并保持 $prevPort 在线',
        OperationLogStatus.info,
      );
      showToast('已终止卡死命令，设备保持已连?($prevPort)');
    } else {
      _appendTerminal(
        TerminalLineKind.stderr,
        '已强制终止 proxmark3.exe 进程，重连失败：${_pm3.lastConnectError ?? "请检查设备连接"}',
      );
      _recordLog('连接', '强制终止进程', '终止后重连失败', OperationLogStatus.failed);
      showToast('已强制终止进程，请手动重连设备', isError: true);
    }
    notifyListeners();
  }

  // --- 批处理流程管理与执行 ---
  Future<void> saveWorkflow(PipelineWorkflow wf) async {
    final idx = savedWorkflows.indexWhere((e) => e.id == wf.id);
    if (idx >= 0) {
      savedWorkflows = [...savedWorkflows]..[idx] = wf;
    } else {
      savedWorkflows = [wf, ...savedWorkflows];
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefPipelinesKey,
      jsonEncode(savedWorkflows.map((e) => e.toJson()).toList()),
    );
    showToast('已保存流程：${wf.name}');
    notifyListeners();
  }

  Future<void> deleteWorkflow(String id) async {
    savedWorkflows = savedWorkflows.where((e) => e.id != id).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefPipelinesKey,
      jsonEncode(savedWorkflows.map((e) => e.toJson()).toList()),
    );
    notifyListeners();
  }

  Future<void> runPipeline(
    List<PipelineStep> steps, {
    void Function(int index, String state)? onStepState,
  }) async {
    if (!isConnected) {
      showToast('请先连接 Proxmark3 设备', isError: true);
      return;
    }
    final active = steps.where((s) => s.enabled).toList();
    if (active.isEmpty) {
      showToast('没有可执行的步骤', isError: true);
      return;
    }
    _recordLog('批处', '弢始执行流', ' ${active.length} 个步', OperationLogStatus.info);
    for (int i = 0; i < steps.length; i++) {
      final step = steps[i];
      if (!step.enabled) {
        onStepState?.call(i, 'skipped');
        continue;
      }
      onStepState?.call(i, 'running');
      try {
        switch (step.kind) {
          case PipelineStepKind.readCardInfo:
            await readCardInfo();
            break;
          case PipelineStepKind.verifyKeys:
            await verifyKeys();
            break;
          case PipelineStepKind.readAllSectors:
            await readAllVerifiedSectors();
            break;
          case PipelineStepKind.nestedAttack:
            await runNestedAttack();
            break;
          case PipelineStepKind.exportBin:
            final dir = await getApplicationDocumentsDirectory();
            final uid = card.uid.replaceAll(' ', '').isEmpty
                ? 'unknown'
                : card.uid.replaceAll(' ', '');
            final outPath = p.join(
              dir.path,
              'pm3_dump_${uid}_${DateTime.now().millisecondsSinceEpoch}.bin',
            );
            await exportDump(outPath, isEml: false);
            break;
          case PipelineStepKind.customCommand:
            if (step.customCommand.trim().isNotEmpty) {
              await executeCommandWithResult(
                step.customCommand,
                category: '批处',
                actionName: '自定义命',
              );
            }
            break;
        }
        onStepState?.call(i, 'done');
      } catch (_) {
        onStepState?.call(i, 'error');
        showToast('流程在步 ${i + 1} 中断', isError: true);
        return;
      }
    }
    _recordLog('批处', '流程执行完毕', '全部步骤已完', OperationLogStatus.success);
    showToast('批处理流程执行完');
  }

  // --- Dump 历史快照保存与管?---
  Future<void> saveCurrentCardSnapshot({String note = ''}) async {
    final snap = DumpSnapshot.fromCard(card, note: note);
    dumpSnapshots = [snap, ...dumpSnapshots];
    if (dumpSnapshots.length > 50) {
      dumpSnapshots = dumpSnapshots.sublist(0, 50);
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefSnapshotsKey,
      jsonEncode(dumpSnapshots.map((e) => e.toJson()).toList()),
    );
    _recordLog('快照', '保存读卡快照', 'UID=${snap.uid}', OperationLogStatus.success);
    showToast('已保存当前卡片快');
    notifyListeners();
  }

  Future<void> importSnapshotFromFile(String filePath) async {
    final imported = await DumpFileService.importFile(filePath);
    final snap = DumpSnapshot.fromCard(
      imported,
      note: p.basename(filePath),
    );
    dumpSnapshots = [snap, ...dumpSnapshots];
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefSnapshotsKey,
      jsonEncode(dumpSnapshots.map((e) => e.toJson()).toList()),
    );
    showToast('已导入对比快照：${p.basename(filePath)}');
    notifyListeners();
  }

  Future<void> deleteSnapshot(String id) async {
    dumpSnapshots = dumpSnapshots.where((e) => e.id != id).toList();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefSnapshotsKey,
      jsonEncode(dumpSnapshots.map((e) => e.toJson()).toList()),
    );
    notifyListeners();
  }

  String? get effectiveClientPath => customClientPath ?? detectedClientPath;

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    final prefs = await SharedPreferences.getInstance();
    final val = switch (mode) {
      ThemeMode.light => 'light',
      ThemeMode.dark => 'dark',
      ThemeMode.system => 'system',
    };
    await prefs.setString(_prefThemeModeKey, val);
    _recordLog('设置', '切换外观主题', '当前模式: $val', OperationLogStatus.info);
    notifyListeners();
  }

  Future<void> setUiFont(UiFontChoice choice) async {
    uiFont = choice;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefUiFontKey, choice.name);
    _recordLog('设置', '切换界面字体', choice.label, OperationLogStatus.info);
    showToast('已切换字体：${choice.label}');
    notifyListeners();
  }

  Future<void> setCustomClientPath(String? path) async {
    customClientPath = (path != null && path.trim().isEmpty) ? null : path?.trim();
    final prefs = await SharedPreferences.getInstance();
    if (customClientPath == null) {
      await prefs.remove(_prefClientPathKey);
    } else {
      await prefs.setString(_prefClientPathKey, customClientPath!);
    }
    detectedClientPath = await Pm3ProcessService.findDefaultClientPath();
    _recordLog(
      '设置',
      '更新 PM3 客户端路',
      effectiveClientPath ?? '默认路径',
      OperationLogStatus.info,
    );
    showToast('已更新客户端路径');
    notifyListeners();
  }

  void showToast(String text, {bool isError = false}) {
    _toastTimer?.cancel();
    activeToast = ToastMessage(text: text, isError: isError);
    notifyListeners();
    _toastTimer = Timer(const Duration(milliseconds: 3500), () {
      activeToast = null;
      notifyListeners();
    });
  }

  void dismissToast() {
    _toastTimer?.cancel();
    activeToast = null;
    notifyListeners();
  }

  void _recordLog(
    String category,
    String action,
    String detail,
    OperationLogStatus status,
  ) {
    operationLogs.insert(
      0,
      OperationLogEntry(
        timestamp: DateTime.now(),
        category: category,
        action: action,
        detail: detail,
        status: status,
      ),
    );
    if (operationLogs.length > 500) {
      operationLogs.removeRange(500, operationLogs.length);
    }
  }

  void clearOperationLogs() {
    operationLogs.clear();
    notifyListeners();
  }

  void clearBannerMessages() {
    lastError = null;
    lastSuccess = null;
    notifyListeners();
  }

  void _setBusy(bool busy, [String msg = '', double? progress]) {
    isBusy = busy;
    busyMessage = msg;
    busyProgress = progress;
    if (busy) {
      lastError = null;
      lastSuccess = null;
      if (!bottomPanelOpen) {
        bottomPanelOpen = true;
      }
    }
    notifyListeners();
  }

  void _appendTerminal(TerminalLineKind kind, String text) {
    if (text.contains('__PM3_BOOT_OK_') || text.contains('__PM3_DONE_')) {
      return;
    }
    terminalLines.add(
      TerminalLine(timestamp: DateTime.now(), kind: kind, text: text),
    );
    if (terminalLines.length > 2000) {
      terminalLines.removeRange(0, terminalLines.length - 1500);
    }
    notifyListeners();
  }

  void clearTerminal() {
    terminalLines.clear();
    notifyListeners();
  }

  // =========================================================================
  // 1. 设备连接与串口扫?  // =========================================================================

  Future<void> refreshPorts({String? preferredPort}) async {
    isScanningPorts = true;
    notifyListeners();
    try {
      ports = await SerialPortService.listPorts();
      if (preferredPort != null &&
          ports.any((p) => p.portName == preferredPort)) {
        selectedPort = preferredPort;
      } else if (selectedPort == null ||
          !ports.any((p) => p.portName == selectedPort)) {
        final pm3Candidate = ports.where((p) => p.isProxmarkCandidate).toList();
        selectedPort = pm3Candidate.isNotEmpty
            ? pm3Candidate.first.portName
            : (ports.isNotEmpty ? ports.first.portName : null);
      }
    } finally {
      isScanningPorts = false;
      notifyListeners();
    }
  }

  Future<void> setCommandListWidth(double width, {bool persist = false}) async {
    final clamped = width.clamp(260.0, 680.0);
    if ((commandListWidth - clamped).abs() > 0.5) {
      commandListWidth = clamped;
      notifyListeners();
    }
    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefCmdListWidthKey, commandListWidth);
    }
  }

  Future<void> setCommandDetailRatio(double ratio, {bool persist = false}) async {
    final clamped = ratio.clamp(0.2, 0.8);
    if ((commandDetailRatio - clamped).abs() > 0.002) {
      commandDetailRatio = clamped;
      notifyListeners();
    }
    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefCmdDetailRatioKey, commandDetailRatio);
    }
  }

  Future<void> setPipelineLeftWidth(double width, {bool persist = false}) async {
    final clamped = width.clamp(240.0, 540.0);
    if ((pipelineLeftWidth - clamped).abs() > 0.5) {
      pipelineLeftWidth = clamped;
      notifyListeners();
    }
    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefPipelineLeftWKey, pipelineLeftWidth);
    }
  }

  Future<void> setDiffLeftWidth(double width, {bool persist = false}) async {
    final clamped = width.clamp(240.0, 540.0);
    if ((diffLeftWidth - clamped).abs() > 0.5) {
      diffLeftWidth = clamped;
      notifyListeners();
    }
    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefDiffLeftWKey, diffLeftWidth);
    }
  }

  Future<void> setLfOutputHeight(double height, {bool persist = false}) async {
    final clamped = height.clamp(120.0, 560.0);
    if ((lfOutputHeight - clamped).abs() > 0.5) {
      lfOutputHeight = clamped;
      notifyListeners();
    }
    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefLfOutputHKey, lfOutputHeight);
    }
  }

  Future<void> setHfOutputHeight(double height, {bool persist = false}) async {
    final clamped = height.clamp(120.0, 560.0);
    if ((hfOutputHeight - clamped).abs() > 0.5) {
      hfOutputHeight = clamped;
      notifyListeners();
    }
    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefHfOutputHKey, hfOutputHeight);
    }
  }

  Future<void> setSidePanelWidth(double width, {bool persist = false}) async {
    final clamped = width.clamp(200.0, 520.0);
    if ((sidePanelWidth - clamped).abs() > 0.5) {
      sidePanelWidth = clamped;
      notifyListeners();
    }
    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefSidePanelWKey, sidePanelWidth);
    }
  }

  Future<void> setSidePanelOpen(bool open) async {
    if (sidePanelOpen != open) {
      sidePanelOpen = open;
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefSidePanelOpenKey, open);
    }
  }

  Future<void> setBottomPanelHeight(double height, {bool persist = false}) async {
    final clamped = height.clamp(100.0, 480.0);
    if ((bottomPanelHeight - clamped).abs() > 0.5) {
      bottomPanelHeight = clamped;
      notifyListeners();
    }
    if (persist) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setDouble(_prefBottomPanelHKey, bottomPanelHeight);
    }
  }

  void setBottomPanelOpen(bool open) {
    if (bottomPanelOpen != open) {
      bottomPanelOpen = open;
      notifyListeners();
    }
  }

  Future<void> setActiveActivityIndex(int idx) async {
    activeActivityIndex = idx;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefActivityIdxKey, idx);
  }

  void clearTerminalLines() {
    terminalLines.clear();
    lastStructuredSummary = {};
    notifyListeners();
  }

  void selectPort(String? port) {
    selectedPort = port;
    notifyListeners();
  }

  Future<bool> connect() async {
    final port = selectedPort;
    if (port == null || port.isEmpty) {
      lastError = '请先选择一个 COM 端口';
      showToast(lastError!, isError: true);
      notifyListeners();
      return false;
    }

    isConnecting = true;
    lastError = null;
    lastSuccess = null;
    if (!bottomPanelOpen) {
      bottomPanelOpen = true;
    }
    _appendTerminal(TerminalLineKind.system, '[连接] 正在启动 proxmark3.exe 并连接 $port ...');
    notifyListeners();

    try {
      final ok = await _pm3.connect(
        port: port,
        customClientPath: customClientPath,
      );
      if (ok) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_prefLastPortKey, port);
        final updatedRecent = [
          port,
          ...recentConnectedPorts.where((e) => e != port),
        ].take(6).toList();
        recentConnectedPorts = updatedRecent;
        await prefs.setStringList(_prefRecentPortsKey, updatedRecent);

        lastSuccess = '已连接到 $port';
        _appendTerminal(TerminalLineKind.system, '[连接] 已建立与 Proxmark3 ($port) 的会话');
        _recordLog('连接', '连接设备', '端口 $port 连接成功', OperationLogStatus.success);
        showToast('连接成功：$port');
        // 连接成功后查询一次固件版本
        unawaited(_queryFirmwareVersion());
      } else {
        final detail = _pm3.lastConnectError ??
            '无法连接 $port，请检查设备是否已插好或被其他程序占用';
        lastError = detail;
        _appendTerminal(TerminalLineKind.stderr, detail);
        _recordLog('连接', '连接设备', detail, OperationLogStatus.failed);
        final firstLine = detail.split('\n').first;
        showToast(firstLine, isError: true);
      }
      return ok;
    } catch (e) {
      lastError = '连接失败: $e';
      _appendTerminal(TerminalLineKind.stderr, lastError!);
      _recordLog('连接', '连接设备', '$e', OperationLogStatus.failed);
      showToast('连接失败：$e', isError: true);
      return false;
    } finally {
      isConnecting = false;
      notifyListeners();
    }
  }

  Future<void> _queryFirmwareVersion() async {
    try {
      final res = await _pm3.runCommand('hw version');
      final fw = Pm3OutputParser.parseFirmwareVersion(res.lines);
      if (fw != null) {
        firmwareVersion = fw;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> disconnect() async {
    final port = connectedPort ?? '';
    await _pm3.disconnect();
    firmwareVersion = null;
    _appendTerminal(TerminalLineKind.system, '已断弢 Proxmark3 连接');
    _recordLog('连接', '断开设备', '已断弢 $port', OperationLogStatus.info);
    lastSuccess = null;
    showToast('已断弢设备连接');
    notifyListeners();
  }

  // =========================================================================
  // 2. Mifare 卡基本信息读?  // =========================================================================

  Future<void> readCardInfo() async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }
    _setBusy(true, '正在读取卡片基本信息...');
    try {
      // 若刚连接成功时后台仍在查?hw version，先等待其完
      for (int i = 0; i < 20 && _pm3.isBusy; i++) {
        await Future.delayed(const Duration(milliseconds: 150));
      }
      _appendTerminal(TerminalLineKind.command, 'hf 14a info');
      final res14a = await _pm3.runCommand(
        'hf 14a info',
        timeout: const Duration(seconds: 15),
      );

      _appendTerminal(TerminalLineKind.command, 'hf mf info');
      final resMf = await _pm3.runCommand(
        'hf mf info',
        timeout: const Duration(seconds: 15),
      );

      final combined = [...res14a.lines, ...resMf.lines];
      final info = Pm3OutputParser.parseCardInfo(combined);
      if (info == null) {
        lastError = '未检测到 Mifare 卡片，请将卡片贴紧天线后重试';
        _recordLog('读卡', '读取卡片信息', '未检测到卡片', OperationLogStatus.failed);
        showToast('读卡失败：未棢测到 Mifare 卡片', isError: true);
      } else {
        card = MifareCard.empty(type: info.type).copyWith(
          uid: info.uid,
          atqa: info.atqa,
          sak: info.sak,
          magicType: info.magicType,
          prngWeak: info.prngWeak,
        );
        selectedSectorIndex = 0;
        lastSuccess = '已识别 ${info.type.label}（UID: ${info.uid}）';
        _recordLog(
          '读卡',
          '识别卡片信息',
          '${info.type.label}, UID=${info.uid}',
          OperationLogStatus.success,
        );
        showToast('读卡完成：${info.type.label} (${info.uid})');
      }
    } catch (e) {
      lastError = '读卡失败: $e';
      _recordLog('读卡', '读取卡片信息', '$e', OperationLogStatus.failed);
      showToast('读卡失败：$e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  // =========================================================================
  // 3. 密钥验证
  // =========================================================================

  String get _typeFlag {
    switch (card.type) {
      case MifareCardType.mini:
        return '--mini';
      case MifareCardType.classic1k:
      case MifareCardType.unknown:
        return '--1k';
      case MifareCardType.classic2k:
        return '--2k';
      case MifareCardType.classic4k:
        return '--4k';
    }
  }

  Future<void> verifyKeys({String? singleCustomKey}) async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }

    final cleanSingle = singleCustomKey?.replaceAll(' ', '').trim().toUpperCase();
    if (cleanSingle != null && cleanSingle.isNotEmpty) {
      if (!KeyEntry.isValidHexKey(cleanSingle)) {
        lastError = '自定义密钥格式错误，请输入 12 位十六进制字符（如 FFFFFFFFFFFF）';
        showToast('密钥格式错误', isError: true);
        notifyListeners();
        return;
      }
    }

    _setBusy(true, '正在批量验证扇区密钥...');
    try {
      String cmd;
      if (cleanSingle != null && cleanSingle.isNotEmpty) {
        cmd = 'hf mf chk $_typeFlag -* -k $cleanSingle';
      } else {
        final dicPath = await _keyStore.writeTempDictionaryFile(keys);
        cmd = 'hf mf fchk $_typeFlag -f "$dicPath"';
      }

      _appendTerminal(TerminalLineKind.command, cmd);
      final res = await _pm3.runCommand(
        cmd,
        timeout: const Duration(seconds: 120),
      );
      final chk = Pm3OutputParser.parseChkResult(res.lines);

      final updatedSectors = card.sectors.map((s) {
        final kA = chk.keyA[s.index] ?? s.keyA;
        final kB = chk.keyB[s.index] ?? s.keyB;
        final hasA = chk.keyA.containsKey(s.index) || s.keyAValid;
        final hasB = chk.keyB.containsKey(s.index) || s.keyBValid;

        final newStatus =
            (hasA || hasB) ? SectorStatus.verified : SectorStatus.failed;
        return s.copy()
          ..keyA = kA
          ..keyB = kB
          ..keyAValid = hasA
          ..keyBValid = hasB
          ..status = newStatus
          ..errorMessage = (hasA || hasB) ? null : '密钥库未匹配';
      }).toList();

      card = card.copyWith(sectors: updatedSectors);
      final verifiedCount =
          updatedSectors.where((s) => s.status == SectorStatus.verified).length;
      if (verifiedCount > 0) {
        lastSuccess = '密钥验证完成：已解锁 $verifiedCount / ${updatedSectors.length} 个扇';
        _recordLog('验密', '批量验证密钥', lastSuccess!, OperationLogStatus.success);
        showToast('读取完成，发 $verifiedCount 个已验证扇区');
      } else {
        lastError = '未能验证任何扇区的密钥，可尝试导入自定义密钥字典或执行密钥恢复攻击';
        _recordLog('验密', '批量验证密钥', '未匹配到任何有效密钥', OperationLogStatus.failed);
        showToast('验密失败：未匹配到有效密', isError: true);
      }
    } catch (e) {
      lastError = '密钥验证失败: $e';
      _recordLog('验密', '批量验证密钥', '$e', OperationLogStatus.failed);
      showToast('验密失败?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  // =========================================================================
  // 4. 扇区 / 块数据读取与写入
  // =========================================================================

  Future<void> readAllVerifiedSectors() async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }

    final targets = card.sectors
        .where((s) => (s.keyAValid && s.keyA != null) || (s.keyBValid && s.keyB != null))
        .toList();
    if (targets.isEmpty) {
      lastError = '当前没有已验证密钥的扇区，请先执行验证密钥或“密钥恢复';
      showToast('请先验证至少丢个扇区密', isError: true);
      notifyListeners();
      return;
    }

    _setBusy(true, '正在读取全卡数据 (0/${targets.length})...', 0.0);
    try {
      int successCount = 0;
      for (int i = 0; i < targets.length; i++) {
        final sec = targets[i];
        _setBusy(
          true,
          '正在读取扇区 ${sec.index} (${i + 1}/${targets.length})...',
          (i + 1) / targets.length,
        );
        final useKeyA = sec.keyAValid && sec.keyA != null;
        final key = useKeyA ? sec.keyA! : sec.keyB!;
        final keyFlag = useKeyA ? '-a' : '-b';
        final cmd = 'hf mf rdsc -s ${sec.index} $keyFlag -k $key';
        _appendTerminal(TerminalLineKind.command, cmd);
        final res = await _pm3.runCommand(cmd);
        final parsed = Pm3OutputParser.parseBlockData(res.lines);

        final updatedSectors = card.sectors.map((s) => s.copy()).toList();
        final targetSec = updatedSectors[sec.index];
        int blockHits = 0;
        for (final blk in targetSec.blocks) {
          final hex = parsed[blk.globalBlockIndex] ?? parsed[blk.blockIndexInSector];
          if (hex != null) {
            blk.hexData = hex;
            blk.isRead = true;
            blk.hasError = false;
            blockHits++;
          }
        }
        if (blockHits > 0) {
          targetSec.status = SectorStatus.verified;
          targetSec.errorMessage = null;
          successCount++;
        } else {
          targetSec.status = SectorStatus.failed;
          targetSec.errorMessage = '读取扇区数据失败';
        }
        card = card.copyWith(sectors: updatedSectors);
      }
      lastSuccess = '全卡读取完成：成功读 $successCount / ${targets.length} 个已解锁扇区';
      _recordLog('读卡', '读取全卡数据', lastSuccess!, OperationLogStatus.success);
      showToast('读取完成，已读取 $successCount 个扇区数');
    } catch (e) {
      lastError = '读取全卡数据失败: $e';
      _recordLog('读卡', '读取全卡数据', '$e', OperationLogStatus.failed);
      showToast('读取失败?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  Future<void> readSingleBlock(
    int globalBlockIndex, {
    bool useKeyB = false,
    String? overrideKey,
  }) async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }

    final sector = _sectorForGlobalBlock(globalBlockIndex);
    final key = (overrideKey?.trim().isNotEmpty == true)
        ? overrideKey!.trim().toUpperCase()
        : (useKeyB ? sector?.keyB : sector?.keyA) ?? 'FFFFFFFFFFFF';

    _setBusy(true, '正在读取?#$globalBlockIndex...');
    try {
      final keyFlag = useKeyB ? '-b' : '-a';
      final cmd = 'hf mf rdbl --blk $globalBlockIndex $keyFlag -k $key';
      _appendTerminal(TerminalLineKind.command, cmd);
      final res = await _pm3.runCommand(cmd);
      final parsed = Pm3OutputParser.parseBlockData(res.lines);
      final hex = parsed[globalBlockIndex] ?? parsed.values.firstOrNull;

      if (hex != null) {
        final updatedSectors = card.sectors.map((s) => s.copy()).toList();
        for (final s in updatedSectors) {
          for (final b in s.blocks) {
            if (b.globalBlockIndex == globalBlockIndex) {
              b.hexData = hex;
              b.isRead = true;
              b.hasError = false;
            }
          }
        }
        card = card.copyWith(sectors: updatedSectors);
        lastSuccess = '已读取块 #$globalBlockIndex';
        _recordLog('读卡', '读取单块', '?#$globalBlockIndex 读取成功', OperationLogStatus.success);
        showToast('读取完成：块 #$globalBlockIndex');
      } else {
        lastError = '读取?#$globalBlockIndex 失败，请棢查密钥或卡片位置';
        _recordLog('读卡', '读取单块', '?#$globalBlockIndex 读取失败', OperationLogStatus.failed);
        showToast('读取失败：块 #$globalBlockIndex', isError: true);
      }
    } catch (e) {
      lastError = '读取块失? $e';
      _recordLog('读卡', '读取单块', '$e', OperationLogStatus.failed);
      showToast('读取失败?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  Future<void> writeSingleBlock(
    int globalBlockIndex,
    String hex32, {
    bool useKeyB = false,
    String? overrideKey,
  }) async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }

    final cleanHex = hex32.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (!RegExp(r'^[0-9A-F]{32}$').hasMatch(cleanHex)) {
      lastError = '块数据必须是 32 位十六进制字符（16 字节）';
      showToast('写入失败：数据格式错', isError: true);
      notifyListeners();
      return;
    }

    final sector = _sectorForGlobalBlock(globalBlockIndex);
    final key = (overrideKey?.trim().isNotEmpty == true)
        ? overrideKey!.trim().toUpperCase()
        : (useKeyB ? sector?.keyB : sector?.keyA) ?? 'FFFFFFFFFFFF';

    _setBusy(true, '正在写入?#$globalBlockIndex...');
    try {
      final keyFlag = useKeyB ? '-b' : '-a';
      final cmd = 'hf mf wrbl --blk $globalBlockIndex $keyFlag -k $key -d $cleanHex';
      _appendTerminal(TerminalLineKind.command, cmd);
      final res = await _pm3.runCommand(cmd);
      final full = res.fullText.toLowerCase();
      if (full.contains('write block') && full.contains('ok') ||
          full.contains('is ok') ||
          !full.contains('failed') && !full.contains('error')) {
        final updatedSectors = card.sectors.map((s) => s.copy()).toList();
        for (final s in updatedSectors) {
          for (final b in s.blocks) {
            if (b.globalBlockIndex == globalBlockIndex) {
              b.hexData = cleanHex;
              b.isRead = true;
              b.hasError = false;
            }
          }
        }
        card = card.copyWith(sectors: updatedSectors);
        lastSuccess = '?#$globalBlockIndex 写入成功';
        _recordLog('写入', '写入单块', '?#$globalBlockIndex 写入成功', OperationLogStatus.success);
        showToast('写入成功：块 #$globalBlockIndex');
      } else {
        lastError = '?#$globalBlockIndex 写入失败，请棢查控制位或密钥权限';
        _recordLog('写入', '写入单块', '?#$globalBlockIndex 权限不足或失', OperationLogStatus.failed);
        showToast('写入失败：块 #$globalBlockIndex 权限不足或校验错', isError: true);
      }
    } catch (e) {
      lastError = '写入块失? $e';
      _recordLog('写入', '写入单块', '$e', OperationLogStatus.failed);
      showToast('写入失败?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  MifareSector? _sectorForGlobalBlock(int globalBlock) {
    for (final s in card.sectors) {
      if (s.blocks.any((b) => b.globalBlockIndex == globalBlock)) {
        return s;
      }
    }
    return null;
  }

  void selectSector(int index) {
    selectedSectorIndex = index.clamp(0, card.sectors.length - 1);
    notifyListeners();
  }

  // =========================================================================
  // 5. Dump 导出 / Restore 导入 (bin / eml)
  // =========================================================================

  Future<void> exportDump(String filePath, {required bool isEml}) async {
    _setBusy(true, '正在导出卡片数据...');
    try {
      if (isEml) {
        await DumpFileService.exportEml(card, filePath);
      } else {
        await DumpFileService.exportBin(card, filePath);
      }
      lastSuccess = '已导出到 $filePath';
      _recordLog('导入导出', '导出 Dump', filePath, OperationLogStatus.success);
      showToast('导出完成');
    } catch (e) {
      lastError = '导出失败: $e';
      _recordLog('导入导出', '导出 Dump', '$e', OperationLogStatus.failed);
      showToast('导出失败?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  Future<void> importDump(String filePath) async {
    _setBusy(true, '正在导入 Dump 文件...');
    try {
      final imported = await DumpFileService.importFile(filePath);
      card = imported;
      selectedSectorIndex = 0;
      lastSuccess = '已导 ${imported.type.label} 数据（UID: ${imported.uid.isEmpty ? "未知" : imported.uid}';
      _recordLog('导入导出', '导入 Dump', filePath, OperationLogStatus.success);
      showToast('已导 ${imported.type.label} 数据');
    } catch (e) {
      lastError = '导入失败: $e';
      _recordLog('导入导出', '导入 Dump', '$e', OperationLogStatus.failed);
      showToast('导入失败?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  Future<void> restoreDumpToCard({bool includeBlock0 = false}) async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }

    final blocksToWrite = <MifareBlock>[];
    for (final s in card.sectors) {
      for (final b in s.blocks) {
        if (!b.isRead || b.hexData == null) continue;
        if (b.globalBlockIndex == 0 && !includeBlock0) continue;
        blocksToWrite.add(b);
      }
    }

    if (blocksToWrite.isEmpty) {
      lastError = '没有可写入的块数据，请先导入或读取卡片数据';
      showToast('没有可写入的块数', isError: true);
      notifyListeners();
      return;
    }

    _setBusy(true, '正在写回卡片 (0/${blocksToWrite.length})...', 0.0);
    try {
      int okCount = 0;
      for (int i = 0; i < blocksToWrite.length; i++) {
        final b = blocksToWrite[i];
        _setBusy(
          true,
          '正在写入?#${b.globalBlockIndex} (${i + 1}/${blocksToWrite.length})...',
          (i + 1) / blocksToWrite.length,
        );
        final sec = card.sectors[b.sectorIndex];
        final key = (sec.keyBValid && sec.keyB != null)
            ? sec.keyB!
            : (sec.keyA ?? 'FFFFFFFFFFFF');
        final keyFlag = (sec.keyBValid && sec.keyB != null) ? '-b' : '-a';
        final cmd = includeBlock0 && b.globalBlockIndex == 0
            ? 'hf mf csetblk --blk 0 -d ${b.hexData}'
            : 'hf mf wrbl --blk ${b.globalBlockIndex} $keyFlag -k $key -d ${b.hexData}';
        _appendTerminal(TerminalLineKind.command, cmd);
        final res = await _pm3.runCommand(cmd);
        if (!res.fullText.toLowerCase().contains('failed')) {
          okCount++;
        }
      }
      lastSuccess = 'Restore 写回完成：成功写 $okCount / ${blocksToWrite.length} 个块';
      _recordLog('写入', 'Restore 写回卡片', lastSuccess!, OperationLogStatus.success);
      showToast('写回完成?okCount / ${blocksToWrite.length} 个块');
    } catch (e) {
      lastError = '写回失败: $e';
      _recordLog('写入', 'Restore 写回卡片', '$e', OperationLogStatus.failed);
      showToast('写入失败?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  // =========================================================================
  // 6. 破解攻击
  // =========================================================================

  Future<void> runNestedAttack({
    int knownSector = 0,
    bool knownKeyB = false,
    String? knownKey,
  }) async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }

    final sec = card.sectors.elementAtOrNull(knownSector);
    final key = (knownKey?.trim().isNotEmpty == true)
        ? knownKey!.trim().toUpperCase()
        : (knownKeyB ? sec?.keyB : sec?.keyA) ?? 'FFFFFFFFFFFF';

    final blk = card.type.firstBlockOfSector(knownSector);
    final keyFlag = knownKeyB ? '-b' : '-a';
    final cmd = 'hf mf nested $_typeFlag --blk $blk $keyFlag -k $key';

    await _executeAttack(AttackType.nested, cmd);
  }

  Future<void> runHardnestedAttack({
    required int knownSector,
    required bool knownKeyB,
    required String knownKey,
    required int targetSector,
    required bool targetKeyB,
  }) async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }

    final cleanKey = knownKey.replaceAll(' ', '').trim().toUpperCase();
    if (!KeyEntry.isValidHexKey(cleanKey)) {
      lastError = '已知密钥格式错误，请输入 12 位十六进制字符';
      showToast('密钥格式错误', isError: true);
      notifyListeners();
      return;
    }

    final srcBlk = card.type.firstBlockOfSector(knownSector);
    final dstBlk = card.type.firstBlockOfSector(targetSector);
    final srcFlag = knownKeyB ? '-b' : '-a';
    final dstFlag = targetKeyB ? '--tb' : '--ta';
    final cmd = 'hf mf hardnested --blk $srcBlk $srcFlag -k $cleanKey --tblk $dstBlk $dstFlag';

    await _executeAttack(
      AttackType.hardnested,
      cmd,
      targetSector: targetSector,
    );
  }

  Future<void> runDarksideAttack() async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }
    await _executeAttack(AttackType.darkside, 'hf mf darkside');
  }

  Future<void> _executeAttack(
    AttackType type,
    String cmd, {
    int? targetSector,
  }) async {
    attackProgress = AttackProgress(
      running: true,
      type: type,
      progress: null,
      stageText: '正在启动 ${type.label}...',
    );
    _setBusy(true, '正在执行 ${type.label}...');

    final Map<int, String> foundA = {};
    final Map<int, String> foundB = {};

    try {
      _appendTerminal(TerminalLineKind.command, cmd);
      final res = await _pm3.runCommand(
        cmd,
        timeout: const Duration(minutes: 10),
        onLine: (line) {
          final update = Pm3OutputParser.parseAttackProgressLine(line);
          if (update != null) {
            if (update.sector != null && update.foundKey != null) {
              if (update.keyType == 'B') {
                foundB[update.sector!] = update.foundKey!;
              } else {
                foundA[update.sector!] = update.foundKey!;
              }
              _applyDiscoveredKeyToCard(
                update.sector!,
                update.keyType ?? 'A',
                update.foundKey!,
              );
            }
            attackProgress = attackProgress.copyWith(
              progress: update.progress,
              stageText: update.stageText,
              foundKeysCount: foundA.length + foundB.length,
              foundKeyA: Map.unmodifiable(foundA),
              foundKeyB: Map.unmodifiable(foundB),
            );
            notifyListeners();
          }
        },
      );

      final chk = Pm3OutputParser.parseChkResult(res.lines);
      chk.keyA.forEach((sec, k) {
        foundA[sec] = k;
        _applyDiscoveredKeyToCard(sec, 'A', k);
      });
      chk.keyB.forEach((sec, k) {
        foundB[sec] = k;
        _applyDiscoveredKeyToCard(sec, 'B', k);
      });

      final total = foundA.length + foundB.length;
      String failReason = '';
      if (res.timedOut) {
        failReason = '${type.label} 超时未恢复（单次上限 10 分钟）';
      } else if (res.cancelled) {
        failReason = '${type.label} 已手动终止';
      } else if (total == 0) {
        failReason = switch (type) {
          AttackType.nested => 'Nested 无法找到候选密钥',
          AttackType.hardnested => 'Hardnested 未恢复到有效密钥',
          AttackType.darkside => 'Darkside 未恢复到有效密钥',
        };
      }

      if (total == 0 || res.timedOut || res.cancelled) {
        _markUnverifiedSectorsReason(
          failReason,
          onlySector: targetSector,
        );
      }

      attackProgress = attackProgress.copyWith(
        running: false,
        progress: 1.0,
        stageText: total > 0 ? '还原完成，共恢复 $total 个密钥' : failReason,
        foundKeysCount: total,
        foundKeyA: Map.unmodifiable(foundA),
        foundKeyB: Map.unmodifiable(foundB),
      );
      if (total > 0) {
        lastSuccess = '${type.label} 已恢复 $total 个密钥';
        _recordLog('密钥恢复', type.label, '恢复 $total 个密钥', OperationLogStatus.success);
        showToast('${type.label} 完成，恢复 $total 个密钥');
      } else {
        lastError = failReason;
        _recordLog('密钥恢复', type.label, failReason, OperationLogStatus.failed);
        showToast(failReason, isError: true);
      }
    } catch (e) {
      final errReason = '${type.label} 执行异常: $e';
      _markUnverifiedSectorsReason(errReason, onlySector: targetSector);
      attackProgress = attackProgress.copyWith(
        running: false,
        stageText: errReason,
        error: '$e',
      );
      lastError = errReason;
      _recordLog('密钥恢复', type.label, '$e', OperationLogStatus.failed);
      showToast('执行失败：$e', isError: true);
    } finally {
      _setBusy(false);
    }
  }

  void _markUnverifiedSectorsReason(String reason, {int? onlySector}) {
    if (reason.isEmpty) return;
    final updated = card.sectors.map((s) {
      if (s.status == SectorStatus.verified) return s;
      if (onlySector != null && s.index != onlySector) return s;
      return s.copy()
        ..status = SectorStatus.failed
        ..errorMessage = reason;
    }).toList();
    card = card.copyWith(sectors: updated);
  }



  Future<void> abortAttack() async {
    await _pm3.abortCurrentCommand();
    attackProgress = attackProgress.copyWith(
      running: false,
      stageText: '已手动停止攻',
    );
    _recordLog('密钥恢复', '中断执行', '用户手动停止', OperationLogStatus.info);
    showToast('已停止当前攻');
    _setBusy(false);
  }

  void _applyDiscoveredKeyToCard(int sectorIndex, String keyType, String keyHex) {
    if (sectorIndex < 0 || sectorIndex >= card.sectors.length) return;
    final updated = card.sectors.map((s) => s.copy()).toList();
    final sec = updated[sectorIndex];
    if (keyType == 'B') {
      sec.keyB = keyHex;
      sec.keyBValid = true;
    } else {
      sec.keyA = keyHex;
      sec.keyAValid = true;
    }
    sec.status = SectorStatus.verified;
    sec.errorMessage = null;
    card = card.copyWith(sectors: updated);
  }

  // =========================================================================
  // 7 & 8. UID ?/ Magic Card 专用操作
  // =========================================================================

  Future<void> magicReadUid() async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }
    _setBusy(true, '正在读取 Gen1a UID ?..');
    try {
      const cmd = 'hf mf cgetuid';
      _appendTerminal(TerminalLineKind.command, cmd);
      final res = await _pm3.runCommand(cmd);
      final uidMatch = RegExp(r'UID\s*:\s*([0-9A-Fa-f\s]+)', caseSensitive: false)
          .firstMatch(res.fullText);
      if (uidMatch != null) {
        final uid = uidMatch.group(1)!.trim().toUpperCase();
        card = card.copyWith(uid: uid, magicType: 'Gen1a (UID)');
        lastSuccess = 'Gen1a UID 读取成功: $uid';
        _recordLog('Magic', '读取 Gen1a UID', uid, OperationLogStatus.success);
        showToast('读取成功：UID $uid');
      } else {
        lastError = '未检测到 Gen1a (后门) UID 卡，若是 Gen2/CUID 卡请使用常规读卡';
        _recordLog('Magic', '读取 Gen1a UID', '未检测到 Gen1a ', OperationLogStatus.failed);
        showToast('读取失败：未棢测到 Gen1a UID ', isError: true);
      }
    } catch (e) {
      lastError = '读取 Magic UID 失败: $e';
      _recordLog('Magic', '读取 Gen1a UID', '$e', OperationLogStatus.failed);
      showToast('读取失败?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  Future<void> magicWriteUid(String uidInput) async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }
    final cleanUid = uidInput.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (!RegExp(r'^[0-9A-F]{8}$|^[0-9A-F]{14}$').hasMatch(cleanUid)) {
      lastError = 'UID 必须?4 字节?位Hex）或 7 字节?4位Hex）';
      showToast('UID 格式错误', isError: true);
      notifyListeners();
      return;
    }
    _setBusy(true, '正在写入?UID...');
    try {
      final cmd = 'hf mf csetuid -u $cleanUid';
      _appendTerminal(TerminalLineKind.command, cmd);
      final res = await _pm3.runCommand(cmd);
      if (!res.fullText.toLowerCase().contains('error') &&
          !res.fullText.toLowerCase().contains('failed')) {
        lastSuccess = '已写入新 UID: $cleanUid';
        _recordLog('Magic', '修改 UID', cleanUid, OperationLogStatus.success);
        showToast('UID 修改成功?cleanUid');
        await readCardInfo();
      } else {
        lastError = '修改 UID 失败（请确认卡片支持 Gen1a 后门指令）';
        _recordLog('Magic', '修改 UID', '指令执行失败', OperationLogStatus.failed);
        showToast('写入失败：不支持 Gen1a 后门指令', isError: true);
      }
    } catch (e) {
      lastError = '修改 UID 失败: $e';
      _recordLog('Magic', '修改 UID', '$e', OperationLogStatus.failed);
      showToast('写入失败?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  Future<void> magicWipeCard() async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }
    _setBusy(true, '正在擦除 UID ?..');
    try {
      const cmd = 'hf mf cwipe';
      _appendTerminal(TerminalLineKind.command, cmd);
      final res = await _pm3.runCommand(cmd);
      if (!res.fullText.toLowerCase().contains('failed') &&
          !res.fullText.toLowerCase().contains('error')) {
        lastSuccess = 'UID 卡擦除完成，已恢复默认状态';
        _recordLog('Magic', '擦除 UID ', '重置完成', OperationLogStatus.success);
        showToast('UID 卡擦除完');
        await readCardInfo();
      } else {
        lastError = '擦除失败，请确认卡片?Gen1a 后门卡';
        _recordLog('Magic', '擦除 UID ', '擦除失败', OperationLogStatus.failed);
        showToast('擦除失败：请确认卡片类型', isError: true);
      }
    } catch (e) {
      lastError = '擦除失败: $e';
      _recordLog('Magic', '擦除 UID ', '$e', OperationLogStatus.failed);
      showToast('擦除失败?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }

  /// 一键破解（自动字典攻击 + Nested / Hardnested / Darkside 自动恢复 + 全卡读取）
  Future<void> autoCrackAndRead({String singleCustomKey = ''}) async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备。';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }

    bottomPanelOpen = true;
    notifyListeners();
    _appendTerminal(
      TerminalLineKind.system,
      '── 自动还原密钥：开始多阶段分析与恢复 ──',
    );

    if (!card.hasUid) {
      _appendTerminal(
        TerminalLineKind.system,
        '[步骤 1/3] 读取卡片基础参数与 PRNG 随机数特征 (hf 14a info / hf mf info)...',
      );
      await readCardInfo();
    }
    if (card.hasUid) {
      _appendTerminal(
        TerminalLineKind.system,
        '[特征分析] ${card.type.label} | UID: ${card.uid} | PRNG: ${card.prngWeak ? "Weak PRNG（可预测随机数漏洞）" : "Hardened PRNG（加固随机数）"}',
      );
    }

    // 1. 先执行密钥库批量验证
    _appendTerminal(
      TerminalLineKind.system,
      '[步骤 2/3] 使用密钥库批量验证扇区 (${keys.length} 组密钥 -> hf mf fchk)...',
    );
    await verifyKeys(singleCustomKey: singleCustomKey);
    _appendTerminal(
      TerminalLineKind.system,
      '[验密结果] 密钥库已解锁 ${card.verifiedSectorCount} / ${card.sectors.length} 个扇区',
    );

    // 2. 若仍有未解锁扇区，自动选择漏洞还原策略
    if (card.verifiedSectorCount == 0) {
      _appendTerminal(
        TerminalLineKind.system,
        '[还原策略] 当前无已知扇区密钥 -> 利用 NACK 侧信道泄露漏洞执行 Darkside 还原 (hf mf darkside)...',
      );
      await runDarksideAttack();
    }

    if (card.verifiedSectorCount > 0 &&
        card.verifiedSectorCount < card.sectors.length) {
      final known = card.sectors.firstWhere(
        (s) => s.status == SectorStatus.verified,
      );
      final knownKey = known.keyA ?? known.keyB ?? 'FFFFFFFFFFFF';
      final useKeyB = known.keyA == null && known.keyB != null;

      if (card.prngWeak) {
        _appendTerminal(
          TerminalLineKind.system,
          '[还原策略] 已有已知密钥 (S${known.index.toString().padLeft(2, "0")}) 且芯片存在 Weak PRNG 漏洞 -> 执行 Nested 嵌套认证还原 (hf mf nested)...',
        );
        await runNestedAttack(
          knownSector: known.index,
          knownKey: knownKey,
          knownKeyB: useKeyB,
        );
      }

      // 若非弱 PRNG 或 Nested 后仍有未解锁扇区，逐一用 Hardnested 恢复
      if (card.verifiedSectorCount < card.sectors.length) {
        final lockedIndices = card.sectors
            .where((s) => s.status != SectorStatus.verified)
            .map((s) => s.index)
            .toList();
        final lockedNames = lockedIndices
            .map((i) => 'S${i.toString().padLeft(2, "0")}')
            .join(', ');
        _appendTerminal(
          TerminalLineKind.system,
          '[还原策略] 剩余 ${lockedIndices.length} 个未解锁扇区 ($lockedNames) -> 切换 Hardnested 采集加密随机数并离线还原 (hf mf hardnested)...',
        );
        for (final targetIdx in lockedIndices) {
          if (card.sectors[targetIdx].status == SectorStatus.verified) continue;
          final beforeCount = card.verifiedSectorCount;
          _appendTerminal(
            TerminalLineKind.system,
            '[Hardnested] 正在还原扇区 S${targetIdx.toString().padLeft(2, "0")} (基准扇区 S${known.index.toString().padLeft(2, "0")})...',
          );
          await runHardnestedAttack(
            knownSector: known.index,
            knownKey: knownKey,
            knownKeyB: useKeyB,
            targetSector: targetIdx,
            targetKeyB: false,
          );
          if (attackProgress.stageText.contains('手动终止')) break;
          if (card.verifiedSectorCount > beforeCount) {
            final recovered = card.sectors[targetIdx].keyA ??
                card.sectors[targetIdx].keyB;
            if (recovered != null &&
                card.verifiedSectorCount < card.sectors.length) {
              _appendTerminal(
                TerminalLineKind.system,
                '[横向复用] 已还原出新密钥 $recovered -> 快速校验其余未解锁扇区...',
              );
              await verifyKeys(singleCustomKey: recovered);
            }
          }
        }
      }
    }

    // 3. 读取所有已解锁扇区数据
    if (card.verifiedSectorCount > 0) {
      _appendTerminal(
        TerminalLineKind.system,
        '[步骤 3/3] 批量读取已解锁的 ${card.verifiedSectorCount} 个扇区数据...',
      );
      await readAllVerifiedSectors();
      lastSuccess =
          '自动还原密钥完成：已解锁 ${card.verifiedSectorCount} / ${card.sectors.length} 个扇区并读取数据';
      _appendTerminal(TerminalLineKind.system, '── $lastSuccess ──');
      showToast('自动还原密钥完成 (${card.verifiedSectorCount}/${card.sectors.length})');
      _recordLog(
        'Mifare',
        '自动还原密钥',
        '解锁 ${card.verifiedSectorCount}/${card.sectors.length} 扇区',
        OperationLogStatus.success,
      );
    } else {
      lastError = '自动还原密钥未恢复到有效密钥，请确认卡片在天线区并尝试手动还原。';
      showToast('自动还原密钥未恢复到密钥', isError: true);
    }
    notifyListeners();
  }

  /// 标准格式化：将所有已解锁扇区的数据块（跳过块 0 和扇区尾块）清零为 00
  Future<void> formatStandardDataBlocks() async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备。';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }
    final verified = card.sectors
        .where((s) => s.status == SectorStatus.verified)
        .toList();
    if (verified.isEmpty) {
      lastError = '当前没有已解锁的扇区，请先执行「自动还原密钥」或「密钥库验密」。';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }

    const zeroBlock = '00000000000000000000000000000000';
    _setBusy(true, '正在格式化数据块...');
    busyProgress = 0;
    notifyListeners();
    try {
      final targets = <({int blockIdx, String key, bool useKeyB})>[];
      for (final s in verified) {
        final key = s.keyAValid && s.keyA != null
            ? s.keyA!
            : (s.keyB ?? 'FFFFFFFFFFFF');
        final useKeyB = !(s.keyAValid && s.keyA != null);
        for (var i = 0; i < s.blocks.length - 1; i++) {
          final blk = s.blocks[i];
          if (blk.globalBlockIndex == 0) continue; // 保护厂商块 0
          targets.add((blockIdx: blk.globalBlockIndex, key: key, useKeyB: useKeyB));
        }
      }

      var okCount = 0;
      for (var i = 0; i < targets.length; i++) {
        final t = targets[i];
        busyProgress = (i + 1) / targets.length;
        _setBusy(
          true,
          '正在格式化块 #${t.blockIdx} (${i + 1}/${targets.length})...',
        );
        final keyFlag = t.useKeyB ? '-b' : '-a';
        final cmd =
            'hf mf wrbl --blk ${t.blockIdx} $keyFlag -k ${t.key} -d $zeroBlock';
        _appendTerminal(TerminalLineKind.command, cmd);
        final res = await _pm3.runCommand(cmd);
        if (!res.fullText.toLowerCase().contains('failed') &&
            !res.fullText.toLowerCase().contains('error')) {
          okCount++;
        }
      }

      lastSuccess = '格式化完成：已清空 $okCount / ${targets.length} 个数据块';
      _recordLog(
        'Mifare',
        '格式化数据块',
        '成功 $okCount/${targets.length} 块',
        OperationLogStatus.success,
      );
      showToast('格式化完成 ($okCount/${targets.length} 块)');
      await readAllVerifiedSectors();
    } catch (e) {
      lastError = '格式化失败: $e';
      _recordLog('Mifare', '格式化数据块', '$e', OperationLogStatus.failed);
      showToast('格式化失败：$e', isError: true);
    } finally {
      _setBusy(false);
    }
  }

  Future<void> magicReadBlock(int globalBlock) async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }
    _setBusy(true, '正在后门读取?#$globalBlock...');
    try {
      final cmd = 'hf mf cgetblk --blk $globalBlock';
      _appendTerminal(TerminalLineKind.command, cmd);
      final res = await _pm3.runCommand(cmd);
      final parsed = Pm3OutputParser.parseBlockData(res.lines);
      final hex = parsed[globalBlock] ?? parsed.values.firstOrNull;
      if (hex != null) {
        final updatedSectors = card.sectors.map((s) => s.copy()).toList();
        for (final s in updatedSectors) {
          for (final b in s.blocks) {
            if (b.globalBlockIndex == globalBlock) {
              b.hexData = hex;
              b.isRead = true;
              b.hasError = false;
            }
          }
        }
        card = card.copyWith(sectors: updatedSectors);
        lastSuccess = '后门读取?#$globalBlock 成功';
        _recordLog('Magic', '后门读块', '?#$globalBlock', OperationLogStatus.success);
        showToast('后门读取完成：块 #$globalBlock');
      } else {
        lastError = '后门读取?#$globalBlock 失败';
        _recordLog('Magic', '后门读块', '?#$globalBlock 失败', OperationLogStatus.failed);
        showToast('后门读取失败：块 #$globalBlock', isError: true);
      }
    } catch (e) {
      lastError = '后门读取失败: $e';
      _recordLog('Magic', '后门读块', '$e', OperationLogStatus.failed);
      showToast('后门读取失败?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  Future<void> magicWriteBlock(int globalBlock, String hex32) async {
    if (!isConnected) {
      lastError = '请先连接 Proxmark3 设备';
      showToast(lastError!, isError: true);
      notifyListeners();
      return;
    }
    final cleanHex = hex32.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (!RegExp(r'^[0-9A-F]{32}$').hasMatch(cleanHex)) {
      lastError = '块数据必须是 32 位十六进制字符';
      showToast('数据格式错误', isError: true);
      notifyListeners();
      return;
    }
    _setBusy(true, '正在后门写入?#$globalBlock...');
    try {
      final cmd = 'hf mf csetblk --blk $globalBlock -d $cleanHex';
      _appendTerminal(TerminalLineKind.command, cmd);
      final res = await _pm3.runCommand(cmd);
      if (!res.fullText.toLowerCase().contains('failed') &&
          !res.fullText.toLowerCase().contains('error')) {
        final updatedSectors = card.sectors.map((s) => s.copy()).toList();
        for (final s in updatedSectors) {
          for (final b in s.blocks) {
            if (b.globalBlockIndex == globalBlock) {
              b.hexData = cleanHex;
              b.isRead = true;
              b.hasError = false;
            }
          }
        }
        card = card.copyWith(sectors: updatedSectors);
        lastSuccess = '后门写入?#$globalBlock 成功';
        _recordLog('Magic', '后门写块', '?#$globalBlock', OperationLogStatus.success);
        showToast('后门写入成功：块 #$globalBlock');
      } else {
        lastError = '后门写入?#$globalBlock 失败';
        _recordLog('Magic', '后门写块', '?#$globalBlock 失败', OperationLogStatus.failed);
        showToast('后门写入失败：块 #$globalBlock', isError: true);
      }
    } catch (e) {
      lastError = '后门写入失败: $e';
      _recordLog('Magic', '后门写块', '$e', OperationLogStatus.failed);
      showToast('后门写入失败?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  // =========================================================================
  // 9. 密钥库管?  // =========================================================================

  Future<bool> addKey(String rawHex, String note) async {
    final clean = rawHex.replaceAll(' ', '').trim().toUpperCase();
    if (!KeyEntry.isValidHexKey(clean)) {
      lastError = '密钥格式无效，请输入 12 位十六进制字符';
      showToast(lastError!, isError: true);
      notifyListeners();
      return false;
    }
    if (keys.any((k) => k.keyHex == clean)) {
      lastError = '密钥 $clean 已存在于密钥库中';
      showToast(lastError!, isError: true);
      notifyListeners();
      return false;
    }
    keys = [...keys, KeyEntry(keyHex: clean, note: note.trim(), builtIn: false)];
    await _keyStore.saveCustomKeys(keys);
    lastSuccess = '已添加密 $clean';
    _recordLog('密钥', '添加密钥', clean, OperationLogStatus.success);
    showToast('已添加密 $clean');
    notifyListeners();
    return true;
  }

  Future<void> removeKey(String keyHex) async {
    keys = keys.where((k) => k.builtIn || k.keyHex != keyHex).toList();
    await _keyStore.saveCustomKeys(keys);
    _recordLog('密钥', '删除密钥', keyHex, OperationLogStatus.info);
    notifyListeners();
  }

  Future<int> importKeyFile(String path) async {
    final imported = await _keyStore.importDictionary(path);
    int added = 0;
    final existing = keys.map((k) => k.keyHex).toSet();
    final updated = [...keys];
    for (final k in imported) {
      if (existing.add(k.keyHex)) {
        updated.add(k);
        added++;
      }
    }
    keys = updated;
    await _keyStore.saveCustomKeys(keys);
    lastSuccess = '成功导入 $added 条新密钥';
    _recordLog('密钥', '导入字典', '新增 $added 条密', OperationLogStatus.success);
    showToast('已导 $added 条新密钥');
    notifyListeners();
    return added;
  }

  Future<void> exportKeyFile(String path) async {
    await _keyStore.exportDictionary(keys, path);
    lastSuccess = '密钥库已导出 $path';
    _recordLog('密钥', '导出字典', path, OperationLogStatus.success);
    showToast('密钥库导出成');
    notifyListeners();
  }

  // =========================================================================
  // 10. 原始命令终端
  // =========================================================================

  Future<void> sendRawCommand(String rawCommand) async {
    final cmd = rawCommand.trim();
    if (cmd.isEmpty) return;

    if (!commandHistory.contains(cmd)) {
      commandHistory.add(cmd);
    } else {
      commandHistory.remove(cmd);
      commandHistory.add(cmd);
    }

    _appendTerminal(TerminalLineKind.command, cmd);
    if (!isConnected) {
      _appendTerminal(
        TerminalLineKind.stderr,
        '设备未连接，请先在工作台连接 COM 端口',
      );
      showToast('命令发失败：设备未连', isError: true);
      return;
    }

    _setBusy(true, '正在执行: $cmd');
    try {
      await _pm3.runCommand(cmd, timeout: const Duration(minutes: 5));
      _recordLog('终端', '执行原始命令', cmd, OperationLogStatus.info);
    } catch (e) {
      _appendTerminal(TerminalLineKind.stderr, '命令执行异常: $e');
      _recordLog('终端', '执行原始命令', '$cmd ($e)', OperationLogStatus.failed);
      showToast('命令异常?e', isError: true);
    } finally {
      _setBusy(false);
    }
  }



  @override
  void dispose() {
    _toastTimer?.cancel();
    _rawLineSub?.cancel();
    _pm3.dispose();
    super.dispose();
  }
}

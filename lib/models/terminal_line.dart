/// 终端日志条目类型
enum TerminalLineKind {
  command,
  stdout,
  stderr,
  system,
}

/// 原始命令终端单行记录
class TerminalLine {
  final DateTime timestamp;
  final TerminalLineKind kind;
  final String text;

  const TerminalLine({
    required this.timestamp,
    required this.kind,
    required this.text,
  });

  String get timeTag {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}

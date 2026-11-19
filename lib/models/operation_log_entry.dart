/// 操作日志状态
enum OperationLogStatus {
  success('成功'),
  failed('失败'),
  info('信息');

  final String label;
  const OperationLogStatus(this.label);
}

/// 操作日志条目模型
class OperationLogEntry {
  final DateTime timestamp;
  final String category; // 连接 / 读卡 / 验密 / 写入 / 破解 / Magic / 导入导出
  final String action;
  final String detail;
  final OperationLogStatus status;

  const OperationLogEntry({
    required this.timestamp,
    required this.category,
    required this.action,
    required this.detail,
    required this.status,
  });

  String get timeString {
    final h = timestamp.hour.toString().padLeft(2, '0');
    final m = timestamp.minute.toString().padLeft(2, '0');
    final s = timestamp.second.toString().padLeft(2, '0');
    return '$h:$m:$s';
  }
}

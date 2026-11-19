/// Windows 串口信息模型
class ComPortInfo {
  final String portName;
  final String description;
  final bool isProxmarkCandidate;

  const ComPortInfo({
    required this.portName,
    required this.description,
    this.isProxmarkCandidate = false,
  });

  String get displayLabel =>
      description.isEmpty ? portName : '$portName — $description';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ComPortInfo &&
          runtimeType == other.runtimeType &&
          portName == other.portName;

  @override
  int get hashCode => portName.hashCode;
}

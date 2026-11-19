/// 批处理脚本编排：单步动作类型
enum PipelineStepKind {
  readCardInfo('读取卡片信息', 'hf 14a info + hf mf info'),
  verifyKeys('批量验证密钥', '使用当前密钥库验证所有扇区'),
  readAllSectors('读取全卡数据', '读取所有已解锁扇区的块数据'),
  nestedAttack('Nested 密钥还原', '基于已知密钥与 PRNG 漏洞恢复其余扇区密钥'),
  exportBin('导出 .bin Dump', '自动保存当前卡片数据到临时/桌面目录'),
  customCommand('自定义 PM3 命令', '执行任意 Proxmark3 命令');

  final String label;
  final String description;
  const PipelineStepKind(this.label, this.description);
}

/// 批处理流程中的单个步骤
class PipelineStep {
  final String id;
  final PipelineStepKind kind;
  final String customCommand;
  final bool enabled;

  const PipelineStep({
    required this.id,
    required this.kind,
    this.customCommand = '',
    this.enabled = true,
  });

  PipelineStep copyWith({
    PipelineStepKind? kind,
    String? customCommand,
    bool? enabled,
  }) {
    return PipelineStep(
      id: id,
      kind: kind ?? this.kind,
      customCommand: customCommand ?? this.customCommand,
      enabled: enabled ?? this.enabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind.name,
        'customCommand': customCommand,
        'enabled': enabled,
      };

  factory PipelineStep.fromJson(Map<String, dynamic> json) => PipelineStep(
        id: json['id'] as String? ?? DateTime.now().microsecondsSinceEpoch.toString(),
        kind: PipelineStepKind.values.firstWhere(
          (e) => e.name == json['kind'],
          orElse: () => PipelineStepKind.customCommand,
        ),
        customCommand: json['customCommand'] as String? ?? '',
        enabled: json['enabled'] as bool? ?? true,
      );
}

/// 已保存的批处理流程模板
class PipelineWorkflow {
  final String id;
  final String name;
  final List<PipelineStep> steps;

  const PipelineWorkflow({
    required this.id,
    required this.name,
    required this.steps,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'steps': steps.map((s) => s.toJson()).toList(),
      };

  factory PipelineWorkflow.fromJson(Map<String, dynamic> json) =>
      PipelineWorkflow(
        id: json['id'] as String? ?? '',
        name: json['name'] as String? ?? '未命名流程',
        steps: (json['steps'] as List<dynamic>? ?? [])
            .whereType<Map<String, dynamic>>()
            .map(PipelineStep.fromJson)
            .toList(),
      );
}

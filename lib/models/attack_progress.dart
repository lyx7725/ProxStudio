/// 密钥还原算法类型
enum AttackType {
  nested('Nested'),
  hardnested('Hardnested'),
  darkside('Darkside');

  final String label;
  const AttackType(this.label);
}

/// 破解攻击实时进度模型
class AttackProgress {
  final bool running;
  final AttackType? type;
  final double? progress; // 0.0 ~ 1.0，null 表示不确定进度条
  final String stageText;
  final int foundKeysCount;
  final Map<int, String> foundKeyA;
  final Map<int, String> foundKeyB;
  final String? error;

  const AttackProgress({
    this.running = false,
    this.type,
    this.progress,
    this.stageText = '',
    this.foundKeysCount = 0,
    this.foundKeyA = const {},
    this.foundKeyB = const {},
    this.error,
  });

  AttackProgress copyWith({
    bool? running,
    AttackType? type,
    double? progress,
    bool clearProgress = false,
    String? stageText,
    int? foundKeysCount,
    Map<int, String>? foundKeyA,
    Map<int, String>? foundKeyB,
    String? error,
    bool clearError = false,
  }) {
    return AttackProgress(
      running: running ?? this.running,
      type: type ?? this.type,
      progress: clearProgress ? null : (progress ?? this.progress),
      stageText: stageText ?? this.stageText,
      foundKeysCount: foundKeysCount ?? this.foundKeysCount,
      foundKeyA: foundKeyA ?? this.foundKeyA,
      foundKeyB: foundKeyB ?? this.foundKeyB,
      error: clearError ? null : (error ?? this.error),
    );
  }
}

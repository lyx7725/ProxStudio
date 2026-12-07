/// 命令中心：单个参数选项定义（由 `--fulltext` 的 options 段自动解析）
class Pm3CommandOption {
  final String? shortFlag; // 例如 -k
  final String? longFlag; // 例如 --key
  final String? valuePlaceholder; // 例如 <hex>, <dec>, <fn>
  final String? positionalName; // 非 flag 位置参数，例如 <string>
  final String description;
  final List<String> enumChoices; // 从描述如 <16|32|40|64> 提取出的可选项

  const Pm3CommandOption({
    this.shortFlag,
    this.longFlag,
    this.valuePlaceholder,
    this.positionalName,
    required this.description,
    this.enumChoices = const [],
  });

  bool get isBooleanFlag =>
      positionalName == null && valuePlaceholder == null;

  bool get isPositional => positionalName != null;

  String get displayName {
    if (positionalName != null) return positionalName!;
    if (longFlag != null && shortFlag != null) return '$shortFlag / $longFlag';
    return longFlag ?? shortFlag ?? '';
  }

  /// 生成命令行片段
  String? buildArg(String? textValue, bool boolValue) {
    if (isPositional) {
      final v = textValue?.trim() ?? '';
      return v.isEmpty ? null : v;
    }
    if (isBooleanFlag) {
      if (!boolValue) return null;
      return longFlag ?? shortFlag;
    }
    final v = textValue?.trim() ?? '';
    if (v.isEmpty) return null;
    final flag = longFlag ?? shortFlag;
    if (flag == null) return v;
    final needsQuotes = v.contains(' ') && !v.startsWith('"');
    return '$flag ${needsQuotes ? '"$v"' : v}';
  }
}

/// 单条 Proxmark3 命令规格
class Pm3CommandSpec {
  final String fullCommand; // 例如 "hf mf rdbl"
  final String categoryPath; // 例如 "hf mf"
  final String topGroup; // 例如 "hf"
  final String name; // 例如 "rdbl"
  final bool availableOffline;
  final String description;
  final String usage;
  final List<Pm3CommandOption> options;
  final List<String> examples;

  const Pm3CommandSpec({
    required this.fullCommand,
    required this.categoryPath,
    required this.topGroup,
    required this.name,
    required this.availableOffline,
    required this.description,
    required this.usage,
    required this.options,
    required this.examples,
  });
}

/// 密钥库条目模型
class KeyEntry {
  final String keyHex; // 12 位大写十六进制字符
  final String note;
  final bool builtIn;

  const KeyEntry({
    required this.keyHex,
    this.note = '',
    this.builtIn = false,
  });

  Map<String, dynamic> toJson() => {
        'keyHex': keyHex,
        'note': note,
        'builtIn': builtIn,
      };

  factory KeyEntry.fromJson(Map<String, dynamic> json) => KeyEntry(
        keyHex: (json['keyHex'] as String? ?? '').toUpperCase(),
        note: json['note'] as String? ?? '',
        builtIn: json['builtIn'] as bool? ?? false,
      );

  static bool isValidHexKey(String input) {
    final clean = input.replaceAll(' ', '').trim();
    return RegExp(r'^[0-9A-Fa-f]{12}$').hasMatch(clean);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is KeyEntry &&
          runtimeType == other.runtimeType &&
          keyHex == other.keyHex;

  @override
  int get hashCode => keyHex.hashCode;
}

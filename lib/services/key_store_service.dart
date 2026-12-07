import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/key_entry.dart';

/// 密钥库管理服务：内置常用默认密钥 + 自定义密钥持久化 + 导入导出 .dic/.txt
class KeyStoreService {
  static const String _prefsKey = 'pm3_gui_custom_keys_v1';

  static const List<KeyEntry> builtInKeys = [
    KeyEntry(keyHex: 'FFFFFFFFFFFF', note: '出厂默认全 F 密钥', builtIn: true),
    KeyEntry(keyHex: 'A0A1A2A3A4A5', note: 'MAD 标准应用密钥', builtIn: true),
    KeyEntry(keyHex: 'D3F7D3F7D3F7', note: 'NDEF 标准密钥', builtIn: true),
    KeyEntry(keyHex: '000000000000', note: '全零默认密钥', builtIn: true),
    KeyEntry(keyHex: 'B0B1B2B3B4B5', note: '常用测试密钥 B', builtIn: true),
    KeyEntry(keyHex: '4D3A99C351DD', note: '常用门禁/公交密钥 1', builtIn: true),
    KeyEntry(keyHex: '1A982C7E459A', note: '常用门禁/公交密钥 2', builtIn: true),
    KeyEntry(keyHex: 'AABBCCDDEEFF', note: '常用顺序测试密钥', builtIn: true),
    KeyEntry(keyHex: '714C5C886E97', note: '常用门禁默认密钥 3', builtIn: true),
    KeyEntry(keyHex: '587EE5F9350F', note: '常用门禁默认密钥 4', builtIn: true),
    KeyEntry(keyHex: 'A0478CC39091', note: '常用门禁默认密钥 5', builtIn: true),
    KeyEntry(keyHex: '533CB6C723F6', note: '常用门禁默认密钥 6', builtIn: true),
    KeyEntry(keyHex: '8FD0A4F256E9', note: '常用门禁默认密钥 7', builtIn: true),
    KeyEntry(keyHex: '1234567890AB', note: '数字测试密钥', builtIn: true),
  ];

  Future<List<KeyEntry>> loadKeys() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefsKey);
    final List<KeyEntry> custom = [];
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw) as List<dynamic>;
        for (final item in decoded) {
          if (item is Map<String, dynamic>) {
            final entry = KeyEntry.fromJson(item);
            if (KeyEntry.isValidHexKey(entry.keyHex)) {
              custom.add(entry);
            }
          }
        }
      } catch (_) {}
    }

    // 合并内置与自定义（去重，内置排在前面）
    final seen = <String>{};
    final result = <KeyEntry>[];
    for (final k in builtInKeys) {
      if (seen.add(k.keyHex)) result.add(k);
    }
    for (final k in custom) {
      if (seen.add(k.keyHex)) result.add(k);
    }
    return result;
  }

  Future<void> saveCustomKeys(List<KeyEntry> allKeys) async {
    final prefs = await SharedPreferences.getInstance();
    final customOnly = allKeys.where((k) => !k.builtIn).toList();
    await prefs.setString(
      _prefsKey,
      jsonEncode(customOnly.map((e) => e.toJson()).toList()),
    );
  }

  /// 生成临时 .dic 字典文件供 `hf mf chk -f <path>` 批量验证使用
  Future<String> writeTempDictionaryFile(List<KeyEntry> keys) async {
    Directory dir;
    try {
      dir = await getTemporaryDirectory();
    } catch (_) {
      dir = Directory.systemTemp;
    }
    final filePath = p.join(dir.path, 'pm3_gui_keys.dic');
    final lines = keys.map((k) => k.keyHex).toList();
    await File(filePath).writeAsString('${lines.join('\n')}\n', flush: true);
    return filePath;
  }

  /// 从 .dic / .txt 文件导入密钥（每行一个 12 位 hex，支持 # 或 ; 注释）
  Future<List<KeyEntry>> importDictionary(String filePath) async {
    final content = await File(filePath).readAsString();
    final lines = content.split(RegExp(r'\r?\n'));
    final imported = <KeyEntry>[];
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.isEmpty ||
          trimmed.startsWith('#') ||
          trimmed.startsWith(';')) {
        continue;
      }
      final parts = trimmed.split(RegExp(r'\s+'));
      final hex = parts.first.toUpperCase();
      if (KeyEntry.isValidHexKey(hex)) {
        final note = parts.length > 1
            ? parts.sublist(1).join(' ').replaceFirst(RegExp(r'^[#;]\s*'), '')
            : '导入密钥';
        imported.add(KeyEntry(keyHex: hex, note: note, builtIn: false));
      }
    }
    return imported;
  }

  /// 导出密钥库到 .dic 文件
  Future<void> exportDictionary(List<KeyEntry> keys, String filePath) async {
    final buf = StringBuffer('# PM3 GUI Mifare Key Dictionary\n');
    for (final k in keys) {
      if (k.note.isNotEmpty) {
        buf.writeln('${k.keyHex} # ${k.note}');
      } else {
        buf.writeln(k.keyHex);
      }
    }
    await File(filePath).writeAsString(buf.toString(), flush: true);
  }
}

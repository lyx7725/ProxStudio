import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import '../models/pm3_command_spec.dart';
import 'pm3_process_service.dart';

/// 解析 `proxmark3.exe --fulltext` 输出，构建全量命令树与参数表单模型
class Pm3CommandRegistry {
  static final RegExp _dividerRegex = RegExp(r'^-{20,}\s*$');
  static final RegExp _sectionBannerRegex = RegExp(r'^={20,}\s*$');

  /// 直接在后台执行 `proxmark3.exe --fulltext` 并解析全部命令
  static Future<List<Pm3CommandSpec>> loadFromClient(String exePath) async {
    if (!await File(exePath).exists()) return [];
    final workingDir = p.dirname(exePath);
    final res = await Process.run(
      exePath,
      ['--fulltext'],
      workingDirectory: workingDir,
      environment: Pm3ProcessService.buildClientEnvironment(workingDir),
      stdoutEncoding: const Utf8Codec(allowMalformed: true),
      stderrEncoding: const Utf8Codec(allowMalformed: true),
    );
    final output = (res.stdout as String?) ?? '';
    if (output.isEmpty) return [];
    return parseFulltext(output);
  }

  /// 解析 `--fulltext` 文本为结构化命令列表
  static List<Pm3CommandSpec> parseFulltext(String rawText) {
    final lines = rawText.split(RegExp(r'\r?\n'));
    final List<Pm3CommandSpec> commands = [];

    // 按 `--------------------` 切分出每个命令块
    final List<List<String>> blocks = [];
    List<String>? current;

    for (final line in lines) {
      if (_dividerRegex.hasMatch(line)) {
        if (current != null && current.isNotEmpty) {
          blocks.add(current);
        }
        current = [];
        continue;
      }
      if (_sectionBannerRegex.hasMatch(line)) {
        if (current != null && current.isNotEmpty) {
          blocks.add(current);
        }
        current = null;
        continue;
      }
      current?.add(line);
    }
    if (current != null && current.isNotEmpty) {
      blocks.add(current);
    }

    for (final block in blocks) {
      final parsed = _parseBlock(block);
      if (parsed != null) {
        commands.add(parsed);
      }
    }
    return commands;
  }

  static Pm3CommandSpec? _parseBlock(List<String> block) {
    if (block.length < 3) return null;
    final firstLine = block.first.trim();
    if (firstLine.isEmpty ||
        firstLine == 'help' ||
        firstLine.endsWith(' help') ||
        firstLine.startsWith('syntax:')) {
      return null;
    }

    // 确认第二行包含 available offline:
    final secondLine = block[1].trim().toLowerCase();
    if (!secondLine.startsWith('available offline:')) {
      return null;
    }
    final availableOffline = secondLine.contains('yes');

    final parts = firstLine.split(RegExp(r'\s+'));
    final topGroup = parts.length > 1 ? parts.first : 'general';
    final categoryPath =
        parts.length > 1 ? parts.sublist(0, parts.length - 1).join(' ') : 'general';
    final name = parts.last;

    String section = 'desc';
    final descLines = <String>[];
    final usageLines = <String>[];
    final optionLines = <String>[];
    final exampleLines = <String>[];

    for (int i = 2; i < block.length; i++) {
      final line = block[i];
      final trimmed = line.trim();
      final lower = trimmed.toLowerCase();

      if (lower == 'usage:') {
        section = 'usage';
        continue;
      } else if (lower == 'options:') {
        section = 'options';
        continue;
      } else if (lower == 'examples/notes:' || lower == 'examples:') {
        section = 'examples';
        continue;
      }

      if (trimmed.isEmpty) continue;
      switch (section) {
        case 'desc':
          descLines.add(trimmed);
          break;
        case 'usage':
          usageLines.add(trimmed);
          break;
        case 'options':
          optionLines.add(line);
          break;
        case 'examples':
          exampleLines.add(trimmed);
          break;
      }
    }

    final options = _parseOptions(optionLines);

    return Pm3CommandSpec(
      fullCommand: firstLine,
      categoryPath: categoryPath,
      topGroup: topGroup,
      name: name,
      availableOffline: availableOffline,
      description: descLines.join(' '),
      usage: usageLines.join('\n'),
      options: options,
      examples: exampleLines,
    );
  }

  static List<Pm3CommandOption> _parseOptions(List<String> lines) {
    final List<Pm3CommandOption> result = [];
    // 例:
    //     -h, --help                     This help
    //     -k, --key <hex>                key, 6 hex bytes
    //     --blk <dec>                    block number
    //     -a                             input key type is key A (def)
    //     <string>                       message line you want inserted
    final flagOpt = RegExp(
      r'^\s*(?:(-[a-zA-Z0-9]),\s*)?(--[a-zA-Z0-9_-]+|-[a-zA-Z0-9])(?:\s+(<[^>]+>|\[[^\]]+\]))?\s{2,}(.+)$',
    );
    final posOpt = RegExp(r'^\s*(<[^>]+>)\s{2,}(.+)$');

    for (final raw in lines) {
      final fm = flagOpt.firstMatch(raw);
      if (fm != null) {
        final sFlag = fm.group(1);
        final lOrSFlag = fm.group(2)!;
        final placeholder = fm.group(3);
        final desc = fm.group(4)!.trim();

        String? shortFlag = sFlag;
        String? longFlag;
        if (lOrSFlag.startsWith('--')) {
          longFlag = lOrSFlag;
        } else {
          shortFlag ??= lOrSFlag;
        }

        // 跳过 -h / --help
        if (shortFlag == '-h' || longFlag == '--help') continue;

        final enums = _extractEnumChoices(desc);
        result.add(
          Pm3CommandOption(
            shortFlag: shortFlag,
            longFlag: longFlag,
            valuePlaceholder: placeholder,
            description: desc,
            enumChoices: enums,
          ),
        );
        continue;
      }

      final pm = posOpt.firstMatch(raw);
      if (pm != null) {
        final pos = pm.group(1)!;
        final desc = pm.group(2)!.trim();
        result.add(
          Pm3CommandOption(
            positionalName: pos,
            description: desc,
            enumChoices: _extractEnumChoices(desc),
          ),
        );
      }
    }
    return result;
  }

  static List<String> _extractEnumChoices(String desc) {
    final m = RegExp(r'<([^>|]+(?:\|[^>|]+)+)>').firstMatch(desc);
    if (m == null) return const [];
    return m.group(1)!.split('|').map((e) => e.trim()).toList();
  }

  /// 从任意命令的原始输出中提取结构化键值对卡片数据
  static Map<String, String> extractStructuredSummary(List<String> lines) {
    final Map<String, String> summary = {};
    final kvRegex = RegExp(
      r'^(?:\[\+\]|\[=\]|\[!\])?\s*([A-Za-z0-9 /\-\(\)]{2,28}?)\s*(?:\.{2,}|:)\s*(.+)$',
    );
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty || line.startsWith('---')) continue;
      final m = kvRegex.firstMatch(line);
      if (m != null) {
        final k = m.group(1)!.trim();
        final v = m.group(2)!.trim();
        if (k.isNotEmpty && v.isNotEmpty && !summary.containsKey(k)) {
          summary[k] = v;
        }
      }
    }
    return summary;
  }
}

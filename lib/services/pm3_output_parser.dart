import '../models/mifare_card.dart';

/// 解析 Iceman RRG Proxmark3 客户端输出
class Pm3OutputParser {
  static final RegExp _ansiEscape = RegExp(r'\x1B\[[0-9;?]*[A-Za-z]');

  /// 剥离 ANSI 颜色和光标控制码
  static String stripAnsi(String input) {
    return input.replaceAll(_ansiEscape, '');
  }

  /// 从启动握手或 `hw version` / `hw status` 输出中提取固件版本号
  static String? parseFirmwareVersion(List<String> lines) {
    for (final raw in lines) {
      final line = stripAnsi(raw).trim();
      // 例: "[=]  OS......... Iceman/master/v4.16717-123-gabcdef 2023-..."
      // 或: "OS......... v4.16717"
      final osMatch = RegExp(
        r'OS\.+[:\s]+([^\s]+(?:\s+\d{4}-\d{2}-\d{2})?)',
        caseSensitive: false,
      ).firstMatch(line);
      if (osMatch != null) {
        return osMatch.group(1)!.trim();
      }
      // 例: "[+] Iceman/master/v4.16717"
      final verMatch = RegExp(
        r'(Iceman[^\s]*v\d+\.\d+[^\s]*|RRG[^\s]*v\d+\.\d+[^\s]*|v\d+\.\d{4,6}[^\s]*)',
        caseSensitive: false,
      ).firstMatch(line);
      if (verMatch != null) {
        return verMatch.group(1)!.trim();
      }
    }
    return null;
  }

  /// 解析 `hf 14a info` 或 `hf mf info` 返回的卡片基本信息
  static CardBasicInfo? parseCardInfo(List<String> lines) {
    String? uid;
    String? atqa;
    String? sak;
    MifareCardType type = MifareCardType.unknown;
    String? magicType;
    bool prngWeak = false;

    for (final raw in lines) {
      final line = stripAnsi(raw).trim();

      // UID: e.g. "[+]  UID: 12 34 56 78" or "[+] UID: 12 34 56 78"
      final uidMatch =
          RegExp(r'UID\s*:\s*([0-9A-Fa-f]{2}(?:\s+[0-9A-Fa-f]{2})+)')
              .firstMatch(line);
      if (uidMatch != null) {
        uid = uidMatch.group(1)!.replaceAll(RegExp(r'\s+'), ' ').toUpperCase();
      }

      final atqaMatch =
          RegExp(r'ATQA\s*:\s*([0-9A-Fa-f]{2}\s+[0-9A-Fa-f]{2})')
              .firstMatch(line);
      if (atqaMatch != null) {
        atqa = atqaMatch.group(1)!.replaceAll(RegExp(r'\s+'), ' ').toUpperCase();
      }

      final sakMatch =
          RegExp(r'SAK\s*:\s*([0-9A-Fa-f]{2})').firstMatch(line);
      if (sakMatch != null) {
        sak = sakMatch.group(1)!.toUpperCase();
      }

      final lower = line.toLowerCase();
      if (lower.contains('mifare mini')) {
        type = MifareCardType.mini;
      } else if (lower.contains('mifare classic 1k') ||
          lower.contains('1k') && lower.contains('mifare')) {
        type = MifareCardType.classic1k;
      } else if (lower.contains('mifare classic 2k') ||
          lower.contains('2k') && lower.contains('mifare')) {
        type = MifareCardType.classic2k;
      } else if (lower.contains('mifare classic 4k') ||
          lower.contains('4k') && lower.contains('mifare')) {
        type = MifareCardType.classic4k;
      }

      if (lower.contains('magic capabilities')) {
        if (lower.contains('gen 1a') || lower.contains('gen1a')) {
          magicType = 'Gen1a (UID)';
        } else if (lower.contains('gen 2') || lower.contains('gen2')) {
          magicType = 'Gen2 (CUID)';
        } else if (lower.contains('gen 3') || lower.contains('gen3')) {
          magicType = 'Gen3 (APDU)';
        } else if (lower.contains('gen 4') || lower.contains('gtu')) {
          magicType = 'Gen4 (GTU)';
        } else if (!lower.contains('none') && !lower.contains('normal')) {
          magicType = 'Magic Card';
        }
      } else if (lower.contains('gen 1a') && lower.contains('magic')) {
        magicType = 'Gen1a (UID)';
      }

      if (lower.contains('prng detection') && lower.contains('weak')) {
        prngWeak = true;
      }
    }

    // 根据 SAK 兜底推断卡片类型
    if (type == MifareCardType.unknown && sak != null) {
      switch (sak) {
        case '09':
          type = MifareCardType.mini;
          break;
        case '08':
        case '88':
          type = MifareCardType.classic1k;
          break;
        case '18':
          type = MifareCardType.classic4k;
          break;
      }
    }

    if (uid == null) return null;
    if (type == MifareCardType.unknown) {
      type = MifareCardType.classic1k;
    }

    return CardBasicInfo(
      uid: uid,
      atqa: atqa ?? '-- --',
      sak: sak ?? '--',
      type: type,
      magicType: magicType,
      prngWeak: prngWeak,
    );
  }

  /// 解析 `hf mf chk` 输出，返回每个扇区的 KeyA/KeyB 映射
  static ChkResult parseChkResult(List<String> lines) {
    final Map<int, String> keyA = {};
    final Map<int, String> keyB = {};

    // Iceman 2026 表格行格式:
    // [+]  000 | 003 | FFFFFFFFFFFF | 1 | FFFFFFFFFFFF | 1
    final tableRow2026 = RegExp(
      r'(?:\[\+\]\s*)?(\d{1,3})\s*\|\s*\d{1,3}\s*\|\s*([0-9A-Fa-f\-]{12})\s*\|\s*([01\?])\s*\|\s*([0-9A-Fa-f\-]{12})\s*\|\s*([01\?])',
    );
    // 旧版 Iceman 表格行格式:
    // | 000 | FFFFFFFFFFFF | 1 | FFFFFFFFFFFF | 1 |
    final tableRow = RegExp(
      r'\|\s*(\d{1,3})\s*\|\s*([0-9A-Fa-f\-]{12})\s*\|\s*([01\?])\s*\|\s*([0-9A-Fa-f\-]{12})\s*\|\s*([01\?])\s*\|',
    );
    // 单行发现格式:
    // [+] found valid key [ A ] sector: 000 key: FFFFFFFFFFFF
    // 或 [+] found key A: FFFFFFFFFFFF (sector 0)
    final foundKeyLine = RegExp(
      r'found.*?key.*?\b([AB])\b.*?sector[:\s]+(\d+).*?([0-9A-Fa-f]{12})',
      caseSensitive: false,
    );
    final foundKeyAlt = RegExp(
      r'sector[:\s]+(\d+).*?key\s*([AB])[:\s]+([0-9A-Fa-f]{12})',
      caseSensitive: false,
    );

    for (final raw in lines) {
      final line = stripAnsi(raw);
      final tm = tableRow2026.firstMatch(line) ?? tableRow.firstMatch(line);
      if (tm != null) {
        final sec = int.tryParse(tm.group(1)!);
        if (sec != null) {
          final kA = tm.group(2)!.toUpperCase();
          final vA = tm.group(3);
          final kB = tm.group(4)!.toUpperCase();
          final vB = tm.group(5);
          if (vA == '1' && !kA.contains('-')) {
            keyA[sec] = kA;
          }
          if (vB == '1' && !kB.contains('-')) {
            keyB[sec] = kB;
          }
        }
        continue;
      }

      final fm = foundKeyLine.firstMatch(line);
      if (fm != null) {
        final type = fm.group(1)!.toUpperCase();
        final sec = int.tryParse(fm.group(2)!);
        final key = fm.group(3)!.toUpperCase();
        if (sec != null) {
          if (type == 'A') keyA[sec] = key;
          if (type == 'B') keyB[sec] = key;
        }
        continue;
      }

      final am = foundKeyAlt.firstMatch(line);
      if (am != null) {
        final sec = int.tryParse(am.group(1)!);
        final type = am.group(2)!.toUpperCase();
        final key = am.group(3)!.toUpperCase();
        if (sec != null) {
          if (type == 'A') keyA[sec] = key;
          if (type == 'B') keyB[sec] = key;
        }
      }
    }

    return ChkResult(keyA: keyA, keyB: keyB);
  }

  /// 解析块数据输出（支持 `hf mf rdbl`, `hf mf rdsc`, `hf mf dump`, `hf mf cgetsc` 等）
  /// 返回 Map<全局块号, 32位大写Hex字符串>
  static Map<int, String> parseBlockData(List<String> lines) {
    final Map<int, String> blocks = {};

    // 格式1: `[+]  0 | 00 11 22 33 44 55 66 77 88 99 AA BB CC DD EE FF | ...`
    // 格式2: `| 000 | 00 11 22 33 44 55 66 77 88 99 AA BB CC DD EE FF | ...`
    // 格式3: `[+] block 00 data: 00 11 22 ...` 或 `00 | 00112233...`
    final spacedHexPattern = RegExp(
      r'(?:\[\+\]|\|)?\s*(?:block\s*)?(\d{1,3})\s*(?:\||:)\s*((?:[0-9A-Fa-f]{2}\s+){15}[0-9A-Fa-f]{2})',
      caseSensitive: false,
    );
    final compactHexPattern = RegExp(
      r'(?:\[\+\]|\|)?\s*(?:block\s*)?(\d{1,3})\s*(?:\||:)\s*([0-9A-Fa-f]{32})\b',
      caseSensitive: false,
    );

    for (final raw in lines) {
      final line = stripAnsi(raw);
      final sm = spacedHexPattern.firstMatch(line);
      if (sm != null) {
        final idx = int.tryParse(sm.group(1)!);
        if (idx != null) {
          final hex = sm.group(2)!.replaceAll(RegExp(r'\s+'), '').toUpperCase();
          if (hex.length == 32) {
            blocks[idx] = hex;
          }
        }
        continue;
      }
      final cm = compactHexPattern.firstMatch(line);
      if (cm != null) {
        final idx = int.tryParse(cm.group(1)!);
        if (idx != null) {
          final hex = cm.group(2)!.toUpperCase();
          if (hex.length == 32) {
            blocks[idx] = hex;
          }
        }
      }
    }

    return blocks;
  }

  /// 从单行输出中实时提取破解攻击进度、阶段和发现的密钥
  static AttackLineUpdate? parseAttackProgressLine(String rawLine) {
    final line = stripAnsi(rawLine).trim();
    if (line.isEmpty) return null;

    double? progress;
    String? stageText;
    int? sector;
    String? keyType;
    String? foundKey;

    // 匹配百分比: "45.2%" 或 "45%" 或 "( 45% )"
    final pctMatch = RegExp(r'(\d{1,3}(?:\.\d+)?)\s*%').firstMatch(line);
    if (pctMatch != null) {
      final val = double.tryParse(pctMatch.group(1)!);
      if (val != null && val >= 0 && val <= 100) {
        progress = val / 100.0;
      }
    }

    // 匹配进度分数: "12 / 16" 或 "sector 3/16"
    if (progress == null) {
      final fracMatch = RegExp(r'\b(\d+)\s*/\s*(\d+)\b').firstMatch(line);
      if (fracMatch != null) {
        final a = double.tryParse(fracMatch.group(1)!);
        final b = double.tryParse(fracMatch.group(2)!);
        if (a != null && b != null && b > 0 && a <= b) {
          progress = a / b;
        }
      }
    }

    // 匹配阶段关键词
    final lower = line.toLowerCase();
    if (lower.contains('acquire') || lower.contains('nonces')) {
      stageText = '正在采集加密随机数 (Nonces)...';
    } else if (lower.contains('bitflip') || lower.contains('sum')) {
      stageText = '正在分析 Bitflip 与奇偶校验表...';
    } else if (lower.contains('bruteforce') || lower.contains('threads')) {
      stageText = '正在多线程爆破密钥空间...';
    } else if (lower.contains('darkside')) {
      stageText = '正在执行 Darkside 弱密钥探测...';
    } else if (lower.contains('nested')) {
      stageText = '正在执行 Nested 嵌套认证还原...';
    } else if (lower.contains('found valid key') || lower.contains('found key')) {
      stageText = '已找到密钥！';
    }

    // 匹配单行发现密钥:
    // e.g. "[+] found valid key [ B ] sector: 003 key: AABBCCDDEEFF"
    // e.g. "[+] found key for sector 0, key A: FFFFFFFFFFFF"
    final altKey = RegExp(
      r'key\s*\[\s*([AB])\s*\].*?sector[:\s]+(\d+).*?([0-9A-Fa-f]{12})',
      caseSensitive: false,
    ).firstMatch(line);
    if (altKey != null) {
      keyType = altKey.group(1)!.toUpperCase();
      sector = int.tryParse(altKey.group(2)!);
      foundKey = altKey.group(3)!.toUpperCase();
    } else {
      final keyMatch = RegExp(
        r'sector[:\s]+(\d+).*?key\s*([AB])?[:\s]+([0-9A-Fa-f]{12})',
        caseSensitive: false,
      ).firstMatch(line);
      if (keyMatch != null) {
        sector = int.tryParse(keyMatch.group(1)!);
        keyType = keyMatch.group(2)?.toUpperCase() ?? 'A';
        foundKey = keyMatch.group(3)!.toUpperCase();
      } else {
        final darksideKey = RegExp(
          r'found\s+valid\s+key\s*\[\s*([0-9A-Fa-f]{12})\s*\]',
          caseSensitive: false,
        ).firstMatch(line);
        if (darksideKey != null) {
          keyType = 'A';
          sector = 0;
          foundKey = darksideKey.group(1)!.toUpperCase();
        }
      }
    }

    // 仅记录有用的进展或错误行
    if (progress != null ||
        stageText != null ||
        foundKey != null ||
        lower.contains('uid:') ||
        lower.contains('time') ||
        lower.contains('err') ||
        lower.contains('fail')) {
      return AttackLineUpdate(
        progress: progress,
        stageText: stageText ?? line,
        sector: sector,
        keyType: keyType,
        foundKey: foundKey,
        rawLine: line,
      );
    }
    return null;
  }
}

class CardBasicInfo {
  final String uid;
  final String atqa;
  final String sak;
  final MifareCardType type;
  final String? magicType;
  final bool prngWeak;

  const CardBasicInfo({
    required this.uid,
    required this.atqa,
    required this.sak,
    required this.type,
    this.magicType,
    this.prngWeak = false,
  });
}

class ChkResult {
  final Map<int, String> keyA;
  final Map<int, String> keyB;

  const ChkResult({required this.keyA, required this.keyB});

  bool get isEmpty => keyA.isEmpty && keyB.isEmpty;
}

class AttackLineUpdate {
  final double? progress;
  final String stageText;
  final int? sector;
  final String? keyType;
  final String? foundKey;
  final String rawLine;

  const AttackLineUpdate({
    this.progress,
    required this.stageText,
    this.sector,
    this.keyType,
    this.foundKey,
    required this.rawLine,
  });
}

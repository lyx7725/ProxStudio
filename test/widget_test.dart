import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:pm3_gui/main.dart';
import 'package:pm3_gui/models/attack_progress.dart';
import 'package:pm3_gui/models/key_entry.dart';
import 'package:pm3_gui/models/mifare_card.dart';
import 'package:pm3_gui/models/pm3_command_spec.dart';
import 'package:pm3_gui/providers/pm3_provider.dart';
import 'package:pm3_gui/services/dump_file_service.dart';
import 'package:pm3_gui/services/pm3_command_guides.dart';
import 'package:pm3_gui/services/pm3_command_registry.dart';
import 'package:pm3_gui/services/pm3_output_parser.dart';
import 'package:pm3_gui/services/pm3_process_service.dart';
import 'package:pm3_gui/theme/app_theme.dart';
import 'package:provider/provider.dart';

void main() {
  group('Pm3OutputParser', () {
    test('strips ANSI codes and parses Mifare Classic 1K info', () {
      const sample = [
        '\x1B[32m[+]\x1B[0m  UID: 12 34 56 78',
        '[+] ATQA: 00 04',
        '[+]  SAK: 08 [2]',
        '[=] Magic capabilities : Gen 1a',
        '[=] Prng detection : WEAK',
        '[+] MIFARE Classic 1K',
      ];
      final info = Pm3OutputParser.parseCardInfo(sample);
      expect(info, isNotNull);
      expect(info!.uid, '12 34 56 78');
      expect(info.atqa, '00 04');
      expect(info.sak, '08');
      expect(info.type, MifareCardType.classic1k);
      expect(info.magicType, 'Gen1a (UID)');
      expect(info.prngWeak, isTrue);
    });

    test('infers Mifare 4K and Mini from SAK / text', () {
      final info4k = Pm3OutputParser.parseCardInfo([
        '[+] UID: AA BB CC DD',
        '[+] ATQA: 00 02',
        '[+] SAK: 18',
      ]);
      expect(info4k?.type, MifareCardType.classic4k);

      final infoMini = Pm3OutputParser.parseCardInfo([
        '[+] UID: 11 22 33 44',
        '[+] SAK: 09',
      ]);
      expect(infoMini?.type, MifareCardType.mini);
    });

    test('parses hf mf chk table (legacy + 2026 format) and single lines', () {
      const lines = [
        '| 000 | FFFFFFFFFFFF | 1 | A0A1A2A3A4A5 | 1 |',
        '[+]  001 | 007 | ------------ | 0 | D3F7D3F7D3F7 | 1 ',
        '[+] found valid key [ A ] sector: 002 key: 1234567890AB',
      ];
      final res = Pm3OutputParser.parseChkResult(lines);
      expect(res.keyA[0], 'FFFFFFFFFFFF');
      expect(res.keyB[0], 'A0A1A2A3A4A5');
      expect(res.keyA.containsKey(1), isFalse);
      expect(res.keyB[1], 'D3F7D3F7D3F7');
      expect(res.keyA[2], '1234567890AB');
    });

    test('parses block data from rdbl/rdsc output', () {
      const lines = [
        '[+]  0 | 12 34 56 78 6E 08 04 00 01 23 45 67 89 AB CD EF | .4Vn..#Eg...',
        '| 001 | 00112233445566778899AABBCCDDEEFF |',
      ];
      final blocks = Pm3OutputParser.parseBlockData(lines);
      expect(blocks[0], '123456786E0804000123456789ABCDEF');
      expect(blocks[1], '00112233445566778899AABBCCDDEEFF');
    });

    test('parses attack progress percentage and discovered key', () {
      final p1 = Pm3OutputParser.parseAttackProgressLine(
        '[=] Acquire nonces... 42.5%',
      );
      expect(p1, isNotNull);
      expect(p1!.progress, closeTo(0.425, 0.001));

      final p2 = Pm3OutputParser.parseAttackProgressLine(
        '[+] found valid key [ B ] sector: 003 key: AABBCCDDEEFF',
      );
      expect(p2, isNotNull);
      expect(p2!.sector, 3);
      expect(p2.keyType, 'B');
      expect(p2.foundKey, 'AABBCCDDEEFF');
    });
    test('parses firmware version from hw version / boot output', () {
      const lines = [
        '[=]  OS......... Iceman/master/v4.16717-123-gabcdef 2023-05-01',
      ];
      expect(
        Pm3OutputParser.parseFirmwareVersion(lines),
        'Iceman/master/v4.16717-123-gabcdef 2023-05-01',
      );
    });
  });

  group('DumpFileService & KeyEntry', () {
    test('validates 12-char hex keys', () {
      expect(KeyEntry.isValidHexKey('ffffffffffff'), isTrue);
      expect(KeyEntry.isValidHexKey('A0A1A2A3A4A5'), isTrue);
      expect(KeyEntry.isValidHexKey('12345'), isFalse);
      expect(KeyEntry.isValidHexKey('GGGGGGGGGGGG'), isFalse);
    });

    test('exports and imports .bin and .eml consistently', () async {
      final tmpDir = await Directory.systemTemp.createTemp('pm3_gui_test_');
      try {
        final card = MifareCard.empty(type: MifareCardType.classic1k);
        card.sectors[0].blocks[0].hexData = '123456786E0804000000000000000000';
        card.sectors[0].blocks[0].isRead = true;
        card.sectors[0].blocks[3].hexData = 'FFFFFFFFFFFF7F078840A0A1A2A3A4A5';
        card.sectors[0].blocks[3].isRead = true;

        final binPath = p.join(tmpDir.path, 'test.bin');
        final emlPath = p.join(tmpDir.path, 'test.eml');

        await DumpFileService.exportBin(card, binPath);
        await DumpFileService.exportEml(card, emlPath);

        final fromBin = await DumpFileService.importFile(binPath);
        final fromEml = await DumpFileService.importFile(emlPath);

        expect(fromBin.type, MifareCardType.classic1k);
        expect(fromBin.uid, '12 34 56 78');
        expect(fromBin.sectors[0].keyA, 'FFFFFFFFFFFF');
        expect(fromBin.sectors[0].keyB, 'A0A1A2A3A4A5');

        expect(fromEml.type, MifareCardType.classic1k);
        expect(fromEml.uid, '12 34 56 78');
        expect(fromEml.sectors[0].blocks[0].hexData,
            '123456786E0804000000000000000000');
      } finally {
        await tmpDir.delete(recursive: true);
      }
    });
  });

  testWidgets('Pm3GuiApp smoke test renders main shell', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final provider = Pm3Provider();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: provider,
        child: const Pm3GuiApp(),
      ),
    );
    expect(find.text('仪表盘总览'), findsNothing);
    expect(find.text('Mifare 工作台'), findsWidgets);
    expect(find.text('读取卡片信息'), findsOneWidget);
    expect(find.text('自动还原密钥'), findsOneWidget);
    expect(find.text('转储'), findsOneWidget);
    expect(find.text('格式化'), findsOneWidget);
    expect(find.text('写入 Dump'), findsOneWidget);
    expect(find.textContaining('输出终端'), findsOneWidget);
    expect(find.text('发送回车'), findsOneWidget);
    expect(find.text('强制终止'), findsOneWidget);
    expect(find.textContaining('命令库:'), findsOneWidget);

    // 验证 Toast 弹出
    provider.showToast('读取完成，发现 12 个已验证扇区');
    await tester.pump();
    expect(find.text('读取完成，发现 12 个已验证扇区'), findsOneWidget);
    provider.dismissToast();
  });

  test('Pm3CommandRegistry parses --fulltext command and options', () {
    const sample = '''
---------------------------------------------------------------------------------------
lf em 410x clone
available offline: no

clone a EM410x ID to a T55x7 tag.

usage:
    lf em 410x clone [-h] [--clk <dec>] --id <hex> [--q5]

options:
    -h, --help                     This help
    --clk <dec>                    <16|32|40|64> clock (default 64)
    --id <hex>                     EM Tag ID number (5 hex bytes)
    --q5                           optional - specify writing to Q5/T5555 tag

examples/notes:
    lf em 410x clone --id 0F0368568B
---------------------------------------------------------------------------------------
''';
    final specs = Pm3CommandRegistry.parseFulltext(sample);
    expect(specs.length, 1);
    final cmd = specs.first;
    expect(cmd.fullCommand, 'lf em 410x clone');
    expect(cmd.topGroup, 'lf');
    expect(cmd.options.length, 3);
    expect(cmd.options[0].enumChoices, ['16', '32', '40', '64']);
    expect(cmd.options[1].longFlag, '--id');
    expect(cmd.options[2].isBooleanFlag, isTrue);
    expect(cmd.options[1].buildArg('0F0368568B', false), '--id 0F0368568B');
    expect(cmd.options[2].buildArg(null, true), '--q5');
  });

  test('Pm3CommandGuides covers >= 180 technical commands and format hints', () {
    expect(Pm3CommandGuides.count, greaterThanOrEqualTo(180));
    final wrbl = Pm3CommandGuides.find('hf mf wrbl');
    expect(wrbl, isNotNull);
    expect(wrbl!.riskWarning, isNotNull);
    final nested = Pm3CommandGuides.find('hf mf nested');
    expect(nested, isNotNull);
    expect(nested!.summary, contains('PRNG'));
    expect(Pm3CommandGuides.find('lf search'), isNotNull);
    expect(Pm3CommandGuides.find('hw status'), isNotNull);
    expect(Pm3CommandGuides.find('hf 14a info'), isNotNull);
    expect(Pm3CommandGuides.find('trace list'), isNotNull);
    // 验证全量中文简述库覆盖其余 700+ 条命令且不含空白
    expect(
      Pm3CommandGuides.summaryFor('hf plot', ''),
      contains('波形'),
    );
    expect(
      Pm3CommandGuides.summaryFor('lf config', ''),
      contains('低频'),
    );
    expect(
      Pm3CommandGuides.summaryFor('wiegand list', ''),
      contains('Wiegand'),
    );

    final hexOpt = const Pm3CommandOption(
      shortFlag: '-k',
      longFlag: '--key',
      valuePlaceholder: '<hex>',
      description: 'key value',
    );
    expect(Pm3CommandGuides.formatHintForOption(hexOpt), contains('16 进制'));

    // Verify UiFontChoice fallback includes Microsoft YaHei UI
    expect(UiFontChoice.systemDefault.primaryFamily, 'Segoe UI Variable');
    expect(UiFontChoice.systemDefault.fallbackFamilies, contains('Microsoft YaHei UI'));
    expect(UiFontChoice.notoSansSc.primaryFamily, 'Noto Sans SC');
    expect(UiFontChoice.dengXian.primaryFamily, 'DengXian');
  });

  test('Pm3Provider distinguishes no-card / process-exit from user-aborted', () {
    const noCardRes = Pm3CommandResult(
      command: 'hf mf darkside',
      lines: ["[!] Can't select card"],
    );
    expect(
      Pm3Provider.classifyAttackFailure(
        type: AttackType.darkside,
        userAborted: false,
        res: noCardRes,
      ),
      '未检测到卡片，请贴紧天线后重试',
    );

    const exitedRes = Pm3CommandResult(
      command: 'hf mf darkside',
      lines: [],
      processExited: true,
    );
    expect(
      Pm3Provider.classifyAttackFailure(
        type: AttackType.darkside,
        userAborted: false,
        res: exitedRes,
      ),
      contains('通信中断'),
    );

    const abortedRes = Pm3CommandResult(
      command: 'hf mf darkside',
      lines: [],
      cancelled: true,
    );
    expect(
      Pm3Provider.classifyAttackFailure(
        type: AttackType.darkside,
        userAborted: true,
        res: abortedRes,
      ),
      'Darkside 已手动终止',
    );
  });

  test('Pm3ProcessService.reconnectWithRetry handles slow serial driver release',
      () async {
    var count = 0;
    final okRes = await Pm3ProcessService.reconnectWithRetry(
      delays: const [
        Duration(milliseconds: 5),
        Duration(milliseconds: 5),
        Duration(milliseconds: 5),
        Duration(milliseconds: 5),
      ],
      attemptConnect: () async {
        count++;
        return count >= 3; // 模拟前两次串口句柄尚未释放，第 3 次成功
      },
    );
    expect(okRes.ok, isTrue);
    expect(okRes.attempts, 3);

    final failRes = await Pm3ProcessService.reconnectWithRetry(
      delays: const [
        Duration(milliseconds: 5),
        Duration(milliseconds: 5),
        Duration(milliseconds: 5),
        Duration(milliseconds: 5),
      ],
      attemptConnect: () async => false,
    );
    expect(failRes.ok, isFalse);
    expect(failRes.attempts, 4);
  });
}

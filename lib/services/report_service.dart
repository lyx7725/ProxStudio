import 'dart:convert';
import 'dart:io';

import '../models/mifare_card.dart';

/// 整卡分析报告结构
class CardAnalysisReport {
  final DateTime generatedAt;
  final String uid;
  final String atqa;
  final String sak;
  final String cardTypeLabel;
  final String magicStatus;
  final int totalSectors;
  final int verifiedSectors;
  final int failedSectors;
  final int readBlocks;
  final int totalBlocks;
  final List<String> findings;
  final List<String> recommendations;

  const CardAnalysisReport({
    required this.generatedAt,
    required this.uid,
    required this.atqa,
    required this.sak,
    required this.cardTypeLabel,
    required this.magicStatus,
    required this.totalSectors,
    required this.verifiedSectors,
    required this.failedSectors,
    required this.readBlocks,
    required this.totalBlocks,
    required this.findings,
    required this.recommendations,
  });
}

/// 整卡分析与文本/HTML 报告导出服务
class ReportService {
  static const _defaultKeys = {
    'FFFFFFFFFFFF',
    'A0A1A2A3A4A5',
    'D3F7D3F7D3F7',
    '000000000000',
  };

  static CardAnalysisReport analyze(MifareCard card) {
    final findings = <String>[];
    final recs = <String>[];

    int defaultKeySectors = 0;
    int readBlocks = 0;
    int totalBlocks = 0;
    for (final s in card.sectors) {
      totalBlocks += s.blocks.length;
      readBlocks += s.readBlockCount;
      if ((s.keyA != null && _defaultKeys.contains(s.keyA)) ||
          (s.keyB != null && _defaultKeys.contains(s.keyB))) {
        defaultKeySectors++;
      }
    }

    if (card.magicType != null) {
      findings.add('检测到 Magic Card 可改写特征：${card.magicType}');
      recs.add('该卡片支持 UID/厂商块修改，可用于整卡克隆或门禁测试。');
    } else {
      findings.add('未检测到常见后门指令响应，卡片可能为普通原装芯片或非后门 CUID。');
    }

    if (card.prngWeak) {
      findings.add('弱随机数漏洞 (Weak PRNG)：易受 Nested 嵌套攻击快速恢复全部密钥。');
      recs.add('建议直接在工作台使用 Nested 攻击恢复剩余未知扇区密钥。');
    } else if (card.hasUid) {
      findings.add('PRNG 状态为 Hardened 或未检出弱随机数特性。');
    }

    if (defaultKeySectors > 0) {
      findings.add('发现 $defaultKeySectors 个扇区仍使用出厂默认/公开已知密钥（如 FFFFFFFFFFFF）。');
      if (card.verifiedSectorCount < card.sectors.length) {
        recs.add('可利用已解锁的默认扇区作为已知密钥，执行 Nested 或 Hardnested 攻击其余加密扇区。');
      }
    }

    if (card.verifiedSectorCount == 0 && card.hasUid) {
      findings.add('当前尚未验证出任何扇区密钥。');
      recs.add('建议先执行“批量验证密钥”，若仍无命中再尝试 Darkside 攻击或导入自定义字典。');
    } else if (card.verifiedSectorCount == card.sectors.length &&
        readBlocks < totalBlocks) {
      recs.add('全部扇区密钥已解锁，建议点击“读取全卡数据”并导出 .bin/.eml 备份。');
    } else if (readBlocks == totalBlocks && totalBlocks > 0) {
      findings.add('全卡 $totalBlocks 个块数据已完整读取。');
      recs.add('建议导出 .bin/.eml 归档，并可在“历史对比”中保存当前快照。');
    }

    return CardAnalysisReport(
      generatedAt: DateTime.now(),
      uid: card.hasUid ? card.uid : '未知',
      atqa: card.atqa.isNotEmpty ? card.atqa : '-- --',
      sak: card.sak.isNotEmpty ? card.sak : '--',
      cardTypeLabel: card.type.label,
      magicStatus: card.magicType ?? '普通卡 / 未检出后门',
      totalSectors: card.sectors.length,
      verifiedSectors: card.verifiedSectorCount,
      failedSectors: card.failedSectorCount,
      readBlocks: readBlocks,
      totalBlocks: totalBlocks,
      findings: findings,
      recommendations: recs,
    );
  }

  static String renderText(CardAnalysisReport r) {
    final buf = StringBuffer()
      ..writeln('==================================================')
      ..writeln('         Proxmark3 GUI 整卡安全分析报告')
      ..writeln('==================================================')
      ..writeln('生成时间: ${r.generatedAt.toIso8601String()}')
      ..writeln('卡片类型: ${r.cardTypeLabel}')
      ..writeln('UID     : ${r.uid}')
      ..writeln('ATQA/SAK: ${r.atqa} / ${r.sak}')
      ..writeln('Magic   : ${r.magicStatus}')
      ..writeln('已解锁扇区: ${r.verifiedSectors} / ${r.totalSectors} (失败: ${r.failedSectors})')
      ..writeln('已读取块数: ${r.readBlocks} / ${r.totalBlocks}')
      ..writeln('\n[安全分析与弱点发现]');
    for (final f in r.findings) {
      buf.writeln(' - $f');
    }
    buf.writeln('\n[下一步操作建议]');
    for (final rec in r.recommendations) {
      buf.writeln(' -> $rec');
    }
    return buf.toString();
  }

  static String renderHtml(CardAnalysisReport r, MifareCard card) {
    final esc = const HtmlEscape().convert;
    final rows = StringBuffer();
    for (final s in card.sectors) {
      rows.writeln(
        '<tr><td>S${s.index.toString().padLeft(2, '0')}</td>'
        '<td>${esc(s.status.name)}</td>'
        '<td><code>${esc(s.keyA ?? '--')}</code></td>'
        '<td><code>${esc(s.keyB ?? '--')}</code></td>'
        '<td>${s.readBlockCount}/${s.blocks.length}</td></tr>',
      );
    }

    return '''
<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<title>PM3 整卡分析报告 - ${esc(r.uid)}</title>
<style>
  body { font-family: "Segoe UI", sans-serif; background: #0A0C0E; color: #ECE9E2; padding: 28px; max-width: 920px; margin: auto; }
  .card { background: #12151A; border: 1px solid rgba(255,255,255,0.1); padding: 18px; margin-bottom: 16px; border-radius: 2px; }
  h1 { color: #F2A93B; font-size: 20px; margin-top: 0; }
  h2 { font-size: 14px; color: #7C828C; text-transform: uppercase; letter-spacing: 0.5px; }
  code { font-family: Consolas, monospace; color: #6FCF97; }
  table { width: 100%; border-collapse: collapse; font-size: 13px; }
  th, td { border-bottom: 1px solid rgba(255,255,255,0.08); padding: 8px; text-align: left; }
  th { color: #7C828C; }
</style>
</head>
<body>
  <div class="card">
    <h1>Proxmark3 整卡安全分析报告</h1>
    <p>生成时间：${esc(r.generatedAt.toIso8601String())}</p>
    <p><strong>UID:</strong> <code>${esc(r.uid)}</code> &nbsp;|&nbsp; <strong>类型:</strong> ${esc(r.cardTypeLabel)} &nbsp;|&nbsp; <strong>Magic:</strong> ${esc(r.magicStatus)}</p>
    <p><strong>扇区进度:</strong> ${r.verifiedSectors} / ${r.totalSectors} &nbsp;|&nbsp; <strong>块进度:</strong> ${r.readBlocks} / ${r.totalBlocks}</p>
  </div>
  <div class="card">
    <h2>安全分析与弱点发现</h2>
    <ul>${r.findings.map((e) => '<li>${esc(e)}</li>').join()}</ul>
    <h2>下一步操作建议</h2>
    <ul>${r.recommendations.map((e) => '<li>${esc(e)}</li>').join()}</ul>
  </div>
  <div class="card">
    <h2>扇区密钥明细</h2>
    <table>
      <thead><tr><th>扇区</th><th>状态</th><th>Key A</th><th>Key B</th><th>已读块</th></tr></thead>
      <tbody>$rows</tbody>
    </table>
  </div>
</body>
</html>
''';
  }

  static Future<void> exportFile(String path, String content) async {
    await File(path).writeAsString(content, flush: true);
  }
}

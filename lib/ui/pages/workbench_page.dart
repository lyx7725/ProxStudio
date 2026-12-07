import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../models/key_entry.dart';
import '../../providers/pm3_provider.dart';
import '../../services/report_service.dart';
import '../../theme/app_theme.dart';
import '../widgets/attack_panel.dart';
import '../widgets/magic_card_panel.dart';
import '../widgets/panel_card.dart';
import '../widgets/sector_grid_widget.dart';

/// Mifare 工作台：高密度紧凑双栏工具条 + 默认连续 MCT 转储视图
class WorkbenchPage extends StatefulWidget {
  const WorkbenchPage({super.key});

  @override
  State<WorkbenchPage> createState() => _WorkbenchPageState();
}

class _WorkbenchPageState extends State<WorkbenchPage> {
  final _customKeyCtrl = TextEditingController();
  bool _advancedOpen = false;
  int _advancedTab = 0; // 0 = 手动密钥还原, 1 = Magic Card

  @override
  void dispose() {
    _customKeyCtrl.dispose();
    super.dispose();
  }

  ButtonStyle _toolBtnStyle(
    AppPalette p, {
    Color? borderColor,
    Color? fgColor,
  }) {
    return OutlinedButton.styleFrom(
      minimumSize: const Size(0, 30),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: VisualDensity.compact,
      foregroundColor: fgColor ?? p.textPrimary,
      side: BorderSide(color: borderColor ?? p.borderStrong, width: 1),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      textStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final pm3 = context.watch<Pm3Provider>();
    final card = pm3.card;
    final showAdv = _advancedOpen || pm3.attackProgress.running;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. 顶部单行卡片状态与实时反馈条（去掉与左侧边栏重复的大号设备连接卡片）
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: p.panel,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: p.border),
            ),
            child: Wrap(
              spacing: 14,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (!pm3.sidePanelOpen) ...[
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      StatusDot(
                        color: pm3.isConnected ? p.success : p.unread,
                        size: 7,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        pm3.isConnected
                            ? (pm3.connectedPort ?? '已连接')
                            : (pm3.selectedPort ?? '未连接'),
                        style: TextStyle(
                          fontFamily: kMonoFont,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: pm3.isConnected ? p.success : p.textMuted,
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        style: _toolBtnStyle(p),
                        onPressed: pm3.isConnecting
                            ? null
                            : () => pm3.isConnected
                                ? pm3.disconnect()
                                : pm3.connect(),
                        child: Text(pm3.isConnected ? '断开' : '连接'),
                      ),
                    ],
                  ),
                  _VDivider(color: p.border),
                ],
                _TelemetryItem(
                  label: 'UID',
                  value: card.hasUid ? card.uid : '—',
                  highlight: card.hasUid,
                  trailing: card.hasUid
                      ? InkWell(
                          onTap: () {
                            Clipboard.setData(ClipboardData(text: card.uid));
                            pm3.showToast('已复制 UID: ${card.uid}');
                          },
                          child: Padding(
                            padding: const EdgeInsets.only(left: 4),
                            child: Icon(
                              LucideIcons.copy,
                              size: 12,
                              color: p.textMuted,
                            ),
                          ),
                        )
                      : null,
                ),
                _TelemetryItem(
                  label: '类型',
                  value: card.hasUid ? card.type.label : '未读卡',
                ),
                _TelemetryItem(
                  label: 'ATQA',
                  value: card.atqa.isNotEmpty ? card.atqa : '—',
                ),
                _TelemetryItem(
                  label: 'SAK',
                  value: card.sak.isNotEmpty ? card.sak : '—',
                ),
                if (card.hasUid)
                  _TelemetryItem(
                    label: 'PRNG',
                    value: card.prngWeak ? 'Weak' : 'Hardened',
                    valueColor: card.prngWeak ? p.hintYellow : p.textMuted,
                  ),
                _TelemetryItem(
                  label: '已解锁',
                  value: '${card.verifiedSectorCount}/${card.sectors.length}',
                  valueColor: card.verifiedSectorCount == card.sectors.length &&
                          card.hasUid
                      ? p.success
                      : p.textPrimary,
                ),
                if (pm3.isBusy)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: 11,
                        height: 11,
                        child: CircularProgressIndicator(
                          strokeWidth: 1.8,
                          value: pm3.busyProgress,
                          color: p.amber,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        pm3.busyMessage,
                        style: TextStyle(fontSize: 12, color: p.amber),
                      ),
                    ],
                  )
                else if (pm3.lastError != null || pm3.lastSuccess != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: p.panelRaised,
                      borderRadius: BorderRadius.circular(4),
                      border: Border(
                        left: BorderSide(
                          color: pm3.lastError != null ? p.error : p.success,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 360),
                          child: Text(
                            pm3.lastError ?? pm3.lastSuccess!,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: pm3.clearBannerMessages,
                          child: Icon(
                            LucideIcons.x,
                            size: 13,
                            color: p.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // 2. 紧凑核心操作单行工具栏
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: p.panel,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Tooltip(
                      message: '识别卡片 UID、ATQA/SAK、类型与 PRNG 随机数特征',
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 30),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 0,
                          ),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                          ),
                          textStyle: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        onPressed: pm3.isConnected && !pm3.isBusy
                            ? () => pm3.readCardInfo()
                            : null,
                        icon: const Icon(LucideIcons.nfc, size: 14),
                        label: const Text('读取卡片信息'),
                      ),
                    ),
                    Tooltip(
                      message:
                          '自动串联密钥库验密 + Weak PRNG (Nested) / NACK (Darkside) / 加固扇区 (Hardnested) 还原并读取全卡（同时展开终端显示过程）',
                      child: OutlinedButton.icon(
                        style: _toolBtnStyle(
                          p,
                          borderColor: pm3.isConnected && !pm3.isBusy
                              ? p.amber
                              : p.borderStrong,
                        ),
                        onPressed: pm3.isConnected && !pm3.isBusy
                            ? () => pm3.autoCrackAndRead(
                                  singleCustomKey: _customKeyCtrl.text,
                                )
                            : null,
                        icon: Icon(
                          LucideIcons.keyRound,
                          size: 14,
                          color: pm3.isConnected && !pm3.isBusy
                              ? p.amber
                              : p.textMuted,
                        ),
                        label: const Text('自动还原密钥'),
                      ),
                    ),
                    Tooltip(
                      message: '使用内置与自定义密钥库批量校验所有扇区 Key A / Key B',
                      child: OutlinedButton.icon(
                        style: _toolBtnStyle(p),
                        onPressed: pm3.isConnected && !pm3.isBusy
                            ? () => pm3.verifyKeys(
                                  singleCustomKey: _customKeyCtrl.text,
                                )
                            : null,
                        icon: const Icon(LucideIcons.key, size: 14),
                        label: Text(
                          _customKeyCtrl.text.trim().isEmpty
                              ? '密钥库验密 (${pm3.keys.length})'
                              : '验证指定密钥',
                        ),
                      ),
                    ),
                    Tooltip(
                      message: '读取所有已解锁扇区的块数据',
                      child: OutlinedButton.icon(
                        style: _toolBtnStyle(p),
                        onPressed: pm3.isConnected && !pm3.isBusy
                            ? () => pm3.readAllVerifiedSectors()
                            : null,
                        icon: const Icon(LucideIcons.download, size: 14),
                        label: const Text('读取全卡数据'),
                      ),
                    ),
                    _VDivider(color: p.border),
                    Tooltip(
                      message: '将当前整卡数据保存为 .bin 或 .eml 转储文件 (Dump)',
                      child: OutlinedButton.icon(
                        style: _toolBtnStyle(p),
                        onPressed: !pm3.isBusy
                            ? () => _showDumpExportDialog(context, pm3)
                            : null,
                        icon: const Icon(LucideIcons.save, size: 14),
                        label: const Text('转储'),
                      ),
                    ),
                    Tooltip(
                      message: '加载 .bin / .eml 转储文件并写回实体卡或 Magic 卡',
                      child: OutlinedButton.icon(
                        style: _toolBtnStyle(p),
                        onPressed: !pm3.isBusy
                            ? () => _showWriteDumpDialog(context, pm3)
                            : null,
                        icon: const Icon(LucideIcons.upload, size: 14),
                        label: const Text('写入 Dump'),
                      ),
                    ),
                    Tooltip(
                      message: '清空已解锁扇区数据块为 00，或对 Gen1a 卡执行出厂重置',
                      child: OutlinedButton.icon(
                        style: _toolBtnStyle(
                          p,
                          borderColor: pm3.isConnected && !pm3.isBusy
                              ? p.error.withValues(alpha: 0.55)
                              : p.borderStrong,
                          fgColor: pm3.isConnected && !pm3.isBusy
                              ? p.error
                              : p.textMuted,
                        ),
                        onPressed: pm3.isConnected && !pm3.isBusy
                            ? () => _showFormatDialog(context, pm3)
                            : null,
                        icon: Icon(
                          LucideIcons.eraser,
                          size: 14,
                          color: pm3.isConnected && !pm3.isBusy
                              ? p.error
                              : p.textMuted,
                        ),
                        label: const Text('格式化'),
                      ),
                    ),
                    _VDivider(color: p.border),
                    OutlinedButton.icon(
                      style: _toolBtnStyle(p),
                      onPressed: card.hasUid
                          ? () => pm3.saveCurrentCardSnapshot(note: '工作台快照')
                          : null,
                      icon: const Icon(LucideIcons.bookmark, size: 13),
                      label: const Text('保存快照'),
                    ),
                    OutlinedButton.icon(
                      style: _toolBtnStyle(p),
                      onPressed: card.hasUid
                          ? () => _showAnalysisReportDialog(context, pm3)
                          : null,
                      icon: const Icon(LucideIcons.chartLine, size: 13),
                      label: const Text('整卡分析报告'),
                    ),
                    OutlinedButton.icon(
                      style: _toolBtnStyle(
                        p,
                        borderColor: showAdv ? p.amber : p.border,
                        fgColor: showAdv ? p.amber : p.textMuted,
                      ),
                      onPressed: () =>
                          setState(() => _advancedOpen = !_advancedOpen),
                      icon: Icon(
                        showAdv
                            ? LucideIcons.chevronUp
                            : LucideIcons.slidersHorizontal,
                        size: 13,
                      ),
                      label: const Text('手动还原 / Magic 卡'),
                    ),
                  ],
                ),

                // 可折叠高级抽屉（默认 0px 不占空间，带 200ms 平滑展开动画）
                AnimatedSize(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: showAdv
                      ? Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: p.bg,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(color: p.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    _SubTabChip(
                                      label:
                                          '手动算法 (Nested / Hardnested / Darkside)',
                                      active: _advancedTab == 0,
                                      onTap: () =>
                                          setState(() => _advancedTab = 0),
                                    ),
                                    _SubTabChip(
                                      label: 'Magic Card (Gen1a / Gen2)',
                                      active: _advancedTab == 1,
                                      onTap: () =>
                                          setState(() => _advancedTab = 1),
                                    ),
                                    const SizedBox(width: 8),
                                    SizedBox(
                                      width: 210,
                                      height: 30,
                                      child: TextField(
                                        controller: _customKeyCtrl,
                                        style: const TextStyle(
                                          fontFamily: kMonoFont,
                                          fontSize: 12,
                                        ),
                                        onChanged: (_) => setState(() {}),
                                        decoration: InputDecoration(
                                          isDense: true,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 6,
                                          ),
                                          hintText: '指定单密钥 (12位 Hex，可选)',
                                          suffixIcon: _customKeyCtrl
                                                  .text.isNotEmpty
                                              ? InkWell(
                                                  onTap: () {
                                                    _customKeyCtrl.clear();
                                                    setState(() {});
                                                  },
                                                  child: const Icon(
                                                    LucideIcons.x,
                                                    size: 13,
                                                  ),
                                                )
                                              : null,
                                        ),
                                      ),
                                    ),
                                    if (_customKeyCtrl.text.trim().isNotEmpty &&
                                        !KeyEntry.isValidHexKey(
                                            _customKeyCtrl.text))
                                      Text(
                                        '需 12 位 Hex',
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: p.error,
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                AnimatedSwitcher(
                                  duration: const Duration(milliseconds: 160),
                                  child: _advancedTab == 0
                                      ? const AttackPanel(
                                          key: ValueKey('adv_atk'),
                                        )
                                      : const MagicCardPanel(
                                          key: ValueKey('adv_magic'),
                                        ),
                                ),
                              ],
                            ),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // 3. 主转储与扇区数据视图（占据绝大部分工作区高度）
          const SectorGridWidget(),
        ],
      ),
    );
  }

  Future<void> _showAnalysisReportDialog(
    BuildContext context,
    Pm3Provider pm3,
  ) async {
    final report = ReportService.analyze(pm3.card);
    final textReport = ReportService.renderText(report);
    final p = AppPalette.of(context);

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('整卡安全分析报告'),
        content: SizedBox(
          width: 620,
          height: 420,
          child: SingleChildScrollView(
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: p.bg,
                border: Border.all(color: p.border),
                borderRadius: BorderRadius.circular(6),
              ),
              child: SelectableText(
                textReport,
                style: TextStyle(
                  fontFamily: kMonoFont,
                  fontFamilyFallback: kMonoFontFallback,
                  fontSize: 12.5,
                  height: 1.45,
                  color: p.textPrimary,
                ),
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('关闭'),
          ),
          OutlinedButton.icon(
            onPressed: () async {
              final uri = await FilePicker.saveFile(
                dialogTitle: '导出文本报告',
                fileName:
                    'pm3_report_${report.uid.replaceAll(" ", "")}.txt',
                bytes: Uint8List(0),
              );
              if (uri != null) {
                await ReportService.exportFile(uri.toFilePath(), textReport);
                pm3.showToast('已导出文本分析报告');
              }
            },
            icon: const Icon(LucideIcons.fileText, size: 15),
            label: const Text('导出 .txt'),
          ),
          FilledButton.icon(
            onPressed: () async {
              final html = ReportService.renderHtml(report, pm3.card);
              final uri = await FilePicker.saveFile(
                dialogTitle: '导出 HTML 分析报告',
                fileName:
                    'pm3_report_${report.uid.replaceAll(" ", "")}.html',
                bytes: Uint8List(0),
              );
              if (uri != null) {
                await ReportService.exportFile(uri.toFilePath(), html);
                pm3.showToast('已导出 HTML 分析报告');
              }
            },
            icon: const Icon(LucideIcons.fileCode, size: 15),
            label: const Text('导出 .html 报告'),
          ),
        ],
      ),
    );
  }

  Future<void> _showDumpExportDialog(
    BuildContext context,
    Pm3Provider pm3,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('转储 (Dump)'),
        content: const Text('选择转储文件格式，将当前工作台卡片数据保存到本地文件：'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          OutlinedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final uidClean = pm3.card.uid.replaceAll(' ', '').isNotEmpty
                  ? pm3.card.uid.replaceAll(' ', '')
                  : 'dump';
              final saveUri = await FilePicker.saveFile(
                dialogTitle: '保存为 .eml 文本转储',
                fileName: 'mf_$uidClean.eml',
                bytes: Uint8List(0),
              );
              if (saveUri != null) {
                await pm3.exportDump(saveUri.toFilePath(), isEml: true);
              }
            },
            child: const Text('保存为 .eml'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final uidClean = pm3.card.uid.replaceAll(' ', '').isNotEmpty
                  ? pm3.card.uid.replaceAll(' ', '')
                  : 'dump';
              final saveUri = await FilePicker.saveFile(
                dialogTitle: '保存为 .bin 二进制转储',
                fileName: 'mf_$uidClean.bin',
                bytes: Uint8List(0),
              );
              if (saveUri != null) {
                await pm3.exportDump(saveUri.toFilePath(), isEml: false);
              }
            },
            child: const Text('保存为 .bin'),
          ),
        ],
      ),
    );
  }

  Future<void> _showFormatDialog(
    BuildContext context,
    Pm3Provider pm3,
  ) async {
    final p = AppPalette.of(context);
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('格式化卡片'),
        content: const Text(
          '请选择格式化方式：\n'
          '• 标准格式化：将所有已解锁扇区的数据块清空为 00（保留块 0 与控制位）。\n'
          '• Gen1a 出厂格式化：执行 hf mf cwipe 擦除整个 Magic 卡并恢复默认密钥。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          OutlinedButton(
            onPressed: () {
              Navigator.pop(ctx);
              pm3.formatStandardDataBlocks();
            },
            child: const Text('标准格式化 (清空数据块)'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: p.error),
            onPressed: () {
              Navigator.pop(ctx);
              pm3.magicWipeCard();
            },
            child: const Text('Gen1a 出厂格式化'),
          ),
        ],
      ),
    );
  }

  Future<void> _showWriteDumpDialog(
    BuildContext context,
    Pm3Provider pm3,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('写入 Dump'),
        content: const Text(
          '请先选择 .bin / .eml 转储文件加载到工作台，或直接将当前已加载的 Dump 写回实体卡：',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          OutlinedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              final res = await FilePicker.pickFiles(
                dialogTitle: '选择 Dump 文件 (.bin / .eml)',
                type: FileType.custom,
                allowedExtensions: ['bin', 'eml'],
              );
              if (res.isNotEmpty && res.single.path != null) {
                await pm3.importDump(res.single.path!);
              }
            },
            child: const Text('从文件加载 Dump'),
          ),
          if (pm3.isConnected)
            OutlinedButton(
              onPressed: () {
                Navigator.pop(ctx);
                pm3.restoreDumpToCard(includeBlock0: false);
              },
              child: const Text('写回实体卡 (跳过块 0)'),
            ),
          if (pm3.isConnected)
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                pm3.restoreDumpToCard(includeBlock0: true);
              },
              child: const Text('克隆写回 Magic 卡 (含块 0)'),
            ),
        ],
      ),
    );
  }
}

class _VDivider extends StatelessWidget {
  final Color color;
  const _VDivider({required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(width: 1, height: 16, color: color);
  }
}

class _TelemetryItem extends StatelessWidget {
  final String label;
  final String value;
  final bool highlight;
  final Color? valueColor;
  final Widget? trailing;

  const _TelemetryItem({
    required this.label,
    required this.value,
    this.highlight = false,
    this.valueColor,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$label:',
          style: TextStyle(fontSize: 11.5, color: p.textMuted),
        ),
        const SizedBox(width: 5),
        Text(
          value,
          style: TextStyle(
            fontFamily: kMonoFont,
            fontFamilyFallback: kMonoFontFallback,
            fontSize: 12,
            fontWeight: highlight ? FontWeight.w700 : FontWeight.w600,
            color: valueColor ?? (highlight ? p.amber : p.textPrimary),
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _SubTabChip extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _SubTabChip({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: active ? p.panelRaised : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: active ? p.amber.withValues(alpha: 0.7) : p.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? p.textPrimary : p.textMuted,
          ),
        ),
      ),
    );
  }
}

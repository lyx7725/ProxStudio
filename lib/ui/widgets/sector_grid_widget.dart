import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../models/mifare_card.dart';
import '../../providers/pm3_provider.dart';
import '../../theme/app_theme.dart';
import 'panel_card.dart';

/// 扇区矩阵与块数据读数面板：
/// - 支持「扇区矩阵」与 MCT 风格连续「完整转储」双视图切换
/// - 克制的专业暗调状态标记（左侧 3px 窄色条 + 1px 细边框）
class SectorGridWidget extends StatefulWidget {
  const SectorGridWidget({super.key});

  @override
  State<SectorGridWidget> createState() => _SectorGridWidgetState();
}

class _SectorGridWidgetState extends State<SectorGridWidget> {
  bool _showFullDump = true;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final keyAColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final accessColor =
        isDark ? const Color(0xFFE0B050) : const Color(0xFFB45309);
    final keyBColor = isDark ? const Color(0xFFC084FC) : const Color(0xFF9333EA);
    final pm3 = context.watch<Pm3Provider>();
    final card = pm3.card;
    final selectedIdx =
        pm3.selectedSectorIndex.clamp(0, card.sectors.length - 1);
    final selectedSector = card.sectors[selectedIdx];

    return PanelCard(
      title: '扇区与转储数据',
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      showGrid: false,
      trailing: Wrap(
        spacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (_showFullDump) ...[
            _MctColorTag(color: keyAColor, label: 'Key A'),
            _MctColorTag(color: accessColor, label: '访问位'),
            _MctColorTag(color: keyBColor, label: 'Key B'),
            Container(width: 1, height: 12, color: p.border),
          ],
          Container(
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              color: p.bg,
              borderRadius: BorderRadius.circular(5),
              border: Border.all(color: p.border),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _ViewTabPill(
                  label: '完整转储',
                  active: _showFullDump,
                  onTap: () => setState(() => _showFullDump = true),
                ),
                _ViewTabPill(
                  label: '扇区矩阵',
                  active: !_showFullDump,
                  onTap: () => setState(() => _showFullDump = false),
                ),
              ],
            ),
          ),
          Text(
            '已解锁 ${card.verifiedSectorCount}/${card.sectors.length}',
            style: TextStyle(
              fontFamily: kMonoFont,
              fontSize: 11.5,
              color: p.textMuted,
            ),
          ),
        ],
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 170),
        child: Column(
          key: ValueKey(_showFullDump ? 'full_dump' : 'matrix'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
          if (!_showFullDump) ...[
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: card.sectors.map((sec) {
                final isSelected = sec.index == selectedIdx;
                final Color ledColor = switch (sec.status) {
                  SectorStatus.unread => p.unread,
                  SectorStatus.verified => p.success,
                  SectorStatus.failed => p.error,
                };
                final bg = isSelected ? p.panelRaised : p.bg;
                final edge = isSelected ? p.amber : p.border;

                final tile = GestureDetector(
                  onTap: () => pm3.selectSector(sec.index),
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    decoration: BoxDecoration(
                      color: bg,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: edge, width: 1),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Container(
                      width: 108,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        border: Border(
                          left: BorderSide(color: ledColor, width: 3),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              LedSquare(color: ledColor, size: 6),
                              const SizedBox(width: 6),
                              Text(
                                'S${sec.index.toString().padLeft(2, '0')}',
                                style: TextStyle(
                                  fontFamily: kMonoFont,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12.5,
                                  color: isSelected ? p.amber : p.textPrimary,
                                ),
                              ),
                              const Spacer(),
                              Text(
                                '${sec.readBlockCount}/${sec.blocks.length}',
                                style: TextStyle(
                                  fontFamily: kMonoFont,
                                  fontSize: 10.5,
                                  color: sec.status == SectorStatus.unread
                                      ? p.textMuted
                                      : ledColor,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              _KeyFlag(
                                label: 'A',
                                active: sec.keyAValid,
                                color: ledColor,
                              ),
                              const SizedBox(width: 4),
                              _KeyFlag(
                                label: 'B',
                                active: sec.keyBValid,
                                color: ledColor,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
                return sec.errorMessage != null
                    ? Tooltip(message: sec.errorMessage!, child: tile)
                    : tile;
              }).toList(),
            ),
            const SizedBox(height: 8),
            const Divider(),
            const SizedBox(height: 8),

            // 选中扇区信息条
            Wrap(
              spacing: 10,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  '扇区 ${selectedSector.index.toString().padLeft(2, '0')} 块数据读数',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
                if (selectedSector.keyA != null)
                  _KeyReadout(label: 'Key A', value: selectedSector.keyA!),
                if (selectedSector.keyB != null)
                  _KeyReadout(label: 'Key B', value: selectedSector.keyB!),
                if (selectedSector.status == SectorStatus.failed &&
                    selectedSector.errorMessage != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: p.panelRaised,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: p.border),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 3,
                          height: 12,
                          color: p.error,
                          margin: const EdgeInsets.only(right: 6),
                        ),
                        Text(
                          selectedSector.errorMessage!,
                          style: TextStyle(fontSize: 12, color: p.error),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _buildTableHeader(p),
            ...selectedSector.blocks.map((blk) => _BlockRow(block: blk)),
          ] else ...[
            _buildTableHeader(p),
            for (final sec in card.sectors) ...[
              Container(
                margin: const EdgeInsets.only(top: 7, bottom: 1),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: p.panelRaised,
                  border: Border(
                    left: BorderSide(
                      color: switch (sec.status) {
                        SectorStatus.verified => p.success,
                        SectorStatus.failed => p.error,
                        SectorStatus.unread => p.unread,
                      },
                      width: 3,
                    ),
                    top: BorderSide(color: p.border),
                    bottom: BorderSide(color: p.border),
                  ),
                ),
                child: Row(
                  children: [
                    Text(
                      'Sector ${sec.index.toString().padLeft(2, '0')}',
                      style: TextStyle(
                        fontFamily: kMonoFont,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      '${sec.readBlockCount}/${sec.blocks.length} 块',
                      style: TextStyle(
                        fontFamily: kMonoFont,
                        fontSize: 11.5,
                        color: p.textMuted,
                      ),
                    ),
                    const Spacer(),
                    if (sec.keyA != null)
                      Text(
                        'A:${sec.keyA}',
                        style: TextStyle(
                          fontFamily: kMonoFont,
                          fontSize: 11,
                          color: keyAColor,
                        ),
                      ),
                    if (sec.keyB != null) ...[
                      const SizedBox(width: 10),
                      Text(
                        'B:${sec.keyB}',
                        style: TextStyle(
                          fontFamily: kMonoFont,
                          fontSize: 11,
                          color: keyBColor,
                        ),
                      ),
                    ],
                    if (sec.status == SectorStatus.failed &&
                        sec.errorMessage != null) ...[
                      const SizedBox(width: 10),
                      Text(
                        sec.errorMessage!,
                        style: TextStyle(fontSize: 11.5, color: p.error),
                      ),
                    ],
                  ],
                ),
              ),
              ...sec.blocks.map((blk) => _BlockRow(block: blk, mctStyle: true)),
            ],
          ],
        ],
      ),
      ),
    );
  }

  Widget _buildTableHeader(AppPalette p) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: p.bg,
        border: Border(
          top: BorderSide(color: p.border),
          bottom: BorderSide(color: p.border),
        ),
      ),
      child: Row(
        children: [
          SizedBox(
            width: 82,
            child: Text(
              '块号',
              style: TextStyle(fontSize: 13, color: p.textMuted),
            ),
          ),
          Expanded(
            flex: 4,
            child: Text(
              '十六进制数据 (16 Bytes)',
              style: TextStyle(fontSize: 13, color: p.textMuted),
            ),
          ),
          SizedBox(
            width: 140,
            child: Text(
              'ASCII',
              style: TextStyle(fontSize: 13, color: p.textMuted),
            ),
          ),
          const SizedBox(width: 84),
        ],
      ),
    );
  }
}

class _ViewTabPill extends StatelessWidget {
  final String label;
  final bool active;
  final VoidCallback onTap;
  const _ViewTabPill({
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: active ? p.panelRaised : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: active ? Border.all(color: p.amber.withValues(alpha: 0.6)) : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: active ? FontWeight.w600 : FontWeight.w400,
            color: active ? p.amber : p.textMuted,
          ),
        ),
      ),
    );
  }
}

class _MctColorTag extends StatelessWidget {
  final Color color;
  final String label;
  const _MctColorTag({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: TextStyle(fontSize: 11.5, color: p.textMuted),
        ),
      ],
    );
  }
}

class _KeyReadout extends StatelessWidget {
  final String label;
  final String value;
  const _KeyReadout({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: p.bg,
        border: Border.all(color: p.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        '$label: $value',
        style: TextStyle(
          fontFamily: kMonoFont,
          fontSize: 13,
          color: p.textPrimary,
        ),
      ),
    );
  }
}

class _LegendSquare extends StatelessWidget {
  final Color color;
  final String label;
  const _LegendSquare({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LedSquare(color: color, size: 7),
        SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: p.textMuted,
          ),
        ),
      ],
    );
  }
}

class _KeyFlag extends StatelessWidget {
  final String label;
  final bool active;
  final Color color;
  const _KeyFlag({
    required this.label,
    required this.active,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Expanded(
      child: Container(
        alignment: Alignment.center,
        padding: EdgeInsets.symmetric(vertical: 2),
        decoration: BoxDecoration(
          color: active ? color.withValues(alpha: 0.14) : Colors.transparent,
          borderRadius: BorderRadius.circular(1),
          border: Border.all(
            color: active
                ? color.withValues(alpha: 0.5)
                : p.border,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: kMonoFont,
            fontSize: 10,
            fontWeight: FontWeight.w600,
            color: active ? color : p.textMuted,
          ),
        ),
      ),
    );
  }
}

class _BlockRow extends StatelessWidget {
  final MifareBlock block;
  final bool mctStyle;
  const _BlockRow({required this.block, this.mctStyle = false});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final pm3 = context.read<Pm3Provider>();

    return Container(
      decoration: BoxDecoration(
        color: block.isTrailer ? p.panelRaised : Colors.transparent,
        border: Border(
          left: BorderSide(
            color: block.isTrailer ? p.amber : Colors.transparent,
            width: 3,
          ),
          bottom: BorderSide(color: p.border),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Row(
        children: [
          SizedBox(
            width: 82,
            child: Row(
              children: [
                Text(
                  '#${block.globalBlockIndex.toString().padLeft(3, '0')}',
                  style: TextStyle(
                    fontFamily: kMonoFont,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: block.isTrailer ? p.amber : p.textPrimary,
                  ),
                ),
                if (block.isTrailer) ...[
                  const SizedBox(width: 4),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: p.amberBg,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    child: Text(
                      '尾',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: p.amber,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Expanded(
            flex: 4,
            child: _buildHexWidget(p),
          ),
          SizedBox(width: 8),
          SizedBox(
            width: 140,
            child: Text(
              block.asciiPreview,
              style: TextStyle(
                fontFamily: kMonoFont,
                fontSize: 13.5,
                color: p.textMuted,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
          SizedBox(
            width: 84,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: '读取此块',
                  icon: Icon(
                    LucideIcons.download,
                    size: 16,
                    color: p.textMuted,
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: pm3.isConnected && !pm3.isBusy
                      ? () => pm3.readSingleBlock(block.globalBlockIndex)
                      : null,
                ),
                IconButton(
                  tooltip: '编辑写入',
                  icon: Icon(
                    LucideIcons.pencil,
                    size: 16,
                    color: p.textMuted,
                  ),
                  visualDensity: VisualDensity.compact,
                  onPressed: pm3.isConnected && !pm3.isBusy
                      ? () => _showEditDialog(context, pm3, block)
                      : null,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHexWidget(AppPalette p) {
    final formatted = block.formattedHex;
    if (!block.isTrailer || !block.isRead) {
      return SelectableText(
        formatted,
        style: TextStyle(
          fontFamily: kMonoFont,
          fontSize: 13.5,
          letterSpacing: 0.3,
          color: block.isRead ? p.textPrimary : p.textMuted,
        ),
      );
    }

    // MCT 风格尾块（Trailer）功能性三段分色：Key A (青) | 访问控制位 (琥珀金) | Key B (紫罗兰)
    final isDark = p.bg.computeLuminance() < 0.2;
    final keyAColor = isDark ? const Color(0xFF38BDF8) : const Color(0xFF0284C7);
    final accessColor =
        isDark ? const Color(0xFFE0B050) : const Color(0xFFB45309);
    final keyBColor = isDark ? const Color(0xFFC084FC) : const Color(0xFF9333EA);
    final parts = formatted.split(' ');
    if (parts.length == 16) {
      final keyA = parts.sublist(0, 6).join(' ');
      final access = parts.sublist(6, 10).join(' ');
      final keyB = parts.sublist(10, 16).join(' ');
      return SelectableText.rich(
        TextSpan(
          style: const TextStyle(
            fontFamily: kMonoFont,
            fontSize: 13.5,
            letterSpacing: 0.3,
          ),
          children: [
            TextSpan(text: '$keyA ', style: TextStyle(color: keyAColor)),
            TextSpan(text: '$access ', style: TextStyle(color: accessColor)),
            TextSpan(text: keyB, style: TextStyle(color: keyBColor)),
          ],
        ),
      );
    }
    return SelectableText(
      formatted,
      style: TextStyle(
        fontFamily: kMonoFont,
        fontSize: 13.5,
        color: p.amber,
      ),
    );
  }

  Future<void> _showEditDialog(
    BuildContext context,
    Pm3Provider pm3,
    MifareBlock block,
  ) async {
    final dataCtrl = TextEditingController(
      text: block.hexData ?? '00000000000000000000000000000000',
    );
    final keyCtrl = TextEditingController();
    bool useKeyB = false;
    bool useMagicBackdoor = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text('写入块 #${block.globalBlockIndex}'),
          content: SizedBox(
            width: 440,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (block.isManufacturerBlock)
                  Padding(
                    padding: EdgeInsets.only(bottom: 8),
                    child: Text(
                      '提示：块 0 为厂商块，普通卡只读；CUID (Gen2) 可直接写，UID (Gen1a) 请勾选“Gen1a 后门写入”。',
                      style: TextStyle(
                        fontSize: 13.5,
                        color: AppPalette.of(ctx).amber,
                      ),
                    ),
                  ),
                TextField(
                  controller: dataCtrl,
                  style: const TextStyle(fontFamily: kMonoFont),
                  decoration: const InputDecoration(
                    labelText: '16 字节数据 (32位 Hex)',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: keyCtrl,
                  enabled: !useMagicBackdoor,
                  style: const TextStyle(fontFamily: kMonoFont),
                  decoration: const InputDecoration(
                    labelText: '覆盖密钥 (可选，12位 Hex)',
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Checkbox(
                      value: useKeyB,
                      onChanged: useMagicBackdoor
                          ? null
                          : (v) => setState(() => useKeyB = v ?? false),
                    ),
                    const Text('使用 KeyB'),
                    const SizedBox(width: 16),
                    Checkbox(
                      value: useMagicBackdoor,
                      onChanged: (v) =>
                          setState(() => useMagicBackdoor = v ?? false),
                    ),
                    const Text('Gen1a 后门写入'),
                  ],
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () {
                Navigator.pop(ctx);
                if (useMagicBackdoor) {
                  pm3.magicWriteBlock(block.globalBlockIndex, dataCtrl.text);
                } else {
                  pm3.writeSingleBlock(
                    block.globalBlockIndex,
                    dataCtrl.text,
                    useKeyB: useKeyB,
                    overrideKey: keyCtrl.text,
                  );
                }
              },
              child: const Text('确认写入'),
            ),
          ],
        ),
      ),
    );
  }
}

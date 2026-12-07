import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/pm3_provider.dart';
import '../../theme/app_theme.dart';
import '../widgets/drag_splitter.dart';
import '../widgets/panel_card.dart';

/// Dump 历史对比页面：保存每次读卡 Dump 快照，支持字节级差异高亮
class DiffPage extends StatefulWidget {
  const DiffPage({super.key});

  @override
  State<DiffPage> createState() => _DiffPageState();
}

class _DiffPageState extends State<DiffPage> {
  String? _snapAId;
  String? _snapBId;
  bool _onlyChanged = false;

  @override
  Widget build(BuildContext context) {
    final pm3 = context.watch<Pm3Provider>();
    final p = AppPalette.of(context);
    final snaps = pm3.dumpSnapshots;

    if (snaps.isNotEmpty && (_snapAId == null || !snaps.any((e) => e.id == _snapAId))) {
      _snapAId = snaps.first.id;
    }
    if (snaps.length >= 2 && (_snapBId == null || !snaps.any((e) => e.id == _snapBId))) {
      _snapBId = snaps[1].id;
    } else if (snaps.length == 1) {
      _snapBId = snaps.first.id;
    }

    final snapA = snaps.where((e) => e.id == _snapAId).firstOrNull;
    final snapB = snaps.where((e) => e.id == _snapBId).firstOrNull;

    final maxBlocks = [
      snapA?.blockHexList.length ?? 0,
      snapB?.blockHexList.length ?? 0,
    ].reduce((a, b) => a > b ? a : b);

    int diffCount = 0;
    final List<int> visibleBlocks = [];
    if (snapA != null && snapB != null) {
      for (int i = 0; i < maxBlocks; i++) {
        final a = i < snapA.blockHexList.length ? snapA.blockHexList[i] : null;
        final b = i < snapB.blockHexList.length ? snapB.blockHexList[i] : null;
        final changed = a != b;
        if (changed) diffCount++;
        if (!_onlyChanged || changed) {
          visibleBlocks.add(i);
        }
      }
    }

    return Padding(
      padding: const EdgeInsets.all(12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxLeft = (constraints.maxWidth - 420).clamp(260.0, 540.0);
          final leftWidth = pm3.diffLeftWidth.clamp(240.0, maxLeft);

          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 左侧：快照列表（宽度可拖拽调整并记忆）
              SizedBox(
                width: leftWidth,
            child: PanelCard(
              title: '历史快照 (${snaps.length})',
              expandChild: true,
              trailing: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  minimumSize: const Size(0, 28),
                ),
                onPressed: () async {
                  final res = await FilePicker.pickFiles(
                    dialogTitle: '导入 .bin / .eml 作为快照',
                    type: FileType.custom,
                    allowedExtensions: ['bin', 'eml'],
                  );
                  if (res.isNotEmpty && res.single.path != null) {
                    await pm3.importSnapshotFromFile(res.single.path!);
                  }
                },
                icon: const Icon(LucideIcons.folderOpen, size: 16),
                label: const Text('导入'),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton.icon(
                    onPressed: pm3.card.hasUid
                        ? () => pm3.saveCurrentCardSnapshot(note: '工作台读卡快照')
                        : null,
                    icon: const Icon(LucideIcons.bookmark, size: 16),
                    label: const Text('保存当前卡片为快照'),
                  ),
                  const SizedBox(height: 8),
                  const Divider(),
                  const SizedBox(height: 8),
                  Expanded(
                    child: snaps.isEmpty
                        ? Center(
                            child: Text(
                              '暂无快照，可先读卡或导入 .bin/.eml 文件。',
                              style: TextStyle(fontSize: 13.5, color: p.textMuted),
                              textAlign: TextAlign.center,
                            ),
                          )
                        : ListView.separated(
                            itemCount: snaps.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 8),
                            itemBuilder: (ctx, i) {
                              final s = snaps[i];
                              final isA = s.id == _snapAId;
                              final isB = s.id == _snapBId;
                              return Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: (isA || isB) ? p.panelRaised : p.bg,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: (isA || isB) ? p.amber : p.border,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Text(
                                          s.uid.isEmpty ? '未知 UID' : s.uid,
                                          style: TextStyle(
                                            fontFamily: kMonoFont,
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w600,
                                            color: p.textPrimary,
                                          ),
                                        ),
                                        const Spacer(),
                                        if (isA)
                                          _TagBadge(text: 'A', color: p.amber),
                                        if (isB) ...[
                                          const SizedBox(width: 4),
                                          _TagBadge(text: 'B', color: p.success),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '${s.timeTag} · ${s.cardType.label} ${s.note}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: p.textMuted,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        TextButton(
                                          onPressed: () =>
                                              setState(() => _snapAId = s.id),
                                          child: const Text('设为 A'),
                                        ),
                                        TextButton(
                                          onPressed: () =>
                                              setState(() => _snapBId = s.id),
                                          child: const Text('设为 B'),
                                        ),
                                        const Spacer(),
                                        IconButton(
                                          icon: Icon(
                                            LucideIcons.trash2,
                                            size: 16,
                                            color: p.error,
                                          ),
                                          visualDensity: VisualDensity.compact,
                                          onPressed: () => pm3.deleteSnapshot(s.id),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
          ),
          DragSplitter.vertical(
            onDragDelta: (dx) {
              pm3.setDiffLeftWidth((leftWidth + dx).clamp(240.0, maxLeft));
            },
            onDragEnd: () =>
                pm3.setDiffLeftWidth(pm3.diffLeftWidth, persist: true),
            onDoubleTap: () => pm3.setDiffLeftWidth(300.0, persist: true),
          ),

          // 右侧：差异对比表格
          Expanded(
            child: PanelCard(
              title: '块数据差异对比（A vs B）',
              expandChild: true,
              showGrid: true,
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '差异块: $diffCount / $maxBlocks',
                    style: TextStyle(
                      fontFamily: kMonoFont,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: diffCount > 0 ? p.amber : p.success,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Checkbox(
                    value: _onlyChanged,
                    onChanged: (v) => setState(() => _onlyChanged = v ?? false),
                  ),
                  Text(
                    '仅显示差异块',
                    style: TextStyle(fontSize: 13.5, color: p.textPrimary),
                  ),
                ],
              ),
              child: (snapA == null || snapB == null)
                  ? Center(
                      child: Text(
                        '请从左侧至少选择两个快照（设为 A / 设为 B）进行对比。',
                        style: TextStyle(color: p.textMuted),
                      ),
                    )
                  : ListView.builder(
                      itemCount: visibleBlocks.length,
                      itemBuilder: (ctx, idx) {
                        final blkIdx = visibleBlocks[idx];
                        final hexA = blkIdx < snapA.blockHexList.length
                            ? (snapA.blockHexList[blkIdx] ?? ('-' * 32))
                            : ('-' * 32);
                        final hexB = blkIdx < snapB.blockHexList.length
                            ? (snapB.blockHexList[blkIdx] ?? ('-' * 32))
                            : ('-' * 32);
                        final changed = hexA != hexB;
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: changed ? p.amberBg : Colors.transparent,
                            border: Border(bottom: BorderSide(color: p.border)),
                          ),
                          child: Row(
                            children: [
                              SizedBox(
                                width: 54,
                                child: Text(
                                  '#${blkIdx.toString().padLeft(3, '0')}',
                                  style: TextStyle(
                                    fontFamily: kMonoFont,
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w600,
                                    color: changed ? p.amber : p.textMuted,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: _DiffHexRow(
                                  hex: hexA,
                                  otherHex: hexB,
                                  highlightColor: p.error,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: _DiffHexRow(
                                  hex: hexB,
                                  otherHex: hexA,
                                  highlightColor: p.success,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
          ),
        ],
      );
        },
      ),
    );
  }
}

class _DiffHexRow extends StatelessWidget {
  final String hex;
  final String otherHex;
  final Color highlightColor;

  const _DiffHexRow({
    required this.hex,
    required this.otherHex,
    required this.highlightColor,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final spans = <TextSpan>[];
    for (int i = 0; i < 32 && i + 1 < hex.length; i += 2) {
      final byteA = hex.substring(i, i + 2);
      final byteB =
          (i + 1 < otherHex.length) ? otherHex.substring(i, i + 2) : '--';
      final diff = byteA != byteB;
      spans.add(
        TextSpan(
          text: i == 0 ? byteA : ' $byteA',
          style: TextStyle(
            fontFamily: kMonoFont,
            fontSize: 13,
            fontWeight: diff ? FontWeight.w700 : FontWeight.w400,
            color: diff ? highlightColor : p.textPrimary,
          ),
        ),
      );
    }
    return SelectableText.rich(TextSpan(children: spans));
  }
}

class _TagBadge extends StatelessWidget {
  final String text;
  final Color color;
  const _TagBadge({required this.text, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        border: Border.all(color: color),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: kMonoFont,
          fontSize: 10,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../providers/pm3_provider.dart';
import '../../theme/app_theme.dart';
import 'panel_card.dart';

/// 卡片识别信息面板（IBM Plex Sans 标签 + IBM Plex Mono 十六进制读数）
class CardInfoCard extends StatefulWidget {
  const CardInfoCard({super.key});

  @override
  State<CardInfoCard> createState() => _CardInfoCardState();
}

class _CardInfoCardState extends State<CardInfoCard> {
  String _lastUid = '';
  Color? _pulseBorder;
  Timer? _pulseTimer;

  @override
  void dispose() {
    _pulseTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final pm3 = context.watch<Pm3Provider>();
    final card = pm3.card;

    if (card.uid.isNotEmpty && card.uid != _lastUid) {
      _lastUid = card.uid;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        setState(() => _pulseBorder = p.success);
        _pulseTimer?.cancel();
        _pulseTimer = Timer(const Duration(milliseconds: 450), () {
          if (mounted) {
            setState(() => _pulseBorder = null);
          }
        });
      });
    }

    return PanelCard(
      title: '卡片信息',
      padding: const EdgeInsets.all(12),
      borderOverride: _pulseBorder,
      trailing: card.magicType != null
          ? Container(
              padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: p.amberBg,
                border: Border.all(
                  color: p.amber.withValues(alpha: 0.5),
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                card.magicType!,
                style: TextStyle(
                  fontFamily: kMonoFont,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: p.amber,
                ),
              ),
            )
          : (card.prngWeak
              ? Container(
                  padding:
                      EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: p.successBg,
                    border: Border.all(
                      color: p.success.withValues(alpha: 0.45),
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '弱随机数',
                    style: TextStyle(
                      fontFamily: kMonoFont,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: p.success,
                    ),
                  ),
                )
              : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                flex: 3,
                child: _ReadoutCell(
                  label: 'UID',
                  value: card.hasUid ? card.uid : '-- -- -- --',
                  isMono: true,
                  onCopy: card.hasUid
                      ? () {
                          Clipboard.setData(ClipboardData(text: card.uid));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('已复制 UID'),
                              duration: Duration(seconds: 1),
                            ),
                          );
                        }
                      : null,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: _ReadoutCell(
                  label: '卡片类型',
                  value: card.hasUid ? card.type.label : '未识别',
                  isMono: false,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: _ReadoutCell(
                  label: 'ATQA',
                  value: card.hasUid ? card.atqa : '-- --',
                  isMono: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ReadoutCell(
                  label: 'SAK',
                  value: card.hasUid ? card.sak : '--',
                  isMono: true,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _ReadoutCell(
                  label: '已解锁扇区',
                  value: '${card.verifiedSectorCount} / ${card.sectors.length}',
                  isMono: true,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReadoutCell extends StatelessWidget {
  final String label;
  final String value;
  final bool isMono;
  final VoidCallback? onCopy;

  const _ReadoutCell({
    required this.label,
    required this.value,
    required this.isMono,
    this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final isEmpty = value.startsWith('--') || value == '未识别';
    return Container(
      padding: EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      decoration: BoxDecoration(
        color: p.bg,
        border: Border.all(color: p.border),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: p.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: TextStyle(
                    fontFamily: isMono ? kMonoFont : kUiFont,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    fontFeatures:
                        isMono ? [FontFeature.tabularFigures()] : null,
                    color: isEmpty
                        ? p.textMuted
                        : p.textPrimary,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (onCopy != null)
            GestureDetector(
              onTap: onCopy,
              child: Padding(
                padding: EdgeInsets.all(4),
                child: Icon(
                  LucideIcons.copy,
                  size: 16,
                  color: p.textMuted,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

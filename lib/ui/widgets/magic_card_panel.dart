import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/pm3_provider.dart';
import '../../theme/app_theme.dart';

/// UID 卡 / Magic Card 专用操作面板
class MagicCardPanel extends StatefulWidget {
  const MagicCardPanel({super.key});

  @override
  State<MagicCardPanel> createState() => _MagicCardPanelState();
}

class _MagicCardPanelState extends State<MagicCardPanel> {
  final _uidCtrl = TextEditingController();
  final _blockIdxCtrl = TextEditingController(text: '0');
  final _blockDataCtrl = TextEditingController();

  @override
  void dispose() {
    _uidCtrl.dispose();
    _blockIdxCtrl.dispose();
    _blockDataCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final pm3 = context.watch<Pm3Provider>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '适用于无需密钥的后门 UID 卡 (Gen1a) 与可改块 0 的 CUID 卡 (Gen2)：',
          style: TextStyle(
            fontSize: 13.5,
            color: p.textMuted,
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            OutlinedButton.icon(
              onPressed: pm3.isConnected && !pm3.isBusy
                  ? () => pm3.magicReadUid()
                  : null,
              icon: const Icon(LucideIcons.fingerprint, size: 16),
              label: const Text('读取 Gen1a UID'),
            ),
            SizedBox(
              width: 205,
              child: TextField(
                controller: _uidCtrl,
                style: const TextStyle(fontFamily: kMonoFont),
                decoration: const InputDecoration(
                  labelText: '新 UID (8或14位Hex)',
                  hintText: '如 11223344',
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: pm3.isConnected && !pm3.isBusy
                  ? () => pm3.magicWriteUid(_uidCtrl.text)
                  : null,
              icon: Icon(LucideIcons.pencil, size: 16),
              label: Text('修改 UID'),
            ),
            OutlinedButton.icon(
              onPressed: pm3.isConnected && !pm3.isBusy
                  ? () => _confirmWipe(context, pm3)
                  : null,
              style: OutlinedButton.styleFrom(
                side: BorderSide(color: p.error),
              ),
              icon: Icon(
                LucideIcons.eraser,
                size: 16,
                color: p.error,
              ),
              label: Text(
                '格式化 (Gen1a)',
                style: TextStyle(color: p.error),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        const Divider(),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 88,
              child: TextField(
                controller: _blockIdxCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontFamily: kMonoFont),
                decoration: const InputDecoration(labelText: '块号'),
              ),
            ),
            OutlinedButton.icon(
              onPressed: pm3.isConnected && !pm3.isBusy
                  ? () {
                      final idx = int.tryParse(_blockIdxCtrl.text.trim()) ?? 0;
                      pm3.magicReadBlock(idx);
                    }
                  : null,
              icon: const Icon(LucideIcons.download, size: 16),
              label: const Text('后门读块'),
            ),
            SizedBox(
              width: 300,
              child: TextField(
                controller: _blockDataCtrl,
                style: const TextStyle(fontFamily: kMonoFont),
                decoration: const InputDecoration(
                  labelText: '块数据 (32位 Hex)',
                  hintText: '00000000000000000000000000000000',
                ),
              ),
            ),
            OutlinedButton.icon(
              onPressed: pm3.isConnected && !pm3.isBusy
                  ? () {
                      final idx = int.tryParse(_blockIdxCtrl.text.trim()) ?? 0;
                      pm3.magicWriteBlock(idx, _blockDataCtrl.text);
                    }
                  : null,
              icon: const Icon(LucideIcons.upload, size: 16),
              label: const Text('后门写块'),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _confirmWipe(BuildContext context, Pm3Provider pm3) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('确认擦除 UID 卡？'),
        content: const Text('此操作将清空卡片所有扇区并重置为默认出厂密钥 (FFFFFFFFFFFF)，不可撤销。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认擦除'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await pm3.magicWipeCard();
    }
  }
}

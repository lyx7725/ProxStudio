import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/pm3_provider.dart';
import '../../theme/app_theme.dart';

/// 密钥恢复二级面板：Nested / Hardnested / Darkside + 实时进度条
class AttackPanel extends StatefulWidget {
  const AttackPanel({super.key});

  @override
  State<AttackPanel> createState() => _AttackPanelState();
}

class _AttackPanelState extends State<AttackPanel> {
  final _knownKeyCtrl = TextEditingController(text: 'FFFFFFFFFFFF');
  int _knownSector = 0;
  bool _knownKeyB = false;
  int _targetSector = 1;
  bool _targetKeyB = false;

  @override
  void dispose() {
    _knownKeyCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final pm3 = context.watch<Pm3Provider>();
    final atk = pm3.attackProgress;
    final sectorCount = pm3.card.sectors.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 108,
              child: DropdownButtonFormField<int>(
                initialValue: _knownSector.clamp(0, sectorCount - 1),
                dropdownColor: p.panelRaised,
                decoration: const InputDecoration(labelText: '已知扇区'),
                items: List.generate(
                  sectorCount,
                  (i) => DropdownMenuItem(
                    value: i,
                    child: Text('S$i', style: const TextStyle(fontFamily: kMonoFont)),
                  ),
                ),
                onChanged: atk.running
                    ? null
                    : (v) => setState(() => _knownSector = v ?? 0),
              ),
            ),
            SizedBox(
              width: 142,
              child: DropdownButtonFormField<bool>(
                initialValue: _knownKeyB,
                dropdownColor: p.panelRaised,
                decoration: const InputDecoration(labelText: '已知类型'),
                items: const [
                  DropdownMenuItem(value: false, child: Text('Key A')),
                  DropdownMenuItem(value: true, child: Text('Key B')),
                ],
                onChanged: atk.running
                    ? null
                    : (v) => setState(() => _knownKeyB = v ?? false),
              ),
            ),
            SizedBox(
              width: 168,
              child: TextField(
                controller: _knownKeyCtrl,
                enabled: !atk.running,
                style: TextStyle(fontFamily: kMonoFont),
                decoration: const InputDecoration(labelText: '已知密钥 (Hex)'),
              ),
            ),
            SizedBox(
              width: 112,
              child: DropdownButtonFormField<int>(
                initialValue: _targetSector.clamp(0, sectorCount - 1),
                dropdownColor: p.panelRaised,
                decoration: const InputDecoration(labelText: '目标扇区(Hard)'),
                items: List.generate(
                  sectorCount,
                  (i) => DropdownMenuItem(
                    value: i,
                    child: Text('S$i', style: const TextStyle(fontFamily: kMonoFont)),
                  ),
                ),
                onChanged: atk.running
                    ? null
                    : (v) => setState(() => _targetSector = v ?? 1),
              ),
            ),
            SizedBox(
              width: 142,
              child: DropdownButtonFormField<bool>(
                initialValue: _targetKeyB,
                dropdownColor: p.panelRaised,
                decoration: const InputDecoration(labelText: '目标类型'),
                items: const [
                  DropdownMenuItem(value: false, child: Text('Key A')),
                  DropdownMenuItem(value: true, child: Text('Key B')),
                ],
                onChanged: atk.running
                    ? null
                    : (v) => setState(() => _targetKeyB = v ?? false),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: pm3.isConnected && !pm3.isBusy
                  ? () => pm3.runNestedAttack(
                        knownSector: _knownSector,
                        knownKeyB: _knownKeyB,
                        knownKey: _knownKeyCtrl.text,
                      )
                  : null,
              icon: const Icon(LucideIcons.keyRound, size: 15),
              label: const Text('Nested'),
            ),
            OutlinedButton.icon(
              onPressed: pm3.isConnected && !pm3.isBusy
                  ? () => pm3.runHardnestedAttack(
                        knownSector: _knownSector,
                        knownKeyB: _knownKeyB,
                        knownKey: _knownKeyCtrl.text,
                        targetSector: _targetSector,
                        targetKeyB: _targetKeyB,
                      )
                  : null,
              icon: const Icon(LucideIcons.cpu, size: 16),
              label: const Text('Hardnested'),
            ),
            OutlinedButton.icon(
              onPressed: pm3.isConnected && !pm3.isBusy
                  ? () => pm3.runDarksideAttack()
                  : null,
              icon: Icon(LucideIcons.shield, size: 16),
              label: Text('Darkside'),
            ),
            if (atk.running)
              OutlinedButton.icon(
                onPressed: () => pm3.abortAttack(),
                style: OutlinedButton.styleFrom(
                  side: BorderSide(color: p.error),
                ),
                icon: Icon(
                  LucideIcons.square,
                  size: 16,
                  color: p.error,
                ),
                label: Text(
                  '停止',
                  style: TextStyle(color: p.error),
                ),
              ),
          ],
        ),

        if (atk.running || atk.stageText.isNotEmpty) ...[
          SizedBox(height: 12),
          Container(
            padding: EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.bg,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text(
                      atk.type?.label ?? '密钥恢复',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                        color: p.textPrimary,
                      ),
                    ),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        atk.stageText,
                        style: TextStyle(
                          fontSize: 13.5,
                          color: p.textMuted,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (atk.progress != null)
                      Text(
                        '${(atk.progress! * 100).toStringAsFixed(0)}%',
                        style: TextStyle(
                          fontFamily: kMonoFont,
                          fontWeight: FontWeight.w600,
                          color: p.amber,
                        ),
                      ),
                  ],
                ),
                SizedBox(height: 8),
                LinearProgressIndicator(
                  value: atk.running ? atk.progress : 1.0,
                  minHeight: 4,
                  backgroundColor: p.panelRaised,
                  color: p.amber,
                ),
                if (atk.foundKeysCount > 0) ...[
                  SizedBox(height: 8),
                  Text(
                    '已实时恢复 ${atk.foundKeysCount} 个密钥（已同步更新到扇区矩阵）',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: p.success,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

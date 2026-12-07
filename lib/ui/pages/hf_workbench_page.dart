import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/pm3_provider.dart';
import '../../services/pm3_command_registry.dart';
import '../../theme/app_theme.dart';
import '../widgets/drag_splitter.dart';
import '../widgets/panel_card.dart';

enum HfProtocolKind {
  iso14a('ISO 14443-A', 'hf 14a'),
  iso14b('ISO 14443-B', 'hf 14b'),
  iso15693('ISO 15693', 'hf 15'),
  iclass('iClass', 'hf iclass'),
  felica('FeliCa', 'hf felica'),
  topaz('Topaz', 'hf topaz'),
  legic('Legic', 'hf legic');

  final String label;
  final String prefix;
  const HfProtocolKind(this.label, this.prefix);
}

/// HF 通用高频工作台（覆盖非 Mifare 协议：14A / 14B / 15693 / iClass / FeliCa / Topaz / Legic）
class HfWorkbenchPage extends StatefulWidget {
  const HfWorkbenchPage({super.key});

  @override
  State<HfWorkbenchPage> createState() => _HfWorkbenchPageState();
}

class _HfWorkbenchPageState extends State<HfWorkbenchPage> {
  HfProtocolKind _protocol = HfProtocolKind.iso14a;
  final _apduCtrl = TextEditingController(text: '00A4040000');
  List<String> _outputLines = [];
  Map<String, String> _parsedInfo = {};

  @override
  void dispose() {
    _apduCtrl.dispose();
    super.dispose();
  }

  Future<void> _runHf(String cmd, String actionName) async {
    final res = await context.read<Pm3Provider>().executeCommandWithResult(
          cmd,
          category: 'HF工作台',
          actionName: actionName,
        );
    if (res != null && mounted) {
      setState(() {
        _outputLines = res.lines;
        _parsedInfo = Pm3CommandRegistry.extractStructuredSummary(res.lines);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final pm3 = context.watch<Pm3Provider>();
    final p = AppPalette.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. 协议切换 & 搜索
          PanelCard(
            title: '13.56MHz 高频协议工作台',
            padding: const EdgeInsets.all(12),
            trailing: FilledButton.icon(
              onPressed: pm3.isConnected && !pm3.isBusy
                  ? () => _runHf('hf search', 'HF 寻卡')
                  : null,
              icon: const Icon(LucideIcons.radio, size: 16),
              label: const Text('HF 寻卡 (hf search)'),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: HfProtocolKind.values.map((proto) {
                    final active = proto == _protocol;
                    return GestureDetector(
                      onTap: () => setState(() => _protocol = proto),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: active ? p.amberBg : p.bg,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: active ? p.amber : p.border,
                          ),
                        ),
                        child: Text(
                          proto.label,
                          style: TextStyle(
                            fontFamily: kMonoFont,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            color: active ? p.amber : p.textPrimary,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 12),
                _buildProtocolControls(pm3, p),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // 2. 结构化识别信息卡片
          PanelCard(
            title: '${_protocol.label} 解析数据',
            padding: const EdgeInsets.all(12),
            child: _parsedInfo.isEmpty
                ? Text(
                    '尚未读取高频卡片数据，请放置卡片后点击上方协议按钮。',
                    style: TextStyle(
                      fontSize: 14,
                      color: p.textMuted,
                    ),
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _parsedInfo.entries.take(12).map((e) {
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: p.bg,
                          border: Border.all(color: p.border),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.key,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: p.textMuted,
                              ),
                            ),
                            SelectableText(
                              e.value,
                              style: TextStyle(
                                fontFamily: kMonoFont,
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: p.success,
                              ),
                            ),
                          ],
                        ),
                      );
                    }).toList(),
                  ),
          ),
          const SizedBox(height: 12),

          // 3. 提示
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              '提示：完整协议原始输出与实时流式交互控制已统一整合至底部「输出终端」面板。',
              style: TextStyle(fontSize: 12, color: p.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProtocolControls(Pm3Provider pm3, AppPalette p) {
    final enabled = pm3.isConnected && !pm3.isBusy;
    final prefix = _protocol.prefix;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: enabled
                  ? () => _runHf('$prefix info', '${_protocol.label} Info')
                  : null,
              icon: const Icon(LucideIcons.info, size: 16),
              label: Text('读取 ${_protocol.label} Info'),
            ),
            OutlinedButton.icon(
              onPressed: enabled
                  ? () => _runHf('$prefix reader', '${_protocol.label} Reader')
                  : null,
              icon: const Icon(LucideIcons.nfc, size: 16),
              label: Text('持续读卡 ($prefix reader)'),
            ),
            if (_protocol == HfProtocolKind.iso15693 ||
                _protocol == HfProtocolKind.iclass ||
                _protocol == HfProtocolKind.legic ||
                _protocol == HfProtocolKind.topaz)
              OutlinedButton.icon(
                onPressed: enabled
                    ? () => _runHf('$prefix dump', '${_protocol.label} Dump')
                    : null,
                icon: const Icon(LucideIcons.download, size: 16),
                label: Text('整卡 Dump ($prefix dump)'),
              ),
            if (_protocol == HfProtocolKind.iso14a ||
                _protocol == HfProtocolKind.iso14b)
              OutlinedButton.icon(
                onPressed: enabled
                    ? () => _runHf('$prefix list', '${_protocol.label} Trace')
                    : null,
                icon: const Icon(LucideIcons.activity, size: 16),
                label: const Text('查看协议 Trace'),
              ),
          ],
        ),
        if (_protocol == HfProtocolKind.iso14a) ...[
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _apduCtrl,
                  style: const TextStyle(fontFamily: kMonoFont),
                  decoration: const InputDecoration(
                    labelText: '发送 ISO14443-4 APDU (Hex)',
                    hintText: '00A4040000',
                  ),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: enabled
                    ? () => _runHf(
                          'hf 14a apdu -d ${_apduCtrl.text.trim()}',
                          '发送 APDU',
                        )
                    : null,
                icon: const Icon(LucideIcons.send, size: 16),
                label: const Text('发送 APDU'),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

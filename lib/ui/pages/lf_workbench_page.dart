import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/pm3_provider.dart';
import '../../services/pm3_command_registry.dart';
import '../../theme/app_theme.dart';
import '../widgets/drag_splitter.dart';
import '../widgets/panel_card.dart';

/// LF 125kHz 低频专用工作台（EM410x / HID Prox / Indala / T55xx）
class LfWorkbenchPage extends StatefulWidget {
  const LfWorkbenchPage({super.key});

  @override
  State<LfWorkbenchPage> createState() => _LfWorkbenchPageState();
}

class _LfWorkbenchPageState extends State<LfWorkbenchPage> {
  final _emIdCtrl = TextEditingController();
  String _emTargetChip = 'T5577';

  String _hidFormat = 'H10301';
  final _hidFcCtrl = TextEditingController();
  final _hidCnCtrl = TextEditingController();

  final _t55BlkCtrl = TextEditingController(text: '0');
  final _t55DataCtrl = TextEditingController();

  List<String> _outputLines = [];
  Map<String, String> _parsedInfo = {};

  @override
  void dispose() {
    _emIdCtrl.dispose();
    _hidFcCtrl.dispose();
    _hidCnCtrl.dispose();
    _t55BlkCtrl.dispose();
    _t55DataCtrl.dispose();
    super.dispose();
  }

  Future<void> _runLf(String cmd, String actionName) async {
    final res = await context.read<Pm3Provider>().executeCommandWithResult(
          cmd,
          category: 'LF工作台',
          actionName: actionName,
        );
    if (res != null && mounted) {
      final summary = Pm3CommandRegistry.extractStructuredSummary(res.lines);
      // 自动回填探测到的 EM410x ID
      for (final entry in summary.entries) {
        if (entry.key.toLowerCase().contains('em 410x id') ||
            entry.key.toLowerCase() == 'id') {
          final clean = entry.value.replaceAll(RegExp(r'[^0-9A-Fa-f]'), '');
          if (clean.length == 10 && _emIdCtrl.text.isEmpty) {
            _emIdCtrl.text = clean.toUpperCase();
          }
        }
      }
      setState(() {
        _outputLines = res.lines;
        _parsedInfo = summary;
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
          // 1. 高频读卡操作区
          PanelCard(
            title: '125kHz 低频快速识别',
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: pm3.isConnected && !pm3.isBusy
                      ? () => _runLf('lf search', 'LF 寻卡')
                      : null,
                  icon: const Icon(LucideIcons.radio, size: 16),
                  label: const Text('LF 寻卡 (lf search)'),
                ),
                OutlinedButton.icon(
                  onPressed: pm3.isConnected && !pm3.isBusy
                      ? () => _runLf('lf em 410x reader', '读取 EM410x')
                      : null,
                  icon: const Icon(LucideIcons.idCard, size: 16),
                  label: const Text('读取 EM410x'),
                ),
                OutlinedButton.icon(
                  onPressed: pm3.isConnected && !pm3.isBusy
                      ? () => _runLf('lf hid reader', '读取 HID Prox')
                      : null,
                  icon: const Icon(LucideIcons.shieldCheck, size: 16),
                  label: const Text('读取 HID Prox'),
                ),
                OutlinedButton.icon(
                  onPressed: pm3.isConnected && !pm3.isBusy
                      ? () => _runLf('lf indala reader', '读取 Indala')
                      : null,
                  icon: const Icon(LucideIcons.waves, size: 16),
                  label: const Text('读取 Indala'),
                ),
                OutlinedButton.icon(
                  onPressed: pm3.isConnected && !pm3.isBusy
                      ? () => _runLf('lf t55xx detect', '检测 T55xx 芯片')
                      : null,
                  icon: const Icon(LucideIcons.cpu, size: 16),
                  label: const Text('检测 T55xx'),
                ),
                OutlinedButton.icon(
                  onPressed: pm3.isConnected && !pm3.isBusy
                      ? () => _runLf('lf tune', 'LF 天线调谐')
                      : null,
                  icon: const Icon(LucideIcons.audioWaveform, size: 16),
                  label: const Text('天线谐振测量'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // 2. 结构化识别结果卡片
          PanelCard(
            title: '低频卡片解析数据',
            padding: const EdgeInsets.all(12),
            child: _parsedInfo.isEmpty
                ? Text(
                    '尚未读取低频卡片，请将 125kHz 卡片置于低频天线区域并点击上方按钮。',
                    style: TextStyle(
                      fontSize: 14,
                      color: p.textMuted,
                    ),
                  )
                : Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _parsedInfo.entries.take(10).map((e) {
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
                                fontSize: 13,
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

          // 3. EM410x & HID Prox 克隆写入面板
          PanelCard(
            title: 'EM410x / HID 克隆与 T55xx 写入',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // EM410x 克隆行
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 210,
                      child: TextField(
                        controller: _emIdCtrl,
                        style: const TextStyle(fontFamily: kMonoFont),
                        decoration: const InputDecoration(
                          labelText: 'EM410x ID (10位 Hex)',
                          hintText: '0F0368568B',
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 185,
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _emTargetChip,
                        dropdownColor: p.panelRaised,
                        decoration: const InputDecoration(labelText: '目标空白卡'),
                        items: const [
                          DropdownMenuItem(value: 'T5577', child: Text('T5577')),
                          DropdownMenuItem(value: 'Q5', child: Text('Q5 / T5555')),
                          DropdownMenuItem(value: 'EM4305', child: Text('EM4305 / 4469')),
                        ],
                        onChanged: (v) =>
                            setState(() => _emTargetChip = v ?? 'T5577'),
                      ),
                    ),
                    FilledButton.icon(
                      onPressed: pm3.isConnected && !pm3.isBusy
                          ? () {
                              final id = _emIdCtrl.text.trim().toUpperCase();
                              if (!RegExp(r'^[0-9A-F]{10}$').hasMatch(id)) {
                                pm3.showToast('请输入 10 位十六进制 EM ID', isError: true);
                                return;
                              }
                              final flag = switch (_emTargetChip) {
                                'Q5' => '--q5',
                                'EM4305' => '--em',
                                _ => '',
                              };
                              _runLf(
                                'lf em 410x clone --id $id $flag'.trim(),
                                '克隆 EM410x ($id)',
                              );
                            }
                          : null,
                      icon: const Icon(LucideIcons.copy, size: 16),
                      label: const Text('克隆 EM410x'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 12),

                // HID Prox 克隆行
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 175,
                      child: DropdownButtonFormField<String>(
                        isExpanded: true,
                        initialValue: _hidFormat,
                        dropdownColor: p.panelRaised,
                        decoration: const InputDecoration(labelText: 'Wiegand 格式'),
                        items: const [
                          DropdownMenuItem(value: 'H10301', child: Text('H10301 (26bit)')),
                          DropdownMenuItem(value: 'C1k35s', child: Text('C1k35s (35bit)')),
                          DropdownMenuItem(value: 'H10302', child: Text('H10302 (37bit)')),
                        ],
                        onChanged: (v) =>
                            setState(() => _hidFormat = v ?? 'H10301'),
                      ),
                    ),
                    SizedBox(
                      width: 120,
                      child: TextField(
                        controller: _hidFcCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(fontFamily: kMonoFont),
                        decoration: const InputDecoration(labelText: 'FC (区码)'),
                      ),
                    ),
                    SizedBox(
                      width: 140,
                      child: TextField(
                        controller: _hidCnCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(fontFamily: kMonoFont),
                        decoration: const InputDecoration(labelText: 'CN (卡号)'),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: pm3.isConnected && !pm3.isBusy
                          ? () {
                              final fc = _hidFcCtrl.text.trim();
                              final cn = _hidCnCtrl.text.trim();
                              if (fc.isEmpty || cn.isEmpty) {
                                pm3.showToast('请输入 FC 和 CN 数值', isError: true);
                                return;
                              }
                              _runLf(
                                'lf hid clone -w $_hidFormat --fc $fc --cn $cn',
                                '克隆 HID Prox',
                              );
                            }
                          : null,
                      icon: const Icon(LucideIcons.upload, size: 16),
                      label: const Text('克隆 HID 到 T5577'),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(),
                const SizedBox(height: 12),

                // T55xx 块操作
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    SizedBox(
                      width: 90,
                      child: TextField(
                        controller: _t55BlkCtrl,
                        keyboardType: TextInputType.number,
                        style: const TextStyle(fontFamily: kMonoFont),
                        decoration: const InputDecoration(labelText: 'T55xx 块'),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: pm3.isConnected && !pm3.isBusy
                          ? () => _runLf(
                                'lf t55xx read -b ${_t55BlkCtrl.text.trim()}',
                                '读取 T55xx 块',
                              )
                          : null,
                      icon: const Icon(LucideIcons.download, size: 16),
                      label: const Text('读块'),
                    ),
                    SizedBox(
                      width: 210,
                      child: TextField(
                        controller: _t55DataCtrl,
                        style: const TextStyle(fontFamily: kMonoFont),
                        decoration: const InputDecoration(
                          labelText: '块数据 (8位 Hex)',
                          hintText: '000880E8',
                        ),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: pm3.isConnected && !pm3.isBusy
                          ? () {
                              final d = _t55DataCtrl.text.trim().toUpperCase();
                              if (!RegExp(r'^[0-9A-F]{8}$').hasMatch(d)) {
                                pm3.showToast('T55xx 块数据需为 8 位 Hex', isError: true);
                                return;
                              }
                              _runLf(
                                'lf t55xx write -b ${_t55BlkCtrl.text.trim()} -d $d',
                                '写入 T55xx 块',
                              );
                            }
                          : null,
                      icon: const Icon(LucideIcons.pencil, size: 16),
                      label: const Text('写块'),
                    ),
                    OutlinedButton.icon(
                      onPressed: pm3.isConnected && !pm3.isBusy
                          ? () => _runLf('lf t55xx wipe', '擦除重置 T55xx')
                          : null,
                      style: OutlinedButton.styleFrom(
                        side: BorderSide(color: p.error),
                      ),
                      icon: Icon(LucideIcons.eraser, size: 16, color: p.error),
                      label: Text('擦除 T55xx', style: TextStyle(color: p.error)),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 3. 说明：详细交互日志统一输出至底部常驻输出终端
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
}

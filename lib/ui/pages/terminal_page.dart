import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../models/terminal_line.dart';
import '../../providers/pm3_provider.dart';
import '../../theme/app_theme.dart';
import '../widgets/panel_card.dart';

/// 原始命令终端页面（示波器网格底 + IBM Plex Mono 输出流）
class TerminalPage extends StatefulWidget {
  const TerminalPage({super.key});

  @override
  State<TerminalPage> createState() => _TerminalPageState();
}

class _TerminalPageState extends State<TerminalPage> {
  final _cmdCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _focusNode = FocusNode();
  int _historyCursor = -1;

  static const List<String> _quickCommands = [
    'hw status',
    'hw version',
    'hf search',
    'lf search',
    'hf 14a info',
    'hf mf info',
    'hf mf autopwn',
  ];

  @override
  void dispose() {
    _cmdCtrl.dispose();
    _scrollCtrl.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _send() {
    final text = _cmdCtrl.text.trim();
    if (text.isEmpty) return;
    _cmdCtrl.clear();
    _historyCursor = -1;
    context.read<Pm3Provider>().sendRawCommand(text);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.jumpTo(_scrollCtrl.position.maxScrollExtent);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final pm3 = context.watch<Pm3Provider>();

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelCard(
            title: '常用快捷命令',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton.icon(
                  onPressed: () {
                    final full = pm3.terminalLines
                        .map((e) => '[${e.timeTag}] ${e.text}')
                        .join('\n');
                    Clipboard.setData(ClipboardData(text: full));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('已复制全部终端日志')),
                    );
                  },
                  icon: const Icon(LucideIcons.copy, size: 16),
                  label: const Text('复制日志'),
                ),
                TextButton.icon(
                  onPressed: pm3.clearTerminal,
                  icon: const Icon(LucideIcons.eraser, size: 16),
                  label: const Text('清空'),
                ),
              ],
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _quickCommands
                  .map(
                    (cmd) => OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 8,
                        ),
                        minimumSize: const Size(0, 30),
                      ),
                      onPressed: pm3.isConnected && !pm3.isBusy
                          ? () => pm3.sendRawCommand(cmd)
                          : null,
                      child: Text(
                        cmd,
                        style: const TextStyle(
                          fontFamily: kMonoFont,
                          fontSize: 13.5,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          SizedBox(height: 12),
          Expanded(
            child: PanelCard(
              title: '原始输出流',
              expandChild: true,
              showGrid: true,
              child: Container(
                decoration: BoxDecoration(
                  color: p.bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: p.border),
                ),
                padding: EdgeInsets.all(12),
                child: pm3.terminalLines.isEmpty
                    ? Center(
                        child: Text(
                          '等待命令输出... 连接设备后可直接输入任意 Proxmark3 命令（支持 HF/LF 全协议）',
                          style: TextStyle(
                            color: p.textMuted,
                            fontSize: 14,
                          ),
                        ),
                      )
                    : ListView.builder(
                        controller: _scrollCtrl,
                        itemCount: pm3.terminalLines.length,
                        itemBuilder: (ctx, i) {
                          final line = pm3.terminalLines[i];
                          Color color;
                          switch (line.kind) {
                            case TerminalLineKind.command:
                              color = p.amber;
                              break;
                            case TerminalLineKind.stderr:
                              color = p.error;
                              break;
                            case TerminalLineKind.system:
                              color = p.success;
                              break;
                            case TerminalLineKind.stdout:
                              color = p.textPrimary;
                              break;
                          }
                          final prefix = line.kind == TerminalLineKind.command
                              ? 'pm3 --> '
                              : '';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 1.5),
                            child: SelectableText(
                              '[${line.timeTag}] $prefix${line.text}',
                              style: TextStyle(
                                fontFamily: kMonoFont,
                                fontSize: 13.5,
                                height: 1.38,
                                color: color,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          KeyboardListener(
            focusNode: FocusNode(),
            onKeyEvent: (event) {
              if (event is KeyDownEvent && pm3.commandHistory.isNotEmpty) {
                if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
                  setState(() {
                    if (_historyCursor == -1) {
                      _historyCursor = pm3.commandHistory.length - 1;
                    } else if (_historyCursor > 0) {
                      _historyCursor--;
                    }
                    _cmdCtrl.text = pm3.commandHistory[_historyCursor];
                    _cmdCtrl.selection = TextSelection.fromPosition(
                      TextPosition(offset: _cmdCtrl.text.length),
                    );
                  });
                } else if (event.logicalKey == LogicalKeyboardKey.arrowDown &&
                    _historyCursor != -1) {
                  setState(() {
                    if (_historyCursor < pm3.commandHistory.length - 1) {
                      _historyCursor++;
                      _cmdCtrl.text = pm3.commandHistory[_historyCursor];
                    } else {
                      _historyCursor = -1;
                      _cmdCtrl.clear();
                    }
                  });
                }
              }
            },
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _cmdCtrl,
                    focusNode: _focusNode,
                    style: const TextStyle(fontFamily: kMonoFont),
                    onSubmitted: (_) => _send(),
                    decoration: const InputDecoration(
                      prefixText: 'pm3 --> ',
                      hintText: '输入任意 Proxmark3 命令，例如 hf mf autopwn / lf em 410x reader',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: pm3.isBusy ? null : _send,
                  icon: const Icon(LucideIcons.send, size: 16),
                  label: const Text('发送'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

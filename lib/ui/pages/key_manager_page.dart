import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../providers/pm3_provider.dart';
import '../../theme/app_theme.dart';
import '../widgets/panel_card.dart';

/// 密钥库管理页面（2px 直角仪器面板 + IBM Plex Mono 密钥列）
class KeyManagerPage extends StatefulWidget {
  const KeyManagerPage({super.key});

  @override
  State<KeyManagerPage> createState() => _KeyManagerPageState();
}

class _KeyManagerPageState extends State<KeyManagerPage> {
  final _hexCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();

  @override
  void dispose() {
    _hexCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final pm3 = context.watch<Pm3Provider>();

    return Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PanelCard(
            title: '添加常用密钥',
            padding: const EdgeInsets.all(12),
            trailing: Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () async {
                    final res = await FilePicker.pickFiles(
                      dialogTitle: '导入密钥字典 (.dic / .txt)',
                      type: FileType.custom,
                      allowedExtensions: ['dic', 'txt'],
                    );
                    if (res.isNotEmpty && res.single.path != null) {
                      final count = await pm3.importKeyFile(res.single.path!);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('已导入 $count 条新密钥')),
                        );
                      }
                    }
                  },
                  icon: const Icon(LucideIcons.folderOpen, size: 16),
                  label: const Text('导入字典'),
                ),
                OutlinedButton.icon(
                  onPressed: () async {
                    final uri = await FilePicker.saveFile(
                      dialogTitle: '导出密钥字典',
                      fileName: 'mfc_keys.dic',
                      bytes: Uint8List(0),
                    );
                    if (uri != null) {
                      await pm3.exportKeyFile(uri.toFilePath());
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('密钥库导出成功')),
                        );
                      }
                    }
                  },
                  icon: const Icon(LucideIcons.save, size: 16),
                  label: const Text('导出字典'),
                ),
              ],
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 210,
                  child: TextField(
                    controller: _hexCtrl,
                    style: const TextStyle(fontFamily: kMonoFont),
                    decoration: const InputDecoration(
                      labelText: '12 位 Hex 密钥',
                      hintText: 'FFFFFFFFFFFF',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _noteCtrl,
                    decoration: const InputDecoration(
                      labelText: '备注说明（可选）',
                      hintText: '例如：公司门禁扇区 2',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: () async {
                    final ok = await pm3.addKey(_hexCtrl.text, _noteCtrl.text);
                    if (ok) {
                      _hexCtrl.clear();
                      _noteCtrl.clear();
                    } else if (context.mounted && pm3.lastError != null) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(pm3.lastError!)),
                      );
                    }
                  },
                  icon: const Icon(LucideIcons.plus, size: 16),
                  label: const Text('添加密钥'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: PanelCard(
              title: '密钥列表（共 ${pm3.keys.length} 条）',
              padding: const EdgeInsets.all(12),
              expandChild: true,
              showGrid: true,
              child: ListView.separated(
                itemCount: pm3.keys.length,
                separatorBuilder: (_, _) => const Divider(height: 1),
                itemBuilder: (ctx, i) {
                  final entry = pm3.keys[i];
                  return SizedBox(
                    height: 32,
                    child: Row(
                      children: [
                        LedSquare(
                          color: entry.builtIn
                              ? p.unread
                              : p.success,
                          size: 6,
                        ),
                        SizedBox(width: 12),
                        SizedBox(
                          width: 145,
                          child: Text(
                            entry.keyHex,
                            style: TextStyle(
                              fontFamily: kMonoFont,
                              fontWeight: FontWeight.w600,
                              fontSize: 13,
                              color: p.textPrimary,
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            entry.note.isEmpty ? '—' : entry.note,
                            style: TextStyle(
                              fontSize: 14,
                              color: p.textMuted,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (entry.builtIn)
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: p.bg,
                              border: Border.all(color: p.border),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '内置',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: p.textMuted,
                              ),
                            ),
                          )
                        else
                          IconButton(
                            tooltip: '删除',
                            icon: Icon(
                              LucideIcons.trash2,
                              size: 16,
                              color: p.error,
                            ),
                            onPressed: () => pm3.removeKey(entry.keyHex),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

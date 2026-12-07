import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../providers/pm3_provider.dart';
import '../../theme/app_theme.dart';
import '../widgets/panel_card.dart';

/// 设置页面：外观主题（跟随系统/浅色/深色）、界面字体切换、PM3 Client 路径管理、关于软件
class SettingsPage extends StatelessWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final pm3 = context.watch<Pm3Provider>();
    final p = AppPalette.of(context);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. 外观与字体设置
          PanelCard(
            title: '外观与字体',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '默认跟随 Windows 系统深浅色切换；手动选择后将记住您的偏好。',
                  style: TextStyle(fontSize: 13.5, color: p.textMuted),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    _ThemeOptionCard(
                      label: '跟随系统',
                      sub: '自动同步 Windows 外观',
                      icon: LucideIcons.contrast,
                      selected: pm3.themeMode == ThemeMode.system,
                      onTap: () => pm3.setThemeMode(ThemeMode.system),
                    ),
                    _ThemeOptionCard(
                      label: '浅色模式',
                      sub: '明亮清晰的日间界面',
                      icon: LucideIcons.sun,
                      selected: pm3.themeMode == ThemeMode.light,
                      onTap: () => pm3.setThemeMode(ThemeMode.light),
                    ),
                    _ThemeOptionCard(
                      label: '深色模式',
                      sub: '低照度护眼深色界面',
                      icon: LucideIcons.moon,
                      selected: pm3.themeMode == ThemeMode.dark,
                      onTap: () => pm3.setThemeMode(ThemeMode.dark),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '界面字体',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '优先使用系统已安装的对应字体，若系统未安装则自动回退到微软雅黑。',
                            style: TextStyle(fontSize: 12.5, color: p.textMuted),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    SizedBox(
                      width: 260,
                      child: DropdownButtonFormField<UiFontChoice>(
                        initialValue: pm3.uiFont,
                        isExpanded: true,
                        dropdownColor: p.panelRaised,
                        decoration: const InputDecoration(
                          labelText: '选择界面字体',
                        ),
                        items: UiFontChoice.values
                            .map(
                              (f) => DropdownMenuItem(
                                value: f,
                                child: Text(f.label),
                              ),
                            )
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            pm3.setUiFont(v);
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 2. PM3 Client 路径配置
          PanelCard(
            title: 'Proxmark3 客户端路径',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '程序默认使用内置的 pm3_client\\proxmark3.exe；如需切换其他编译版本，可在此指定路径。',
                  style: TextStyle(fontSize: 13.5, color: p.textMuted),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: p.bg,
                    border: Border.all(color: p.border),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      StatusDot(
                        color: pm3.effectiveClientPath != null
                            ? p.success
                            : p.error,
                        size: 8,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SelectableText(
                          pm3.effectiveClientPath ?? '未检测到 proxmark3.exe',
                          style: TextStyle(
                            fontFamily: kMonoFont,
                            fontFamilyFallback: kMonoFontFallback,
                            fontSize: 13,
                            color: p.textPrimary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: pm3.isConnected
                          ? null
                          : () async {
                              final res = await FilePicker.pickFiles(
                                dialogTitle: '选择 proxmark3.exe',
                                type: FileType.custom,
                                allowedExtensions: ['exe'],
                              );
                              if (res.isNotEmpty && res.single.path != null) {
                                await pm3.setCustomClientPath(res.single.path);
                              }
                            },
                      icon: const Icon(LucideIcons.folderOpen, size: 16),
                      label: const Text('浏览选择 proxmark3.exe'),
                    ),
                    if (pm3.customClientPath != null)
                      OutlinedButton.icon(
                        onPressed: pm3.isConnected
                            ? null
                            : () => pm3.setCustomClientPath(null),
                        icon: const Icon(
                          LucideIcons.rotateCcw,
                          size: 16,
                        ),
                        label: const Text('恢复默认内置客户端'),
                      ),
                  ],
                ),
                if (pm3.isConnected)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      '提示：当前设备已连接，如需更改客户端路径请先断开连接。',
                      style: TextStyle(fontSize: 12.5, color: p.textMuted),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // 3. 关于软件
          PanelCard(
            title: '关于软件',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'ProxStudio',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: p.amberBg,
                        border: Border.all(color: p.amber.withValues(alpha: 0.45)),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        Pm3Provider.appVersion,
                        style: TextStyle(
                          fontFamily: kMonoFont,
                          fontFamilyFallback: kMonoFontFallback,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: p.amber,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  '作者 / 公司：lyx7725  ·  许可证：GPL-3.0',
                  style: TextStyle(fontSize: 12.5, color: p.textMuted),
                ),
                const SizedBox(height: 8),
                Text(
                  '基于 Flutter 与 Iceman / RRG 官方客户端构建，覆盖全协议命令中心、LF/HF/Mifare 专用工作台、批处理编排、历史对比与整卡分析报告。',
                  style: TextStyle(fontSize: 13.5, color: p.textMuted),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () async {
                        final uri = Uri.parse(Pm3Provider.githubRepoUrl);
                        await launchUrl(uri);
                      },
                      icon: const Icon(LucideIcons.externalLink, size: 16),
                      label: const Text('GitHub 仓库'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeOptionCard extends StatefulWidget {
  final String label;
  final String sub;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _ThemeOptionCard({
    required this.label,
    required this.sub,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_ThemeOptionCard> createState() => _ThemeOptionCardState();
}

class _ThemeOptionCardState extends State<_ThemeOptionCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          width: 205,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: widget.selected
                ? p.panelRaised
                : (_hovered ? p.hover : p.bg),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: widget.selected
                  ? p.amber
                  : (_hovered ? p.borderStrong : p.border),
            ),
          ),
          child: Row(
            children: [
              Icon(
                widget.icon,
                size: 20,
                color: widget.selected ? p.amber : p.textMuted,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: p.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      widget.sub,
                      style: TextStyle(fontSize: 12, color: p.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

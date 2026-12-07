import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../models/pm3_command_spec.dart';
import '../models/terminal_line.dart';
import '../providers/pm3_provider.dart';
import '../theme/app_theme.dart';
import 'pages/command_center_page.dart';
import 'pages/diff_page.dart';
import 'pages/hf_workbench_page.dart';
import 'pages/key_manager_page.dart';
import 'pages/lf_workbench_page.dart';
import 'pages/logs_page.dart';
import 'pages/pipeline_page.dart';
import 'pages/settings_page.dart';
import 'pages/workbench_page.dart';
import 'widgets/connection_card.dart';
import 'widgets/panel_card.dart';

/// 编辑器标签页模型（支持工作台页面与单个官方命令详情多标签并存）
class WorkbenchTab {
  final String id;
  final String title;
  final IconData icon;
  final int? moduleIndex;
  final Pm3CommandSpec? commandSpec;

  const WorkbenchTab.module({
    required int index,
    required this.title,
    required this.icon,
  })  : id = 'mod_$index',
        moduleIndex = index,
        commandSpec = null;

  WorkbenchTab.command(Pm3CommandSpec spec)
      : id = 'cmd_${spec.fullCommand}',
        title = spec.fullCommand,
        icon = LucideIcons.terminal,
        moduleIndex = null,
        commandSpec = spec;
}

class _ActivityItem {
  final int index;
  final String label;
  final IconData icon;
  const _ActivityItem(this.index, this.label, this.icon);
}

const List<_ActivityItem> _activities = [
  _ActivityItem(0, '命令中心', LucideIcons.terminal),
  _ActivityItem(1, 'Mifare 工作台', LucideIcons.creditCard),
  _ActivityItem(2, 'LF 低频工作台', LucideIcons.audioWaveform),
  _ActivityItem(3, 'HF 通用工作台', LucideIcons.nfc),
  _ActivityItem(4, '批处理编排', LucideIcons.workflow),
  _ActivityItem(5, '历史对比', LucideIcons.gitCompareArrows),
  _ActivityItem(6, '密钥库管理', LucideIcons.key),
  _ActivityItem(7, '操作日志', LucideIcons.history),
  _ActivityItem(8, '设置', LucideIcons.settings),
];

/// VS Code 风格主工作台外壳：
/// Activity Bar (48px) | 可拖拽侧边面板 | 多标签主工作区 | 底部可展开输出终端 | 单行状态栏
class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  final List<WorkbenchTab> _openTabs = [];
  final Set<String> _closingTabIds = {};
  final Set<String> _initialTabIds = {};
  String _activeTabId = '';

  final TextEditingController _stdinCtrl = TextEditingController();
  final ScrollController _termScrollCtrl = ScrollController();
  int _lastTermLen = 0;

  @override
  void initState() {
    super.initState();
    const initialTab = WorkbenchTab.module(
      index: 1,
      title: 'Mifare 工作台',
      icon: LucideIcons.creditCard,
    );
    _openTabs.add(initialTab);
    _initialTabIds.add(initialTab.id);
    _activeTabId = initialTab.id;
  }

  @override
  void dispose() {
    _stdinCtrl.dispose();
    _termScrollCtrl.dispose();
    super.dispose();
  }

  void _openModuleTab(int moduleIndex) {
    final item = _activities.firstWhere(
      (a) => a.index == moduleIndex,
      orElse: () => _activities[1],
    );
    final id = 'mod_${item.index}';
    setState(() {
      _closingTabIds.remove(id);
      if (!_openTabs.any((t) => t.id == id)) {
        _openTabs.add(
          WorkbenchTab.module(
            index: item.index,
            title: item.label,
            icon: item.icon,
          ),
        );
      }
      _activeTabId = id;
    });
  }

  void _openCommandTab(Pm3CommandSpec spec) {
    final id = 'cmd_${spec.fullCommand}';
    setState(() {
      _closingTabIds.remove(id);
      if (!_openTabs.any((t) => t.id == id)) {
        _openTabs.add(WorkbenchTab.command(spec));
      }
      _activeTabId = id;
    });
  }

  void _closeTab(String id) {
    if (_closingTabIds.contains(id)) return;
    setState(() {
      final idx = _openTabs.indexWhere((t) => t.id == id);
      if (idx == -1) return;
      _closingTabIds.add(id);
      if (_activeTabId == id) {
        final remaining = _openTabs
            .where((t) => t.id != id && !_closingTabIds.contains(t.id))
            .toList();
        if (remaining.isEmpty) {
          _activeTabId = '';
        } else {
          final nextIdx = idx.clamp(0, remaining.length - 1);
          _activeTabId = remaining[nextIdx].id;
        }
      }
    });
  }

  void _finishCloseTab(String id) {
    if (!mounted) return;
    setState(() {
      _closingTabIds.remove(id);
      _openTabs.removeWhere((t) => t.id == id);
    });
  }

  Future<void> _sendStdin() async {
    final text = _stdinCtrl.text;
    _stdinCtrl.clear();
    await context.read<Pm3Provider>().sendStdinInput(text);
  }

  @override
  Widget build(BuildContext context) {
    final pm3 = context.watch<Pm3Provider>();
    final p = AppPalette.of(context);

    // 响应外部快捷跳转请求（如侧边栏打开特定模块或命令）
    if (pm3.pendingCommandToOpen != null) {
      final cmd = pm3.pendingCommandToOpen!;
      pm3.pendingCommandToOpen = null;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          pm3.setActiveActivityIndex(0);
          _openCommandTab(cmd);
        }
      });
    }

    // 终端新增输出时自动滚到底部
    if (pm3.terminalLines.length != _lastTermLen) {
      _lastTermLen = pm3.terminalLines.length;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_termScrollCtrl.hasClients) {
          _termScrollCtrl.jumpTo(_termScrollCtrl.position.maxScrollExtent);
        }
      });
    }

    final activeTab = _openTabs.cast<WorkbenchTab?>().firstWhere(
          (t) => t?.id == _activeTabId,
          orElse: () => _openTabs.isNotEmpty ? _openTabs.first : null,
        );
    final activeActivity = _activities.firstWhere(
      (a) => a.index == pm3.activeActivityIndex,
      orElse: () => _activities[1],
    );

    final statusColor = pm3.isConnected
        ? p.success
        : (pm3.isConnecting ? p.amber : p.unread);
    final statusText = pm3.isConnected
        ? '已连接 (${pm3.connectedPort})'
        : (pm3.isConnecting ? '连接中...' : '未连接');

    return Scaffold(
      backgroundColor: p.bg,
      body: Stack(
        children: [
          Column(
            children: [
              // 上半主体：Activity Bar | Side Panel | Multi-Tab Editor
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // 1. 最左侧窄活动栏（48px，仅图标）
                    Container(
                      width: 48,
                      decoration: BoxDecoration(
                        color: p.panel,
                        border: Border(
                          right: BorderSide(color: p.border, width: 1),
                        ),
                      ),
                      child: Column(
                        children: [
                          const SizedBox(height: 8),
                          Tooltip(
                            message: 'Proxmark3 GUI ${Pm3Provider.appVersion}',
                            child: SvgPicture.asset(
                              'assets/icon/app_icon.svg',
                              width: 22,
                              height: 22,
                            ),
                          ),
                          const SizedBox(height: 12),
                          for (final item in _activities.where((a) => a.index < 8))
                            _ActivityIconButton(
                              icon: item.icon,
                              tooltip: item.label,
                              active: pm3.activeActivityIndex == item.index &&
                                  pm3.sidePanelOpen,
                              onTap: () {
                                if (pm3.activeActivityIndex == item.index) {
                                  pm3.setSidePanelOpen(!pm3.sidePanelOpen);
                                } else {
                                  pm3.setActiveActivityIndex(item.index);
                                  pm3.setSidePanelOpen(true);
                                  if (item.index != 0) {
                                    _openModuleTab(item.index);
                                  }
                                }
                              },
                            ),
                          const Spacer(),
                          _ActivityIconButton(
                            icon: LucideIcons.settings,
                            tooltip: '设置',
                            active: pm3.activeActivityIndex == 8 &&
                                pm3.sidePanelOpen,
                            onTap: () {
                              pm3.setActiveActivityIndex(8);
                              _openModuleTab(8);
                            },
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),

                    // 2. 可拖拽宽度的侧边面板（带 200ms 平滑开合过渡）
                    ClipRect(
                      child: AnimatedSize(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        alignment: Alignment.centerLeft,
                        child: pm3.sidePanelOpen
                            ? Row(
                                mainAxisSize: MainAxisSize.min,
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Container(
                                    width: pm3.sidePanelWidth,
                                    color: p.panelGradientEnd,
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        // 侧边面板标题栏
                                        Container(
                                          height: 34,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: p.panel,
                                            border: Border(
                                              bottom: BorderSide(
                                                color: p.border,
                                                width: 1,
                                              ),
                                            ),
                                          ),
                                          child: Row(
                                            children: [
                                              Text(
                                                activeActivity.label,
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: p.textPrimary,
                                                ),
                                              ),
                                              const Spacer(),
                                              if (pm3.activeActivityIndex == 0)
                                                IconButton(
                                                  tooltip: '刷新官方命令树',
                                                  padding: EdgeInsets.zero,
                                                  constraints:
                                                      const BoxConstraints(
                                                    minWidth: 24,
                                                    minHeight: 24,
                                                  ),
                                                  icon: pm3.isLoadingCatalog
                                                      ? const SizedBox(
                                                          width: 13,
                                                          height: 13,
                                                          child:
                                                              CircularProgressIndicator(
                                                            strokeWidth: 2,
                                                          ),
                                                        )
                                                      : Icon(
                                                          LucideIcons.refreshCw,
                                                          size: 14,
                                                          color: p.textMuted,
                                                        ),
                                                  onPressed:
                                                      pm3.isLoadingCatalog
                                                          ? null
                                                          : () => pm3
                                                              .refreshCommandCatalog(),
                                                ),
                                              IconButton(
                                                tooltip: '收起侧边栏',
                                                padding: EdgeInsets.zero,
                                                constraints:
                                                    const BoxConstraints(
                                                  minWidth: 24,
                                                  minHeight: 24,
                                                ),
                                                icon: Icon(
                                                  LucideIcons.panelLeftClose,
                                                  size: 14,
                                                  color: p.textMuted,
                                                ),
                                                onPressed: () =>
                                                    pm3.setSidePanelOpen(false),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Expanded(
                                          child: _buildSidePanelContent(
                                            context,
                                            pm3,
                                            p,
                                            activeTab,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  MouseRegion(
                                    cursor: SystemMouseCursors.resizeColumn,
                                    child: GestureDetector(
                                      behavior: HitTestBehavior.translucent,
                                      onHorizontalDragUpdate: (d) =>
                                          pm3.setSidePanelWidth(
                                        pm3.sidePanelWidth + d.delta.dx,
                                      ),
                                      onHorizontalDragEnd: (_) =>
                                          pm3.setSidePanelWidth(
                                        pm3.sidePanelWidth,
                                        persist: true,
                                      ),
                                      onDoubleTap: () => pm3.setSidePanelWidth(
                                        280.0,
                                        persist: true,
                                      ),
                                      child: Container(
                                        width: 4,
                                        decoration: BoxDecoration(
                                          border: Border(
                                            left: BorderSide(
                                              color: p.border,
                                              width: 1,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : const SizedBox.shrink(),
                      ),
                    ),

                    // 3. 中间主工作区（标签栏 + 编辑器内容）
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 顶部标签栏 (34px)
                          Container(
                            height: 34,
                            decoration: BoxDecoration(
                              color: p.panel,
                              border: Border(
                                bottom: BorderSide(color: p.border, width: 1),
                              ),
                            ),
                            child: Row(
                              children: [
                                if (!pm3.sidePanelOpen)
                                  IconButton(
                                    tooltip: '展开侧边栏',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(
                                      minWidth: 32,
                                      minHeight: 34,
                                    ),
                                    icon: Icon(
                                      LucideIcons.panelLeftOpen,
                                      size: 15,
                                      color: p.textMuted,
                                    ),
                                    onPressed: () => pm3.setSidePanelOpen(true),
                                  ),
                                Expanded(
                                  child: ListView.builder(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: _openTabs.length,
                                    itemBuilder: (ctx, i) {
                                      final tab = _openTabs[i];
                                      final isActive = tab.id == activeTab?.id;
                                      return _AnimatedWorkbenchTab(
                                        key: ValueKey('tab_${tab.id}'),
                                        animateIn: !_initialTabIds.contains(tab.id),
                                        closing: _closingTabIds.contains(tab.id),
                                        onClosed: () => _finishCloseTab(tab.id),
                                        child: Listener(
                                        onPointerDown: (event) {
                                          if (event.kind ==
                                                  PointerDeviceKind.mouse &&
                                              (event.buttons &
                                                      kMiddleMouseButton) !=
                                                  0) {
                                            _closeTab(tab.id);
                                          }
                                        },
                                        child: GestureDetector(
                                          onTap: () => setState(
                                            () => _activeTabId = tab.id,
                                          ),
                                          child: Container(
                                          height: 34,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: isActive ? p.bg : p.panel,
                                            border: Border(
                                              top: BorderSide(
                                                color: isActive
                                                    ? p.amber
                                                    : Colors.transparent,
                                                width: 2,
                                              ),
                                              right: BorderSide(
                                                color: p.border,
                                                width: 1,
                                              ),
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                tab.icon,
                                                size: 14,
                                                color: isActive
                                                    ? p.amber
                                                    : p.textMuted,
                                              ),
                                              const SizedBox(width: 6),
                                              Text(
                                                tab.title,
                                                style: TextStyle(
                                                  fontFamily:
                                                      tab.commandSpec != null
                                                          ? kMonoFont
                                                          : null,
                                                  fontFamilyFallback:
                                                      tab.commandSpec != null
                                                          ? kMonoFontFallback
                                                          : null,
                                                  fontSize: 12.5,
                                                  fontWeight: isActive
                                                      ? FontWeight.w600
                                                      : FontWeight.w400,
                                                  color: isActive
                                                      ? p.textPrimary
                                                      : p.textMuted,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              InkWell(
                                                onTap: () => _closeTab(tab.id),
                                                child: Icon(
                                                  LucideIcons.x,
                                                  size: 13,
                                                  color: p.textMuted,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // 主工作区内容（190ms 淡入+微位移平滑切换）
                          Expanded(
                            child: Container(
                              color: p.bg,
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 190),
                                switchInCurve: Curves.easeOutCubic,
                                switchOutCurve: Curves.easeInCubic,
                                transitionBuilder: (child, anim) {
                                  final slide = Tween<Offset>(
                                    begin: const Offset(0.008, 0),
                                    end: Offset.zero,
                                  ).animate(anim);
                                  return FadeTransition(
                                    opacity: anim,
                                    child: SlideTransition(
                                      position: slide,
                                      child: child,
                                    ),
                                  );
                                },
                                child: KeyedSubtree(
                                  key: ValueKey(activeTab?.id ?? 'empty'),
                                  child: activeTab == null
                                      ? _buildEmptyWorkspace(p)
                                      : _buildTabBody(activeTab),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // 4. 底部常驻输出终端面板（默认收起，可拖拽展开 + 统一 stdin/回车/强杀工具栏）
              _buildBottomOutputPanel(context, pm3, p),

              // 5. 最底部单行状态栏 (24px)
              Container(
                height: 24,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: p.panelRaised,
                  border: Border(top: BorderSide(color: p.border, width: 1)),
                ),
                child: Row(
                  children: [
                    StatusDot(color: statusColor, size: 7),
                    const SizedBox(width: 6),
                    Text(
                      statusText,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: pm3.isConnected ? p.success : p.textMuted,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Container(width: 1, height: 12, color: p.border),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Text(
                        pm3.isBusy
                            ? pm3.busyMessage
                            : '固件: ${pm3.firmwareVersion ?? (pm3.isConnected ? "检测中..." : "—")}',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: kMonoFont,
                          fontFamilyFallback: kMonoFontFallback,
                          fontSize: 11.5,
                          color: pm3.isBusy ? p.amber : p.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '密钥: ${pm3.keys.length}  |  快照: ${pm3.dumpSnapshots.length}  |  命令库: ${pm3.commandCatalog.length}  |  ${Pm3Provider.appVersion}',
                      style: TextStyle(
                        fontFamily: kMonoFont,
                        fontFamilyFallback: kMonoFontFallback,
                        fontSize: 11.5,
                        color: p.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // 右下角 Toast 提示
          if (pm3.activeToast != null)
            Positioned(
              right: 16,
              bottom: (pm3.bottomPanelOpen ? pm3.bottomPanelHeight : 0) + 64,
              child: _BottomToastBanner(
                toast: pm3.activeToast!,
                onDismiss: pm3.dismissToast,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSidePanelContent(
    BuildContext context,
    Pm3Provider pm3,
    AppPalette p,
    WorkbenchTab? activeTab,
  ) {
    final idx = pm3.activeActivityIndex;
    if (idx == 0) {
      return CommandTreeSidebar(
        activeCommand: activeTab?.commandSpec?.fullCommand,
        onSelectCommand: _openCommandTab,
      );
    }

    // 其余模块侧边栏：设备连接 + 模块概览/快捷导航
    return ListView(
      padding: const EdgeInsets.all(8),
      children: [
        const ConnectionCard(),
        const SizedBox(height: 8),
        if (idx == 1) ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: p.panel,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '当前卡片摘要',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                _SideKv('UID', pm3.card.hasUid ? pm3.card.uid : '未识别', p),
                _SideKv('类型', pm3.card.type.label, p),
                _SideKv(
                  '已解锁',
                  '${pm3.card.verifiedSectorCount} / ${pm3.card.sectors.length} 扇区',
                  p,
                ),
              ],
            ),
          ),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: p.panel,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _activities.firstWhere((a) => a.index == idx).label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '所有命令输出与交互已统一汇总到底部「输出终端」面板。',
                  style: TextStyle(fontSize: 11.5, color: p.textMuted),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () => _openModuleTab(idx),
                  child: const Text('打开工作区标签'),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _SideKv(String k, String v, AppPalette p) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          SizedBox(
            width: 52,
            child: Text(
              k,
              style: TextStyle(fontSize: 11.5, color: p.textMuted),
            ),
          ),
          Expanded(
            child: Text(
              v,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: kMonoFont,
                fontFamilyFallback: kMonoFontFallback,
                fontSize: 11.5,
                color: p.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabBody(WorkbenchTab tab) {
    if (tab.commandSpec != null) {
      return CommandDetailTabView(spec: tab.commandSpec!);
    }
    switch (tab.moduleIndex) {
      case 1:
        return const WorkbenchPage();
      case 2:
        return const LfWorkbenchPage();
      case 3:
        return const HfWorkbenchPage();
      case 4:
        return const PipelinePage();
      case 5:
        return const DiffPage();
      case 6:
        return const KeyManagerPage();
      case 7:
        return const LogsPage();
      case 8:
        return const SettingsPage();
      default:
        return const WorkbenchPage();
    }
  }

  Widget _buildEmptyWorkspace(AppPalette p) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SvgPicture.asset(
            'assets/icon/app_icon.svg',
            width: 44,
            height: 44,
          ),
          const SizedBox(height: 12),
          Text(
            '从左侧活动栏或命令目录选择模块打开标签页',
            style: TextStyle(fontSize: 13, color: p.textMuted),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: () => _openModuleTab(1),
                icon: const Icon(LucideIcons.creditCard, size: 15),
                label: const Text('打开 Mifare 工作台'),
              ),
              OutlinedButton.icon(
                onPressed: () {
                  context.read<Pm3Provider>().setActiveActivityIndex(0);
                  context.read<Pm3Provider>().setSidePanelOpen(true);
                },
                icon: const Icon(LucideIcons.terminal, size: 15),
                label: const Text('浏览命令目录'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBottomOutputPanel(
    BuildContext context,
    Pm3Provider pm3,
    AppPalette p,
  ) {
    final canInteract = pm3.isBusy && pm3.isConnected;
    return Container(
      decoration: BoxDecoration(
        color: p.panel,
        border: Border(top: BorderSide(color: p.border, width: 1)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部拖拽调高条 + 工具栏
          MouseRegion(
            cursor: pm3.bottomPanelOpen
                ? SystemMouseCursors.resizeRow
                : SystemMouseCursors.basic,
            child: GestureDetector(
              onVerticalDragUpdate: pm3.bottomPanelOpen
                  ? (d) => pm3.setBottomPanelHeight(
                        pm3.bottomPanelHeight - d.delta.dy,
                      )
                  : null,
              onVerticalDragEnd: pm3.bottomPanelOpen
                  ? (_) => pm3.setBottomPanelHeight(
                        pm3.bottomPanelHeight,
                        persist: true,
                      )
                  : null,
              child: Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: pm3.bottomPanelOpen ? p.border : Colors.transparent,
                      width: 1,
                    ),
                  ),
                ),
                child: Row(
                  children: [
                    InkWell(
                      onTap: () => pm3.setBottomPanelOpen(!pm3.bottomPanelOpen),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.terminal,
                            size: 14,
                            color: pm3.isBusy ? p.amber : p.textPrimary,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '输出终端 (${pm3.terminalLines.length})',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (pm3.isBusy) ...[
                      const SizedBox(width: 10),
                      LedSquare(color: p.amber, size: 7),
                      const SizedBox(width: 6),
                      Text(
                        '进程运行中',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: p.amber,
                        ),
                      ),
                    ],
                    const SizedBox(width: 12),
                    // 统一进程交互控件（输入框 + 发送 + 发送回车 + 强制终止）
                    Expanded(
                      child: SizedBox(
                        height: 26,
                        child: TextField(
                          controller: _stdinCtrl,
                          enabled: canInteract,
                          onSubmitted: canInteract ? (_) => _sendStdin() : null,
                          style: TextStyle(
                            fontFamily: kMonoFont,
                            fontFamilyFallback: kMonoFontFallback,
                            fontSize: 12,
                          ),
                          decoration: InputDecoration(
                            isDense: true,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            hintText: canInteract
                                ? '向运行中的 proxmark3.exe 发送 stdin 输入...'
                                : '命令执行时可在此向进程发送 stdin 输入',
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 26),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: canInteract ? _sendStdin : null,
                      child: const Text('发送', style: TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 26),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                      ),
                      onPressed: canInteract ? () => pm3.sendStdinEnter() : null,
                      icon: const Icon(LucideIcons.cornerDownLeft, size: 13),
                      label: const Text('发送回车', style: TextStyle(fontSize: 12)),
                    ),
                    const SizedBox(width: 6),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 26),
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        side: BorderSide(
                          color: canInteract ? p.error : p.border,
                        ),
                      ),
                      onPressed: canInteract
                          ? () => pm3.forceTerminateProcess()
                          : null,
                      icon: Icon(
                        LucideIcons.square,
                        size: 12,
                        color: canInteract ? p.error : p.textMuted,
                      ),
                      label: Text(
                        '强制终止',
                        style: TextStyle(
                          fontSize: 12,
                          color: canInteract ? p.error : p.textMuted,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: '清空输出',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 26,
                        minHeight: 26,
                      ),
                      icon: Icon(
                        LucideIcons.eraser,
                        size: 14,
                        color: p.textMuted,
                      ),
                      onPressed: pm3.terminalLines.isEmpty
                          ? null
                          : () => pm3.clearTerminalLines(),
                    ),
                    IconButton(
                      tooltip: pm3.bottomPanelOpen ? '收起输出面板' : '展开输出面板',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(
                        minWidth: 26,
                        minHeight: 26,
                      ),
                      icon: Icon(
                        pm3.bottomPanelOpen
                            ? LucideIcons.chevronDown
                            : LucideIcons.chevronUp,
                        size: 15,
                        color: p.textMuted,
                      ),
                      onPressed: () =>
                          pm3.setBottomPanelOpen(!pm3.bottomPanelOpen),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 220),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              child: pm3.bottomPanelOpen
                  ? Container(
                      height: pm3.bottomPanelHeight,
                      color: p.bg,
                      padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (pm3.lastStructuredSummary.isNotEmpty) ...[
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              children: pm3.lastStructuredSummary.entries
                                  .take(8)
                                  .map(
                                (e) {
                                  return Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: p.panel,
                                      border: Border.all(color: p.border),
                                      borderRadius: BorderRadius.circular(3),
                                    ),
                                    child: Text(
                                      '${e.key}: ${e.value}',
                                      style: TextStyle(
                                        fontFamily: kMonoFont,
                                        fontFamilyFallback: kMonoFontFallback,
                                        fontSize: 11.5,
                                        color: p.success,
                                      ),
                                    ),
                                  );
                                },
                              ).toList(),
                            ),
                            const SizedBox(height: 6),
                          ],
                          Expanded(
                            child: pm3.terminalLines.isEmpty
                                ? Center(
                                    child: Text(
                                      '执行任意操作后，实时步骤、漏洞还原策略与终端流将显示在此处。',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: p.textMuted,
                                      ),
                                    ),
                                  )
                                : ListView.builder(
                                    controller: _termScrollCtrl,
                                    itemCount: pm3.terminalLines.length,
                                    itemBuilder: (ctx, i) {
                                      final line = pm3.terminalLines[i];
                                      final isDark =
                                          Theme.of(ctx).brightness ==
                                              Brightness.dark;
                                      final color = switch (line.kind) {
                                        TerminalLineKind.command => p.amber,
                                        TerminalLineKind.stderr => p.error,
                                        TerminalLineKind.system => isDark
                                            ? const Color(0xFF8EA0B5)
                                            : const Color(0xFF475569),
                                        TerminalLineKind.stdout => isDark
                                            ? const Color(0xFFC2C9D2)
                                            : const Color(0xFF1E293B),
                                      };
                                      return SelectableText(
                                        line.kind == TerminalLineKind.command
                                            ? 'pm3 > ${line.text}'
                                            : line.text,
                                        style: TextStyle(
                                          fontFamily: kMonoFont,
                                          fontFamilyFallback: kMonoFontFallback,
                                          fontSize: 12,
                                          height: 1.35,
                                          fontWeight: line.kind ==
                                                  TerminalLineKind.system
                                              ? FontWeight.w600
                                              : FontWeight.w400,
                                          color: color,
                                        ),
                                      );
                                    },
                                  ),
                          ),
                        ],
                      ),
                    )
                  : const SizedBox.shrink(),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final bool active;
  final VoidCallback onTap;

  const _ActivityIconButton({
    required this.icon,
    required this.tooltip,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        child: Container(
          width: 48,
          height: 44,
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(
                color: active ? p.amber : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 20,
            color: active ? p.textPrimary : p.textMuted,
          ),
        ),
      ),
    );
  }
}

class _BottomToastBanner extends StatelessWidget {
  final ToastMessage toast;
  final VoidCallback onDismiss;

  const _BottomToastBanner({
    required this.toast,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final accent = toast.isError ? p.error : p.success;
    return Material(
      color: Colors.transparent,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 420),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: p.panelRaised,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: accent, width: 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            StatusDot(color: accent, size: 7),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                toast.text,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  color: p.textPrimary,
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: onDismiss,
              child: Icon(LucideIcons.x, size: 15, color: p.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// 标签页开合过渡容器：打开时从右侧展开淡入，关闭时向左侧收缩淡出 (180ms)
class _AnimatedWorkbenchTab extends StatefulWidget {
  final bool animateIn;
  final bool closing;
  final VoidCallback onClosed;
  final Widget child;

  const _AnimatedWorkbenchTab({
    super.key,
    required this.animateIn,
    required this.closing,
    required this.onClosed,
    required this.child,
  });

  @override
  State<_AnimatedWorkbenchTab> createState() => _AnimatedWorkbenchTabState();
}

class _AnimatedWorkbenchTabState extends State<_AnimatedWorkbenchTab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 220),
      value: widget.animateIn ? 0.0 : 1.0,
    );
    _curved = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    if (widget.animateIn) {
      _ctrl.forward();
    }
  }

  @override
  void didUpdateWidget(covariant _AnimatedWorkbenchTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.closing && !oldWidget.closing) {
      _ctrl.reverse().then((_) {
        if (mounted) {
          widget.onClosed();
        }
      });
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizeTransition(
      axis: Axis.horizontal,
      axisAlignment: -1.0,
      sizeFactor: _curved,
      child: FadeTransition(
        opacity: _curved,
        child: widget.child,
      ),
    );
  }
}

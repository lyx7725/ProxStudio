import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../models/pm3_command_spec.dart';
import '../../providers/pm3_provider.dart';
import '../../services/pm3_command_guides.dart';
import '../../theme/app_theme.dart';
import '../widgets/panel_card.dart';

/// VS Code 侧边面板：官方命令分类目录树
/// - 搜索关键字高亮（命令名 + 中文说明）
/// - 滚动时分类标题吸顶（SliverMainAxisGroup + SliverPersistentHeader）
/// - 置顶常驻“已收藏与最近执行”小节
/// - 支持键盘上下键切换命令、回车直接打开/执行
class CommandTreeSidebar extends StatefulWidget {
  final String? activeCommand;
  final ValueChanged<Pm3CommandSpec> onSelectCommand;

  const CommandTreeSidebar({
    super.key,
    required this.activeCommand,
    required this.onSelectCommand,
  });

  @override
  State<CommandTreeSidebar> createState() => _CommandTreeSidebarState();
}

class _CommandTreeSidebarState extends State<CommandTreeSidebar> {
  final _searchCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  final _searchFocus = FocusNode();
  String _selectedTopGroup = 'hf';
  int _kbdIndex = -1;
  final Set<String> _collapsedCategories = {};

  @override
  void dispose() {
    _searchCtrl.dispose();
    _scrollCtrl.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  Pm3CommandSpec? _matchCatalogSpec(
    List<Pm3CommandSpec> catalog,
    String rawCmd,
  ) {
    final lower = rawCmd.trim().toLowerCase();
    for (final c in catalog) {
      if (lower == c.fullCommand.toLowerCase() ||
          lower.startsWith('${c.fullCommand.toLowerCase()} ')) {
        return c;
      }
    }
    return null;
  }

  void _handleKeyNav(
    KeyEvent event,
    List<Pm3CommandSpec> flatSpecs,
    Pm3Provider pm3,
  ) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return;
    if (flatSpecs.isEmpty) return;

    if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() {
        _kbdIndex = (_kbdIndex + 1).clamp(0, flatSpecs.length - 1);
      });
      widget.onSelectCommand(flatSpecs[_kbdIndex]);
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(() {
        _kbdIndex = _kbdIndex <= 0 ? 0 : _kbdIndex - 1;
      });
      widget.onSelectCommand(flatSpecs[_kbdIndex]);
    } else if (event.logicalKey == LogicalKeyboardKey.enter &&
        _kbdIndex >= 0 &&
        _kbdIndex < flatSpecs.length) {
      final spec = flatSpecs[_kbdIndex];
      widget.onSelectCommand(spec);
      if (pm3.isConnected && !pm3.isBusy && spec.options.isEmpty) {
        pm3.setBottomPanelOpen(true);
        pm3.executeCommandWithResult(
          spec.fullCommand,
          category: '命令中心',
          actionName: spec.fullCommand,
          timeout: const Duration(minutes: 10),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final pm3 = context.watch<Pm3Provider>();
    final p = AppPalette.of(context);
    final catalog = pm3.commandCatalog;
    final query = _searchCtrl.text.trim().toLowerCase();

    final topGroups = <String>{
      for (final c in catalog) c.topGroup,
    }.toList()
      ..sort();

    if (topGroups.isNotEmpty && !topGroups.contains(_selectedTopGroup)) {
      _selectedTopGroup = topGroups.first;
    }

    final filteredCmds = query.isNotEmpty
        ? catalog.where((c) {
            final zh = Pm3CommandGuides.summaryFor(c.fullCommand, '');
            return c.fullCommand.toLowerCase().contains(query) ||
                c.description.toLowerCase().contains(query) ||
                zh.toLowerCase().contains(query);
          }).toList()
        : catalog.where((c) => c.topGroup == _selectedTopGroup).toList();

    final Map<String, List<Pm3CommandSpec>> grouped = {};
    for (final c in filteredCmds) {
      grouped.putIfAbsent(c.categoryPath, () => []).add(c);
    }
    final sortedCategories = grouped.keys.toList()..sort();

    // 收藏与最近执行命令（常驻置顶小节）
    final favSpecs = <Pm3CommandSpec>[];
    for (final name in pm3.favoriteCommands) {
      final found = _matchCatalogSpec(catalog, name);
      if (found != null) favSpecs.add(found);
    }
    final recentSpecs = <Pm3CommandSpec>[];
    for (final hist in pm3.commandHistory.reversed) {
      final found = _matchCatalogSpec(catalog, hist);
      if (found != null &&
          !favSpecs.any((e) => e.fullCommand == found.fullCommand) &&
          !recentSpecs.any((e) => e.fullCommand == found.fullCommand)) {
        recentSpecs.add(found);
        if (recentSpecs.length >= 5) break;
      }
    }
    final pinnedSpecs = [...favSpecs, ...recentSpecs];

    // 扁平化可见列表以支持键盘上下键切换
    final flatVisible = <Pm3CommandSpec>[
      if (query.isEmpty) ...pinnedSpecs,
      for (final cat in sortedCategories)
        if (!_collapsedCategories.contains(cat) || query.isNotEmpty)
          ...grouped[cat]!,
    ];

    return KeyboardListener(
      focusNode: FocusNode(skipTraversal: true),
      onKeyEvent: (e) => _handleKeyNav(e, flatVisible, pm3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _searchCtrl,
                  focusNode: _searchFocus,
                  onChanged: (_) => setState(() => _kbdIndex = 0),
                  style: const TextStyle(fontSize: 12.5),
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    hintText: '搜索命令或说明 (↑↓ 切换 / Enter 打开)...',
                    prefixIcon: const Icon(LucideIcons.search, size: 15),
                    suffixIcon: _searchCtrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(LucideIcons.x, size: 14),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _kbdIndex = -1);
                            },
                          )
                        : null,
                  ),
                ),
                if (query.isEmpty && topGroups.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: topGroups.map((g) {
                      final active = g == _selectedTopGroup;
                      return GestureDetector(
                        onTap: () => setState(() {
                          _selectedTopGroup = g;
                          _kbdIndex = -1;
                        }),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: active ? p.amberBg : p.bg,
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(
                              color: active ? p.amber : p.border,
                            ),
                          ),
                          child: Text(
                            g.toUpperCase(),
                            style: TextStyle(
                              fontFamily: kMonoFont,
                              fontFamilyFallback: kMonoFontFallback,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: active ? p.amber : p.textMuted,
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
          Divider(height: 1, color: p.border),
          Expanded(
            child: pm3.isLoadingCatalog && catalog.isEmpty
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
                : CustomScrollView(
                    controller: _scrollCtrl,
                    slivers: [
                      // 置顶常驻小节：收藏 + 最近执行
                      if (query.isEmpty && pinnedSpecs.isNotEmpty)
                        SliverMainAxisGroup(
                          slivers: [
                            SliverPersistentHeader(
                              pinned: true,
                              delegate: _StickyCategoryHeaderDelegate(
                                title: '收藏与最近执行 (${pinnedSpecs.length})',
                                bg: p.panelRaised,
                                borderColor: p.border,
                                textColor: p.amber,
                                collapsed: false,
                                onToggle: null,
                              ),
                            ),
                            SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (ctx, i) {
                                  final c = pinnedSpecs[i];
                                  final isFav = pm3.favoriteCommands
                                      .contains(c.fullCommand);
                                  return _CmdTreeItem(
                                    spec: c,
                                    query: '',
                                    badgeLabel: isFav ? '收藏' : '最近',
                                    selected:
                                        widget.activeCommand == c.fullCommand,
                                    onTap: () => widget.onSelectCommand(c),
                                  );
                                },
                                childCount: pinnedSpecs.length,
                              ),
                            ),
                          ],
                        ),

                      // 吸顶分类列表
                      for (final cat in sortedCategories)
                        SliverMainAxisGroup(
                          slivers: [
                            SliverPersistentHeader(
                              pinned: true,
                              delegate: _StickyCategoryHeaderDelegate(
                                title: '$cat (${grouped[cat]!.length})',
                                bg: p.panel,
                                borderColor: p.border,
                                textColor: p.textPrimary,
                                collapsed: query.isEmpty &&
                                    _collapsedCategories.contains(cat),
                                onToggle: query.isNotEmpty
                                    ? null
                                    : () => setState(() {
                                          if (_collapsedCategories
                                              .contains(cat)) {
                                            _collapsedCategories.remove(cat);
                                          } else {
                                            _collapsedCategories.add(cat);
                                          }
                                        }),
                              ),
                            ),
                            if (query.isNotEmpty ||
                                !_collapsedCategories.contains(cat))
                              SliverList(
                                delegate: SliverChildBuilderDelegate(
                                  (ctx, i) {
                                    final c = grouped[cat]![i];
                                    return _CmdTreeItem(
                                      spec: c,
                                      query: query,
                                      selected: widget.activeCommand ==
                                          c.fullCommand,
                                      onTap: () => widget.onSelectCommand(c),
                                    );
                                  },
                                  childCount: grouped[cat]!.length,
                                ),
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

class _StickyCategoryHeaderDelegate extends SliverPersistentHeaderDelegate {
  final String title;
  final Color bg;
  final Color borderColor;
  final Color textColor;
  final bool collapsed;
  final VoidCallback? onToggle;

  const _StickyCategoryHeaderDelegate({
    required this.title,
    required this.bg,
    required this.borderColor,
    required this.textColor,
    required this.collapsed,
    required this.onToggle,
  });

  @override
  double get minExtent => 28;

  @override
  double get maxExtent => 28;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return GestureDetector(
      onTap: onToggle,
      child: Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: bg,
          border: Border(
            bottom: BorderSide(color: borderColor, width: 1),
          ),
        ),
        child: Row(
          children: [
            if (onToggle != null) ...[
              Icon(
                collapsed ? LucideIcons.chevronRight : LucideIcons.chevronDown,
                size: 13,
                color: textColor.withValues(alpha: 0.7),
              ),
              const SizedBox(width: 4),
            ],
            Expanded(
              child: Text(
                title,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: kMonoFont,
                  fontFamilyFallback: kMonoFontFallback,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: textColor,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _StickyCategoryHeaderDelegate old) {
    return old.title != title ||
        old.collapsed != collapsed ||
        old.bg != bg ||
        old.textColor != textColor;
  }
}

class _CmdTreeItem extends StatelessWidget {
  final Pm3CommandSpec spec;
  final String query;
  final String? badgeLabel;
  final bool selected;
  final VoidCallback onTap;

  const _CmdTreeItem({
    required this.spec,
    required this.query,
    this.badgeLabel,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final hasGuide = Pm3CommandGuides.find(spec.fullCommand) != null;
    final summary =
        Pm3CommandGuides.summaryFor(spec.fullCommand, spec.description);

    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected ? p.hover : Colors.transparent,
          border: Border(
            left: BorderSide(
              color: selected ? p.amber : Colors.transparent,
              width: 2,
            ),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: _HighlightedText(
                    text: spec.fullCommand,
                    query: query,
                    maxLines: 1,
                    baseStyle: TextStyle(
                      fontFamily: kMonoFont,
                      fontFamilyFallback: kMonoFontFallback,
                      fontSize: 12,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? p.amber : p.textPrimary,
                    ),
                    highlightStyle: TextStyle(
                      fontFamily: kMonoFont,
                      fontFamilyFallback: kMonoFontFallback,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: p.amber,
                      backgroundColor: p.amberBg,
                    ),
                  ),
                ),
                if (badgeLabel != null)
                  Container(
                    margin: const EdgeInsets.only(left: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: p.amberBg,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Text(
                      badgeLabel!,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: p.amber,
                      ),
                    ),
                  )
                else if (hasGuide)
                  Container(
                    margin: const EdgeInsets.only(left: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: p.successBg,
                      borderRadius: BorderRadius.circular(2),
                    ),
                    child: Text(
                      '详',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: p.success,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            _HighlightedText(
              text: summary,
              query: query,
              maxLines: 2,
              baseStyle: TextStyle(
                fontSize: 11.5,
                height: 1.3,
                color: p.textMuted,
              ),
              highlightStyle: TextStyle(
                fontSize: 11.5,
                height: 1.3,
                fontWeight: FontWeight.w700,
                color: p.amber,
                backgroundColor: p.amberBg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HighlightedText extends StatelessWidget {
  final String text;
  final String query;
  final int maxLines;
  final TextStyle baseStyle;
  final TextStyle highlightStyle;

  const _HighlightedText({
    required this.text,
    required this.query,
    required this.maxLines,
    required this.baseStyle,
    required this.highlightStyle,
  });

  @override
  Widget build(BuildContext context) {
    if (query.isEmpty) {
      return Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }

    final lowerText = text.toLowerCase();
    final lowerQuery = query.toLowerCase();
    final spans = <TextSpan>[];
    int start = 0;

    while (true) {
      final idx = lowerText.indexOf(lowerQuery, start);
      if (idx < 0) {
        if (start < text.length) {
          spans.add(TextSpan(text: text.substring(start), style: baseStyle));
        }
        break;
      }
      if (idx > start) {
        spans.add(TextSpan(text: text.substring(start, idx), style: baseStyle));
      }
      spans.add(
        TextSpan(
          text: text.substring(idx, idx + query.length),
          style: highlightStyle,
        ),
      );
      start = idx + query.length;
    }

    return RichText(
      maxLines: maxLines,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(children: spans),
    );
  }
}

/// 主工作区标签页内容：单个命令的中文说明 + 参数表单 + 执行按钮（输出统一进入底部输出面板）
class CommandDetailTabView extends StatefulWidget {
  final Pm3CommandSpec spec;

  const CommandDetailTabView({super.key, required this.spec});

  @override
  State<CommandDetailTabView> createState() => _CommandDetailTabViewState();
}

class _CommandDetailTabViewState extends State<CommandDetailTabView> {
  final Map<int, TextEditingController> _textCtrls = {};
  final Map<int, bool> _boolValues = {};

  @override
  void initState() {
    super.initState();
    _initFields();
  }

  @override
  void didUpdateWidget(covariant CommandDetailTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.spec.fullCommand != widget.spec.fullCommand) {
      _disposeFields();
      _initFields();
    }
  }

  void _initFields() {
    for (int i = 0; i < widget.spec.options.length; i++) {
      final opt = widget.spec.options[i];
      if (opt.isBooleanFlag) {
        _boolValues[i] = false;
      } else {
        _textCtrls[i] = TextEditingController();
      }
    }
  }

  void _disposeFields() {
    for (final c in _textCtrls.values) {
      c.dispose();
    }
    _textCtrls.clear();
    _boolValues.clear();
  }

  @override
  void dispose() {
    _disposeFields();
    super.dispose();
  }

  String _buildCommandLine() {
    final List<String> args = [widget.spec.fullCommand];
    for (int i = 0; i < widget.spec.options.length; i++) {
      final opt = widget.spec.options[i];
      final arg = opt.buildArg(_textCtrls[i]?.text, _boolValues[i] ?? false);
      if (arg != null && arg.isNotEmpty) {
        args.add(arg);
      }
    }
    return args.join(' ');
  }

  Future<void> _executeCurrent() async {
    final line = _buildCommandLine();
    if (line.isEmpty) return;
    final pm3 = context.read<Pm3Provider>();
    pm3.setBottomPanelOpen(true);
    await pm3.executeCommandWithResult(
      line,
      category: '命令中心',
      actionName: widget.spec.fullCommand,
      timeout: const Duration(minutes: 10),
    );
  }

  @override
  Widget build(BuildContext context) {
    final pm3 = context.watch<Pm3Provider>();
    final p = AppPalette.of(context);
    final spec = widget.spec;
    final guide = Pm3CommandGuides.find(spec.fullCommand);
    final isFav = pm3.favoriteCommands.contains(spec.fullCommand);

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                spec.fullCommand,
                style: TextStyle(
                  fontFamily: kMonoFont,
                  fontFamilyFallback: kMonoFontFallback,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: p.textPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: guide != null ? p.successBg : p.panelRaised,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: guide != null
                        ? p.success.withValues(alpha: 0.4)
                        : p.border,
                  ),
                ),
                child: Text(
                  guide != null ? '详细文档' : '中文简述',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: guide != null ? p.success : p.textMuted,
                  ),
                ),
              ),
              const Spacer(),
              OutlinedButton.icon(
                onPressed: () => pm3.toggleFavoriteCommand(spec.fullCommand),
                icon: Icon(
                  LucideIcons.star,
                  size: 16,
                  color: isFav ? p.amber : p.textMuted,
                ),
                label: Text(isFav ? '已收藏' : '收藏'),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: pm3.isBusy ? null : _executeCurrent,
                icon: const Icon(LucideIcons.play, size: 16),
                label: const Text('执行命令'),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 中文技术说明区块（提示性小字使用官方黄色）
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: p.panel,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: p.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  guide?.summary ??
                      Pm3CommandGuides.summaryFor(
                        spec.fullCommand,
                        spec.description,
                      ),
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: p.textPrimary,
                  ),
                ),
                if (guide != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    '使用场景：${guide.whenToUse}',
                    style: TextStyle(fontSize: 12.5, color: p.hintYellow),
                  ),
                  if (guide.riskWarning != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: p.errorBg,
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(
                          color: p.error.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            LucideIcons.triangleAlert,
                            size: 16,
                            color: p.error,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '风险提示：${guide.riskWarning!}',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w500,
                                color: p.error,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),

          // 实时命令预览条
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: p.panelRaised,
              borderRadius: BorderRadius.circular(4),
              border: Border.all(color: p.border),
            ),
            child: SelectableText(
              '命令预览：${_buildCommandLine()}',
              style: TextStyle(
                fontFamily: kMonoFont,
                fontFamilyFallback: kMonoFontFallback,
                fontSize: 13,
                color: p.amber,
              ),
            ),
          ),
          const SizedBox(height: 16),

          if (spec.options.isEmpty)
            Text(
              '该命令无需额外参数，可直接点击右上角“执行命令”（输出将显示在底部输出终端面板）。',
              style: TextStyle(fontSize: 13, color: p.textMuted),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: List.generate(
                spec.options.length,
                (i) => _buildOptionField(i, spec.options[i], p),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOptionField(
    int idx,
    Pm3CommandOption opt,
    AppPalette p,
  ) {
    if (opt.isBooleanFlag) {
      final val = _boolValues[idx] ?? false;
      return GestureDetector(
        onTap: () => setState(() => _boolValues[idx] = !val),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: val ? p.amberBg : p.panel,
            border: Border.all(color: val ? p.amber : p.border),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              LedSquare(color: val ? p.amber : p.unread, size: 7),
              const SizedBox(width: 8),
              Text(
                opt.displayName,
                style: TextStyle(
                  fontFamily: kMonoFont,
                  fontFamilyFallback: kMonoFontFallback,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: val ? p.amber : p.textPrimary,
                ),
              ),
              if (opt.description.isNotEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  opt.description,
                  style: TextStyle(fontSize: 12, color: p.textMuted),
                ),
              ],
            ],
          ),
        ),
      );
    }

    final formatHint = Pm3CommandGuides.formatHintForOption(opt);
    return SizedBox(
      width: 300,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          TextField(
            controller: _textCtrls[idx],
            onChanged: (_) => setState(() {}),
            style: TextStyle(
              fontFamily: kMonoFont,
              fontFamilyFallback: kMonoFontFallback,
              fontSize: 13,
            ),
            decoration: InputDecoration(
              isDense: true,
              labelText: opt.displayName,
              hintText: opt.description,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '格式提示：$formatHint',
            style: TextStyle(fontSize: 11.5, color: p.hintYellow),
          ),
          if (opt.enumChoices.isNotEmpty) ...[
            const SizedBox(height: 4),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: opt.enumChoices.map((choice) {
                return GestureDetector(
                  onTap: () {
                    _textCtrls[idx]?.text = choice;
                    setState(() {});
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: p.panelRaised,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: p.border),
                    ),
                    child: Text(
                      choice,
                      style: TextStyle(
                        fontFamily: kMonoFont,
                        fontFamilyFallback: kMonoFontFallback,
                        fontSize: 11,
                        color: p.amber,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }
}

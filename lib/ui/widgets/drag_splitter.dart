import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// 通用可拖拽分栏分隔条（支持左右列宽 / 上下高度调整，统一悬停高亮与双击重置手感）
class DragSplitter extends StatefulWidget {
  final Axis axis; // Axis.vertical = 左右分栏竖条；Axis.horizontal = 上下分栏横条
  final ValueChanged<double> onDragDelta;
  final VoidCallback onDragEnd;
  final VoidCallback? onDoubleTap;

  const DragSplitter.vertical({
    super.key,
    required this.onDragDelta,
    required this.onDragEnd,
    this.onDoubleTap,
  }) : axis = Axis.vertical;

  const DragSplitter.horizontal({
    super.key,
    required this.onDragDelta,
    required this.onDragEnd,
    this.onDoubleTap,
  }) : axis = Axis.horizontal;

  @override
  State<DragSplitter> createState() => _DragSplitterState();
}

class _DragSplitterState extends State<DragSplitter> {
  bool _hovering = false;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final isVertical = widget.axis == Axis.vertical;
    final active = _hovering || _dragging;

    return MouseRegion(
      cursor: isVertical
          ? SystemMouseCursors.resizeColumn
          : SystemMouseCursors.resizeRow,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragStart: isVertical
            ? (_) => setState(() => _dragging = true)
            : null,
        onHorizontalDragUpdate: isVertical
            ? (d) => widget.onDragDelta(d.delta.dx)
            : null,
        onHorizontalDragEnd: isVertical
            ? (_) {
                setState(() => _dragging = false);
                widget.onDragEnd();
              }
            : null,
        onVerticalDragStart: !isVertical
            ? (_) => setState(() => _dragging = true)
            : null,
        onVerticalDragUpdate: !isVertical
            ? (d) => widget.onDragDelta(d.delta.dy)
            : null,
        onVerticalDragEnd: !isVertical
            ? (_) {
                setState(() => _dragging = false);
                widget.onDragEnd();
              }
            : null,
        onDoubleTap: widget.onDoubleTap,
        child: SizedBox(
          width: isVertical ? 14 : double.infinity,
          height: isVertical ? double.infinity : 14,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
              width: isVertical ? (active ? 4 : 2) : (active ? 72 : 44),
              height: isVertical ? (active ? 72 : 44) : (active ? 4 : 2),
              decoration: BoxDecoration(
                color: active ? p.amber : p.borderStrong,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

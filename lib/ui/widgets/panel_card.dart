import 'package:flutter/material.dart';

import '../../theme/app_theme.dart';

/// VS Code 风格扁平区块容器：纯平面色块 + 1px 分隔线，无阴影与渐变
class PanelCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final String? title;
  final Widget? trailing;
  final bool expandChild;
  final bool showGrid;
  final Color? borderOverride;

  const PanelCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(12),
    this.title,
    this.trailing,
    this.expandChild = false,
    this.showGrid = false,
    this.borderOverride,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final borderColor = borderOverride ?? p.border;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: expandChild ? MainAxisSize.max : MainAxisSize.min,
      children: [
        if (title != null || trailing != null) ...[
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (title != null)
                Text(
                  title!,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    height: 1.25,
                    color: p.textPrimary,
                  ),
                ),
              const Spacer(),
              ?trailing,
            ],
          ),
          const SizedBox(height: 8),
        ],
        if (expandChild) Expanded(child: child) else child,
      ],
    );

    return Container(
      decoration: BoxDecoration(
        color: p.panel,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: borderColor, width: 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: showGrid
            ? CustomPaint(
                painter: _OscilloscopeGridPainter(color: p.gridLine),
                child: Padding(padding: padding, child: content),
              )
            : Padding(padding: padding, child: content),
      ),
    );
  }
}

class _OscilloscopeGridPainter extends CustomPainter {
  final Color color;
  const _OscilloscopeGridPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    const step = 28.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _OscilloscopeGridPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// 状态指示方块
class LedSquare extends StatelessWidget {
  final Color color;
  final double size;
  const LedSquare({super.key, required this.color, this.size = 7});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

/// 状态指示圆点
class StatusDot extends StatelessWidget {
  final Color color;
  final double size;
  const StatusDot({super.key, required this.color, this.size = 8});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
      ),
    );
  }
}

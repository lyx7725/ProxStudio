import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// App 侧边栏左上角 Logo：直接渲染与 exe 图标同源的定稿 SVG
class Pm3BrandMark extends StatelessWidget {
  final double size;

  const Pm3BrandMark({
    super.key,
    this.size = 24,
  });

  @override
  Widget build(BuildContext context) {
    return SvgPicture.asset(
      'assets/icon/app_icon.svg',
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }
}

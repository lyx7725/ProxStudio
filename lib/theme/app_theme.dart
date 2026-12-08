import 'package:flutter/material.dart';

/// 可选界面字体（系统已安装则直接生效，未安装时自动平滑回退到微软雅黑）
enum UiFontChoice {
  systemDefault(
    '系统默认（微软雅黑）',
    'Segoe UI Variable',
    ['Microsoft YaHei UI', 'Microsoft YaHei'],
  ),
  notoSansSc(
    '思源黑体（Noto Sans SC）',
    'Noto Sans SC',
    ['Source Han Sans SC', 'Microsoft YaHei UI'],
  ),
  dengXian(
    '等线（DengXian）',
    'DengXian',
    ['Microsoft YaHei UI', 'Microsoft YaHei'],
  );

  final String label;
  final String primaryFamily;
  final List<String> fallbackFamilies;

  const UiFontChoice(this.label, this.primaryFamily, this.fallbackFamilies);
}

const String kUiFont = 'Segoe UI Variable';
const List<String> kUiFontFallback = ['Microsoft YaHei UI', 'Microsoft YaHei'];

const String kMonoFont = 'Cascadia Code';
const List<String> kMonoFontFallback = [
  'Cascadia Mono',
  'Consolas',
  'Microsoft YaHei UI',
];

/// 3 层表面阶梯与材质 Token（Tier 0 画布 / Tier 1 主卡片微渐变 / Tier 2 嵌套浮层 / Tier 3 悬停高亮）
class AppPalette {
  final Color bg;
  final Color panel;
  final Color panelGradientEnd;
  final Color panelRaised;
  final Color hover;
  final Color specularHighlight;
  final Color border;
  final Color borderStrong;
  final Color gridLine;
  final Color amber;
  final Color amberBg;
  final Color hintYellow;
  final Color deviceMagenta;
  final Color success;
  final Color successBg;
  final Color error;
  final Color errorBg;
  final Color textPrimary;
  final Color textMuted;
  final Color unread;
  final Color unreadBg;
  final List<BoxShadow> cardShadows;

  const AppPalette({
    required this.bg,
    required this.panel,
    required this.panelGradientEnd,
    required this.panelRaised,
    required this.hover,
    required this.specularHighlight,
    required this.border,
    required this.borderStrong,
    required this.gridLine,
    required this.amber,
    required this.amberBg,
    required this.hintYellow,
    required this.deviceMagenta,
    required this.success,
    required this.successBg,
    required this.error,
    required this.errorBg,
    required this.textPrimary,
    required this.textMuted,
    required this.unread,
    required this.unreadBg,
    required this.cardShadows,
  });

  static const AppPalette dark = AppPalette(
    bg: Color(0xFF090B0E),
    panel: Color(0xFF14181F),
    panelGradientEnd: Color(0xFF101318),
    panelRaised: Color(0xFF1B2029),
    hover: Color(0xFF222833),
    specularHighlight: Color(0x0EFFFFFF),
    border: Color(0x16FFFFFF),
    borderStrong: Color(0x28FFFFFF),
    gridLine: Color(0x08FFFFFF),
    amber: Color(0xFF4F93B8),
    amberBg: Color(0x184F93B8),
    hintYellow: Color(0xFF9AA3B0),
    deviceMagenta: Color(0xFF8B94A3),
    success: Color(0xFF4F7D65),
    successBg: Color(0xFF141A17),
    error: Color(0xFFA85B5B),
    errorBg: Color(0xFF1C1516),
    textPrimary: Color(0xFFECE9E2),
    textMuted: Color(0xFF818894),
    unread: Color(0xFF545A63),
    unreadBg: Color(0xFF171B22),
    cardShadows: [
      BoxShadow(
        color: Color(0x47000000),
        blurRadius: 3,
        offset: Offset(0, 1),
      ),
      BoxShadow(
        color: Color(0x24000000),
        blurRadius: 20,
        offset: Offset(0, 8),
      ),
    ],
  );

  static const AppPalette light = AppPalette(
    bg: Color(0xFFF1F3F7),
    panel: Color(0xFFFFFFFF),
    panelGradientEnd: Color(0xFFF8FAFC),
    panelRaised: Color(0xFFE9EDF3),
    hover: Color(0xFFE1E6EE),
    specularHighlight: Color(0xE6FFFFFF),
    border: Color(0x17000000),
    borderStrong: Color(0x2B000000),
    gridLine: Color(0x08000000),
    amber: Color(0xFF2B6F8F),
    amberBg: Color(0x142B6F8F),
    hintYellow: Color(0xFF525A66),
    deviceMagenta: Color(0xFF5E6673),
    success: Color(0xFF33634B),
    successBg: Color(0xFFEBF2EE),
    error: Color(0xFF994242),
    errorBg: Color(0xFFF5ECEC),
    textPrimary: Color(0xFF16181D),
    textMuted: Color(0xFF636A75),
    unread: Color(0xFF8C939D),
    unreadBg: Color(0xFFF5F7FA),
    cardShadows: [
      BoxShadow(
        color: Color(0x12000000),
        blurRadius: 3,
        offset: Offset(0, 1),
      ),
      BoxShadow(
        color: Color(0x0E000000),
        blurRadius: 20,
        offset: Offset(0, 8),
      ),
    ],
  );

  factory AppPalette.of(BuildContext context) {
    return Theme.of(context).brightness == Brightness.dark ? dark : light;
  }
}

class AppTheme {
  static ThemeData light([UiFontChoice font = UiFontChoice.systemDefault]) =>
      _build(AppPalette.light, Brightness.light, font);

  static ThemeData dark([UiFontChoice font = UiFontChoice.systemDefault]) =>
      _build(AppPalette.dark, Brightness.dark, font);

  static ThemeData _build(
    AppPalette p,
    Brightness brightness,
    UiFontChoice font,
  ) {
    final family = font.primaryFamily;
    final fallback = font.fallbackFamilies;

    final scheme = ColorScheme(
      brightness: brightness,
      primary: p.amber,
      onPrimary: const Color(0xFF0A0C0E),
      secondary: p.textMuted,
      onSecondary: p.bg,
      error: p.error,
      onError: Colors.white,
      surface: p.panel,
      onSurface: p.textPrimary,
      onSurfaceVariant: p.textMuted,
      outline: p.borderStrong,
      outlineVariant: p.border,
    );

    final baseText = brightness == Brightness.dark
        ? Typography.material2021().white
        : Typography.material2021().black;

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: p.bg,
      fontFamily: family,
      fontFamilyFallback: fallback,
      textTheme: baseText
          .apply(
            fontFamily: family,
            fontFamilyFallback: fallback,
            bodyColor: p.textPrimary,
            displayColor: p.textPrimary,
          )
          .copyWith(
            titleLarge: TextStyle(
              fontFamily: family,
              fontFamilyFallback: fallback,
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: p.textPrimary,
            ),
            titleMedium: TextStyle(
              fontFamily: family,
              fontFamilyFallback: fallback,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: p.textPrimary,
            ),
            bodyMedium: TextStyle(
              fontFamily: family,
              fontFamilyFallback: fallback,
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: p.textPrimary,
            ),
            bodySmall: TextStyle(
              fontFamily: family,
              fontFamilyFallback: fallback,
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: p.textMuted,
            ),
          ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: brightness == Brightness.dark
              ? const Color(0xFF295875)
              : p.amber,
          foregroundColor: const Color(0xFFF2F5F8),
          disabledBackgroundColor: p.panelRaised,
          disabledForegroundColor: p.textMuted,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(5),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          textStyle: TextStyle(
            fontFamily: family,
            fontFamilyFallback: fallback,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: p.textPrimary,
          backgroundColor: Colors.transparent,
          side: BorderSide(color: p.borderStrong, width: 1),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(5),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 12),
          textStyle: TextStyle(
            fontFamily: family,
            fontFamilyFallback: fallback,
            fontSize: 14,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: p.amber,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(8),
          ),
          textStyle: TextStyle(
            fontFamily: family,
            fontFamilyFallback: fallback,
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: p.bg,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: p.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: p.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: BorderSide(color: p.amber, width: 1.2),
        ),
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        labelStyle: TextStyle(
          fontFamily: family,
          fontFamilyFallback: fallback,
          fontSize: 13,
          color: p.textMuted,
        ),
        hintStyle: TextStyle(
          fontFamily: family,
          fontFamilyFallback: fallback,
          fontSize: 13.5,
          color: p.textMuted.withValues(alpha: 0.7),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: p.border,
        thickness: 1,
        space: 1,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: p.panel,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: p.borderStrong),
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: p.panelRaised,
        elevation: 4,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: p.borderStrong),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: p.panelRaised,
        contentTextStyle: TextStyle(
          fontFamily: family,
          fontFamilyFallback: fallback,
          fontSize: 14,
          color: p.textPrimary,
        ),
      ),
    );
  }
}

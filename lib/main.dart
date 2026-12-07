import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'providers/pm3_provider.dart';
import 'services/window_state_service.dart';
import 'theme/app_theme.dart';
import 'ui/main_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  final pm3Provider = Pm3Provider();
  await pm3Provider.init();

  runApp(
    ChangeNotifierProvider.value(
      value: pm3Provider,
      child: const Pm3GuiApp(),
    ),
  );

  // 首帧显示后恢复窗口位置、大小和最大化状态，并同步标题栏主题
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await WindowStateService.instance.restore();
    WindowStateService.instance.startTracking();
    _syncTitleBar(pm3Provider.themeMode);
  });
}

void _syncTitleBar(ThemeMode mode) {
  final platformDark =
      WidgetsBinding.instance.platformDispatcher.platformBrightness ==
          Brightness.dark;
  final isDark = switch (mode) {
    ThemeMode.dark => true,
    ThemeMode.light => false,
    ThemeMode.system => platformDark,
  };
  WindowStateService.instance.syncTitleBarDark(isDark);
}

class Pm3GuiApp extends StatefulWidget {
  const Pm3GuiApp({super.key});

  @override
  State<Pm3GuiApp> createState() => _Pm3GuiAppState();
}

class _Pm3GuiAppState extends State<Pm3GuiApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(WindowStateService.instance.saveNow());
    WindowStateService.instance.dispose();
    super.dispose();
  }

  @override
  void didChangePlatformBrightness() {
    if (!mounted) return;
    final mode = context.read<Pm3Provider>().themeMode;
    _syncTitleBar(mode);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final pm3 = context.watch<Pm3Provider>();
    final themeMode = pm3.themeMode;
    final uiFont = pm3.uiFont;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncTitleBar(themeMode);
    });

    return MaterialApp(
      title: 'Proxmark3 GUI (Windows)',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(uiFont),
      darkTheme: AppTheme.dark(uiFont),
      themeMode: themeMode,
      home: const MainShell(),
    );
  }
}

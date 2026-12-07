import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:shared_preferences/shared_preferences.dart';

final class _Rect extends Struct {
  @Int32()
  external int left;
  @Int32()
  external int top;
  @Int32()
  external int right;
  @Int32()
  external int bottom;
}

final class _Point extends Struct {
  @Int32()
  external int x;
  @Int32()
  external int y;
}

final class _WindowPlacement extends Struct {
  @Uint32()
  external int length;
  @Uint32()
  external int flags;
  @Uint32()
  external int showCmd;

  external _Point ptMinPosition;
  external _Point ptMaxPosition;
  external _Rect rcNormalPosition;
}

typedef _EnumWindowsNative = Int32 Function(
  Pointer<NativeFunction<Int32 Function(IntPtr, IntPtr)>>,
  IntPtr,
);
typedef _EnumWindowsDart = int Function(
  Pointer<NativeFunction<Int32 Function(IntPtr, IntPtr)>>,
  int,
);
typedef _GetWindowThreadProcessIdNative = Uint32 Function(
  IntPtr,
  Pointer<Uint32>,
);
typedef _GetWindowThreadProcessIdDart = int Function(int, Pointer<Uint32>);
typedef _GetClassNameNative = Int32 Function(IntPtr, Pointer<Utf16>, Int32);
typedef _GetClassNameDart = int Function(int, Pointer<Utf16>, int);
typedef _GetWindowPlacementNative = Int32 Function(
  IntPtr,
  Pointer<_WindowPlacement>,
);
typedef _GetWindowPlacementDart = int Function(int, Pointer<_WindowPlacement>);
typedef _SetWindowPosNative = Int32 Function(
  IntPtr,
  IntPtr,
  Int32,
  Int32,
  Int32,
  Int32,
  Uint32,
);
typedef _SetWindowPosDart = int Function(int, int, int, int, int, int, int);
typedef _ShowWindowNative = Int32 Function(IntPtr, Int32);
typedef _ShowWindowDart = int Function(int, int);
typedef _MonitorFromRectNative = IntPtr Function(Pointer<_Rect>, Uint32);
typedef _MonitorFromRectDart = int Function(Pointer<_Rect>, int);
typedef _GetCurrentProcessIdNative = Uint32 Function();
typedef _GetCurrentProcessIdDart = int Function();
typedef _DwmSetWindowAttributeNative = Int32 Function(
  IntPtr hwnd,
  Uint32 dwAttribute,
  Pointer<Int32> pvAttribute,
  Uint32 cbAttribute,
);
typedef _DwmSetWindowAttributeDart = int Function(
  int hwnd,
  int dwAttribute,
  Pointer<Int32> pvAttribute,
  int cbAttribute,
);

const int _swpNoZOrder = 0x0004;
const int _swpNoActivate = 0x0010;
const int _monitorDefaultToNull = 0;
const int _swShowMaximized = 3;

DynamicLibrary? _user32Lib;
DynamicLibrary? _kernel32Lib;
DynamicLibrary? _dwmapiLib;

DynamicLibrary get _user32 => _user32Lib ??= DynamicLibrary.open('user32.dll');
DynamicLibrary get _kernel32 =>
    _kernel32Lib ??= DynamicLibrary.open('kernel32.dll');
DynamicLibrary get _dwmapi =>
    _dwmapiLib ??= DynamicLibrary.open('dwmapi.dll');

int _targetProcessId = 0;
int _foundWindow = 0;

int _enumWindowsCallback(int hwnd, int lParam) {
  final pidPtr = calloc<Uint32>();
  try {
    _user32.lookupFunction<
      _GetWindowThreadProcessIdNative,
      _GetWindowThreadProcessIdDart
    >('GetWindowThreadProcessId')(hwnd, pidPtr);
    if (pidPtr.value != _targetProcessId) {
      return 1;
    }
  } finally {
    calloc.free(pidPtr);
  }

  final namePtr = calloc<Uint16>(128);
  try {
    _user32.lookupFunction<_GetClassNameNative, _GetClassNameDart>(
      'GetClassNameW',
    )(hwnd, namePtr.cast<Utf16>(), 128);
    if (namePtr.cast<Utf16>().toDartString() == 'FLUTTER_RUNNER_WIN32_WINDOW') {
      _foundWindow = hwnd;
      return 0;
    }
  } finally {
    calloc.free(namePtr);
  }
  return 1;
}

/// Windows 窗口大小与位置记忆服务
class WindowStateService {
  WindowStateService._();
  static final WindowStateService instance = WindowStateService._();

  static const String _prefKey = 'pm3_gui_window_bounds_v1';

  Timer? _pollTimer;
  String? _lastSavedPayload;

  int? _findWindowHandle() {
    if (!Platform.isWindows) return null;
    try {
      _targetProcessId = _kernel32
          .lookupFunction<_GetCurrentProcessIdNative, _GetCurrentProcessIdDart>(
        'GetCurrentProcessId',
      )();
      _foundWindow = 0;
      final cb = Pointer.fromFunction<Int32 Function(IntPtr, IntPtr)>(
        _enumWindowsCallback,
        0,
      );
      _user32.lookupFunction<_EnumWindowsNative, _EnumWindowsDart>(
        'EnumWindows',
      )(cb, 0);
      return _foundWindow != 0 ? _foundWindow : null;
    } catch (_) {
      return null;
    }
  }

  /// 启动时恢复上次关闭时的窗口位置、宽高和最大化状态
  Future<void> restore() async {
    if (!Platform.isWindows) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_prefKey);
      if (raw == null || raw.isEmpty) return;

      final data = jsonDecode(raw) as Map<String, dynamic>;
      final x = (data['x'] as num?)?.toInt();
      final y = (data['y'] as num?)?.toInt();
      final w = (data['w'] as num?)?.toInt();
      final h = (data['h'] as num?)?.toInt();
      final maximized = data['maximized'] as bool? ?? false;

      if (x == null || y == null || w == null || h == null) return;
      if (w < 480 || h < 360) return;

      final hwnd = _findWindowHandle();
      if (hwnd == null) return;

      // 检查目标矩形是否在当前可用的显示器范围内
      final rectPtr = calloc<_Rect>();
      try {
        rectPtr.ref
          ..left = x
          ..top = y
          ..right = x + w
          ..bottom = y + h;
        final monitor = _user32
            .lookupFunction<_MonitorFromRectNative, _MonitorFromRectDart>(
          'MonitorFromRect',
        )(rectPtr, _monitorDefaultToNull);
        if (monitor == 0) return;
      } finally {
        calloc.free(rectPtr);
      }

      _user32.lookupFunction<_SetWindowPosNative, _SetWindowPosDart>(
        'SetWindowPos',
      )(hwnd, 0, x, y, w, h, _swpNoZOrder | _swpNoActivate);

      if (maximized) {
        _user32.lookupFunction<_ShowWindowNative, _ShowWindowDart>(
          'ShowWindow',
        )(hwnd, _swShowMaximized);
        // 防止 Flutter 首帧 Show() 覆盖最大化状态，350ms 后再确认一次
        Future.delayed(const Duration(milliseconds: 350), () {
          final h = _findWindowHandle();
          if (h != null) {
            _user32.lookupFunction<_ShowWindowNative, _ShowWindowDart>(
              'ShowWindow',
            )(h, _swShowMaximized);
          }
        });
      }
      _lastSavedPayload = raw;
    } catch (_) {}
  }

  /// 开启窗口状态自动轮询保存
  void startTracking() {
    if (!Platform.isWindows) return;
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(
      const Duration(milliseconds: 800),
      (_) => unawaited(saveNow()),
    );
  }

  Future<void> saveNow() async {
    if (!Platform.isWindows) return;
    final hwnd = _findWindowHandle();
    if (hwnd == null) return;

    final placement = calloc<_WindowPlacement>();
    try {
      placement.ref.length = sizeOf<_WindowPlacement>();
      final ok = _user32
          .lookupFunction<_GetWindowPlacementNative, _GetWindowPlacementDart>(
        'GetWindowPlacement',
      )(hwnd, placement);
      if (ok == 0) return;

      final rc = placement.ref.rcNormalPosition;
      final w = rc.right - rc.left;
      final h = rc.bottom - rc.top;
      if (w < 480 || h < 360) return;

      final payload = jsonEncode({
        'x': rc.left,
        'y': rc.top,
        'w': w,
        'h': h,
        'maximized': placement.ref.showCmd == _swShowMaximized,
      });

      if (payload == _lastSavedPayload) return;
      _lastSavedPayload = payload;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefKey, payload);
    } catch (_) {
    } finally {
      calloc.free(placement);
    }
  }

  /// 同步 Windows 原生窗口标题栏深浅色模式
  void syncTitleBarDark(bool isDark) {
    if (!Platform.isWindows) return;
    final hwnd = _findWindowHandle();
    if (hwnd == null) return;
    final attr = calloc<Int32>();
    try {
      attr.value = isDark ? 1 : 0;
      _dwmapi.lookupFunction<_DwmSetWindowAttributeNative,
          _DwmSetWindowAttributeDart>('DwmSetWindowAttribute')(
        hwnd,
        20, // DWMWA_USE_IMMERSIVE_DARK_MODE
        attr,
        sizeOf<Int32>(),
      );
    } catch (_) {
    } finally {
      calloc.free(attr);
    }
  }

  void dispose() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }
}

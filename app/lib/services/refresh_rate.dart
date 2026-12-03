import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

enum RefreshRateMode {
  auto,
  max,
  system,
}

extension RefreshRateModeMeta on RefreshRateMode {
  String get label {
    switch (this) {
      case RefreshRateMode.auto:
        return '自动高刷';
      case RefreshRateMode.max:
        return '锁定最高';
      case RefreshRateMode.system:
        return '跟随系统';
    }
  }

  String get subtitle {
    switch (this) {
      case RefreshRateMode.auto:
        return '滑动、流式生成与动效自动切换最高帧率（90/120Hz），静置 0.7s 后交还系统省电';
      case RefreshRateMode.max:
        return '持续请求屏幕支持的最高刷新率';
      case RefreshRateMode.system:
        return '由 Android 系统完全接管刷新率调度';
    }
  }
}

/// Dynamic high refresh-rate controller inspired by DSH Go's RefreshRateService.
class RefreshRateManager {
  RefreshRateManager._();

  static final RefreshRateManager instance = RefreshRateManager._();
  static const MethodChannel _channel = MethodChannel('agy.mobile/core');
  static const Duration _idleAfter = Duration(milliseconds: 700);

  RefreshRateMode _mode = RefreshRateMode.auto;
  bool _active = false;
  bool _started = false;
  Timer? _idleTimer;

  RefreshRateMode get mode => _mode;

  void start([RefreshRateMode initialMode = RefreshRateMode.auto]) {
    _mode = initialMode;
    if (!Platform.isAndroid) return;
    if (!_started) {
      _started = true;
      WidgetsBinding.instance.addPersistentFrameCallback(_onFrame);
    }
    _sendMode();
  }

  Future<void> setMode(RefreshRateMode mode) async {
    if (_mode == mode) return;
    _mode = mode;
    _idleTimer?.cancel();
    _idleTimer = null;
    if (mode != RefreshRateMode.auto) {
      _active = false;
    }
    _sendMode();
  }

  void _onFrame(Duration _) {
    if (_mode != RefreshRateMode.auto) return;
    _idleTimer?.cancel();
    _idleTimer = Timer(_idleAfter, _release);
    if (_active) return;
    _active = true;
    _sendActive(true);
  }

  void _release() {
    _idleTimer = null;
    if (!_active) return;
    _active = false;
    _sendActive(false);
  }

  void _sendMode() {
    if (!Platform.isAndroid) return;
    unawaited(
      _channel
          .invokeMethod<void>('setRefreshRateMode', {'mode': _mode.name})
          .catchError((_) {}),
    );
  }

  void _sendActive(bool active) {
    if (!Platform.isAndroid) return;
    unawaited(
      _channel
          .invokeMethod<void>('setFrameActive', {'active': active})
          .catchError((_) {}),
    );
  }
}

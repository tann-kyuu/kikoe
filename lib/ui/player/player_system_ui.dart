import 'dart:async';

import 'package:flutter/foundation.dart'
    show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:flutter/services.dart';

/// 播放页横屏沉浸式系统栏控制。
///
/// Android 15/16（targetSdk 36）下 [SystemChrome.setEnabledSystemUIMode]
/// 内部使用已废弃的 `setSystemUiVisibility` 并会关闭 edge-to-edge；因此 Android
/// 优先通过 `kikoe/system_ui` 通道调用原生 `WindowInsetsControllerCompat`
/// 隐藏/恢复状态栏与系统导航栏，保留边缘滑动临时呼出及刘海/挖孔适配。
class PlayerSystemUi {
  PlayerSystemUi._();

  static const MethodChannel channel = MethodChannel('kikoe/system_ui');

  /// 控制沉浸式系统栏（[immersive] 为 true 时隐藏状态栏与系统导航栏）。
  static Future<void> setImmersive(bool immersive) async {
    if (kIsWeb) return;
    final platform = defaultTargetPlatform;
    if (platform != TargetPlatform.android && platform != TargetPlatform.iOS) {
      return;
    }
    if (platform == TargetPlatform.android) {
      try {
        await channel.invokeMethod<void>(
          'setImmersiveSystemBars',
          <String, Object?>{'immersive': immersive},
        );
        return;
      } on MissingPluginException {
        // 无原生宿主环境（如 widget 测试未注册通道 mock）时回退 SystemChrome。
      } on PlatformException {
        return;
      }
    }
    try {
      await SystemChrome.setEnabledSystemUIMode(
        immersive ? SystemUiMode.immersiveSticky : SystemUiMode.edgeToEdge,
      );
    } on MissingPluginException {
      // 忽略无宿主通道。
    } on PlatformException {
      // 忽略不支持该模式的平台。
    }
  }

  /// 设置播放页偏好的屏幕方向（[landscape] 为 true 锁定横屏，false 锁定竖屏，
  /// null 恢复跟随系统自动旋转）。
  static Future<void> setPreferredLandscape(bool? landscape) async {
    if (kIsWeb) return;
    final platform = defaultTargetPlatform;
    if (platform != TargetPlatform.android && platform != TargetPlatform.iOS) {
      return;
    }
    final orientations = switch (landscape) {
      true => const <DeviceOrientation>[
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ],
      false => const <DeviceOrientation>[DeviceOrientation.portraitUp],
      null => const <DeviceOrientation>[],
    };
    try {
      await SystemChrome.setPreferredOrientations(orientations);
    } on MissingPluginException {
      // 忽略无宿主通道。
    } on PlatformException {
      // 忽略不支持旋转锁定的平台。
    }
  }
}

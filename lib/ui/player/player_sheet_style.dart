import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../core/theme/glass.dart';

import 'player_colors.dart';

/// 播放页底部弹层的统一毛玻璃视觉语言（随播放页明暗模式切换）。
///
/// 统一读取 [AppGlass] 参数：透明 modal + 顶部 22 圆角裁剪 + 24 高斯模糊 +
/// 对应明暗半透明遮罩（降级/关闭毛玻璃时跳过模糊并提高遮罩不透明度）。

/// 弹层内容主题：沿用当前主题的明暗模式与配色；暗色模式下保留统一种子配色。
ThemeData playerSheetTheme(BuildContext context) {
  final baseTheme = Theme.of(context);
  if (baseTheme.brightness == Brightness.light) {
    return baseTheme;
  }
  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(
      seedColor: baseTheme.colorScheme.primary,
      brightness: Brightness.dark,
    ),
    textTheme: baseTheme.textTheme,
  );
}

/// 毛玻璃表面：顶部圆角裁剪 + 背景模糊（可降级） + 半透明底色。
Widget playerSheetGlass({required Widget child}) {
  return ValueListenableBuilder<bool>(
    valueListenable: AppEffects.glassEnabledNotifier,
    builder: (context, _, __) {
      final body = ColoredBox(
        color: AppGlass.sheetOverlayColor(context),
        child: Material(type: MaterialType.transparency, child: child),
      );
      return ClipRRect(
        borderRadius: AppGlass.sheetBorderRadius,
        child: AppEffects.isGlassAvailable(context)
            ? BackdropFilter(
                filter: ImageFilter.blur(
                  sigmaX: AppGlass.sheetSigma,
                  sigmaY: AppGlass.sheetSigma,
                ),
                child: body,
              )
            : body,
      );
    },
  );
}

/// 打开播放页统一样式的毛玻璃底部弹层。
Future<T?> showPlayerGlassSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  final sheetTheme = playerSheetTheme(context);
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    elevation: 0,
    builder: (sheetContext) => Theme(
      data: sheetTheme,
      child: playerSheetGlass(child: builder(sheetContext)),
    ),
  );
}

/// 弹层标题栏：标题（titleMedium）+ 可选尾随控件 + 关闭按钮。
///
/// 关闭按钮的 key / tooltip 由各面板传入，便于测试与无障碍语义保持稳定。
class PlayerSheetHeader extends StatelessWidget {
  const PlayerSheetHeader({
    super.key,
    required this.title,
    required this.closeKey,
    this.closeTooltip = '关闭',
    this.trailing,
  });

  final String title;
  final Key closeKey;
  final String closeTooltip;

  /// 标题与关闭按钮之间的额外控件（如状态 chip）。
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 6, 8, 0),
      child: Row(
        children: [
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              color: colors.foreground,
            ),
          ),
          const Spacer(),
          if (trailing != null) trailing!,
          IconButton(
            key: closeKey,
            tooltip: closeTooltip,
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(
              Icons.close_rounded,
              color: colors.foregroundSecondary,
              size: 20,
            ),
          ),
        ],
      ),
    );
  }
}

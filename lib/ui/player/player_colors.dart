import 'package:flutter/material.dart';

/// 播放页与播放页弹层的明暗自适应配色。
///
/// - 深色模式：保持沉浸式黑底与高对比白色前景；
/// - 浅色模式：基于当前主题 [ColorScheme] 生成柔和透亮浅色磨砂渐变与深色前景，
///   在模糊封面渐变上保持清晰可读的文本与控件对比度。
@immutable
class PlayerColors {
  const PlayerColors({required this.isDark, required this.scheme});

  factory PlayerColors.of(BuildContext context) {
    final theme = Theme.of(context);
    return PlayerColors(
      isDark: theme.brightness == Brightness.dark,
      scheme: theme.colorScheme,
    );
  }

  final bool isDark;
  final ColorScheme scheme;

  /// 页面底色。
  Color get scaffoldBackground => isDark ? Colors.black : scheme.surface;

  /// 无封面或封面未加载时的背景底色。
  Color get backgroundPlaceholder =>
      isDark ? const Color(0xFF15151A) : scheme.surface;

  /// 模糊封面之上的垂直磨砂渐变遮罩。
  List<Color> get backgroundGradientColors => isDark
      ? [
          Colors.black.withValues(alpha: 0.42),
          Colors.black.withValues(alpha: 0.74),
          Colors.black.withValues(alpha: 0.94),
        ]
      : [
          scheme.surface.withValues(alpha: 0.78),
          scheme.surface.withValues(alpha: 0.88),
          scheme.surface.withValues(alpha: 0.96),
        ];

  /// 主前景色（曲目标题、返回箭头、激活歌词等）。
  Color get foreground => isDark ? Colors.white : scheme.onSurface;

  /// 次级前景色（更多按钮、次级图标）。
  Color get foregroundSecondary =>
      isDark ? Colors.white70 : scheme.onSurface.withValues(alpha: 0.72);

  /// 弱化信息前景色（作品名、副信息）。
  Color get foregroundMuted =>
      isDark ? Colors.white.withValues(alpha: 0.62) : scheme.onSurfaceVariant;

  /// 较弱前景色（歌词页顶部作品名、队列作品名）。
  Color get foregroundSoft =>
      isDark ? Colors.white54 : scheme.onSurface.withValues(alpha: 0.58);

  /// 辅助说明 / 序号 / 分组标题。
  Color get foregroundSubtle =>
      isDark ? Colors.white38 : scheme.onSurface.withValues(alpha: 0.46);

  /// 空态弱文字。
  Color get foregroundFaint => isDark
      ? Colors.white.withValues(alpha: 0.34)
      : scheme.onSurface.withValues(alpha: 0.38);

  /// 禁用状态前景色。
  Color get foregroundDisabled =>
      isDark ? Colors.white24 : scheme.onSurface.withValues(alpha: 0.28);

  /// 封面阴影色。
  Color get coverShadow => isDark
      ? Colors.black.withValues(alpha: 0.5)
      : Colors.black.withValues(alpha: 0.16);

  /// 封面占位背景与图标。
  Color get coverPlaceholderBg => isDark
      ? Colors.white.withValues(alpha: 0.06)
      : scheme.surfaceContainerHighest.withValues(alpha: 0.8);

  Color get coverPlaceholderIcon => isDark
      ? Colors.white.withValues(alpha: 0.2)
      : scheme.onSurfaceVariant.withValues(alpha: 0.45);

  /// 次级圆形动作按钮底色。
  Color actionFill(bool active) => isDark
      ? Colors.white.withValues(alpha: active ? 0.16 : 0.07)
      : scheme.onSurface.withValues(alpha: active ? 0.13 : 0.06);

  /// 收藏激活图标色。
  Color get favoriteActiveColor =>
      isDark ? Colors.amber : const Color(0xFFD98200);

  /// 进度条时间文字。
  Color get progressTime => isDark
      ? Colors.white.withValues(alpha: 0.66)
      : scheme.onSurface.withValues(alpha: 0.70);

  /// 进度条滑轨与滑块。
  Color get sliderActive => isDark ? Colors.white : scheme.onSurface;

  Color get sliderInactive => isDark
      ? Colors.white.withValues(alpha: 0.22)
      : scheme.onSurface.withValues(alpha: 0.16);

  Color get sliderBuffered => isDark
      ? Colors.white.withValues(alpha: 0.45)
      : scheme.onSurface.withValues(alpha: 0.34);

  Color get sliderOverlay =>
      isDark ? Colors.white24 : scheme.onSurface.withValues(alpha: 0.12);

  /// 标记吸附提示胶囊背景。
  Color get snapPillBg => isDark
      ? Colors.black.withValues(alpha: 0.55)
      : scheme.surfaceContainerHigh.withValues(alpha: 0.94);

  /// A-B 标记颜色。
  Color get abPointColor => isDark ? Colors.amber : const Color(0xFFD98200);
  Color get abEndColor =>
      isDark ? Colors.orangeAccent : const Color(0xFFD85B00);

  /// 主控件高亮底色与图标色。
  Color get mainButtonFillActive => isDark ? Colors.white : scheme.onSurface;
  Color get mainButtonIconActive => isDark ? Colors.black : scheme.surface;
  Color get mainButtonIconInactive => isDark ? Colors.white : scheme.onSurface;

  /// 播放 / 暂停大圆形主按钮。
  Color get playButtonFill => isDark ? Colors.white : scheme.onSurface;
  Color get playButtonIcon => isDark ? Colors.black87 : scheme.surface;
  Color get playButtonShadow => isDark
      ? Colors.black.withValues(alpha: 0.45)
      : Colors.black.withValues(alpha: 0.18);
  Color get playButtonBusy => isDark ? Colors.white70 : scheme.primary;

  /// 歌词预览非当前行文字色。
  Color get lyricPreviewInactive => isDark
      ? Colors.white.withValues(alpha: 0.52)
      : scheme.onSurface.withValues(alpha: 0.50);

  /// 全屏歌词非当前行文字色。
  Color lyricFullInactive(bool following) => isDark
      ? Colors.white.withValues(alpha: following ? 0.46 : 0.58)
      : scheme.onSurface.withValues(alpha: following ? 0.46 : 0.60);

  /// 歌词行末时间（非跟随时）。
  Color get lyricCueTime => isDark
      ? Colors.white.withValues(alpha: 0.32)
      : scheme.onSurface.withValues(alpha: 0.46);

  /// 无时间轴纯文本歌词文字色。
  Color get lyricPlain => isDark
      ? Colors.white.withValues(alpha: 0.78)
      : scheme.onSurface.withValues(alpha: 0.85);

  /// 歌词行进度条轨道底色。
  Color get lyricProgressBg => isDark
      ? Colors.white.withValues(alpha: 0.12)
      : scheme.onSurface.withValues(alpha: 0.12);

  /// 队列分割线、拖拽高亮与左滑删除底色。
  Color get queueDivider => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : scheme.outlineVariant.withValues(alpha: 0.45);

  Color get queueDragStart => isDark
      ? Colors.white.withValues(alpha: 0.02)
      : scheme.surfaceContainerLow.withValues(alpha: 0.65);

  Color get queueDragEnd => isDark
      ? Colors.white.withValues(alpha: 0.10)
      : scheme.surfaceContainerHigh.withValues(alpha: 0.96);

  Color get queueDismissBg =>
      isDark ? Colors.red.withValues(alpha: 0.32) : scheme.errorContainer;

  Color get queueDismissIcon =>
      isDark ? Colors.white70 : scheme.onErrorContainer;

  /// 右上角更多菜单毛玻璃容器配色。
  Color get moreMenuTint => isDark
      ? Colors.black.withValues(alpha: 0.62)
      : scheme.surface.withValues(alpha: 0.78);

  Color get moreMenuFallback =>
      isDark ? const Color(0xFF1C1C22) : scheme.surfaceContainerLow;

  Color get moreMenuBorder => isDark
      ? Colors.white.withValues(alpha: 0.14)
      : scheme.outlineVariant.withValues(alpha: 0.55);

  /// 弹层内卡片表面 / 边框 / 分割线 / 输入框。
  Color get sheetSurfaceBg => isDark
      ? Colors.white.withValues(alpha: 0.06)
      : scheme.surfaceContainerHighest.withValues(alpha: 0.45);

  Color get sheetSurfaceBorder => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : scheme.outlineVariant.withValues(alpha: 0.45);

  Color get sheetDivider => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : scheme.outlineVariant.withValues(alpha: 0.40);

  Color get sheetInputFill => isDark
      ? Colors.white.withValues(alpha: 0.08)
      : scheme.surfaceContainerLowest.withValues(alpha: 0.88);

  Color get sheetInputBorder =>
      isDark ? Colors.white.withValues(alpha: 0.14) : scheme.outlineVariant;

  Color stepButtonFill(bool enabled) => isDark
      ? Colors.white.withValues(alpha: enabled ? 0.09 : 0.03)
      : scheme.onSurface.withValues(alpha: enabled ? 0.08 : 0.03);

  Color get markerDialogBg =>
      isDark ? Colors.black.withValues(alpha: 0.9) : scheme.surfaceContainerLow;

  Color get markerHint =>
      isDark ? Colors.white.withValues(alpha: 0.4) : scheme.onSurfaceVariant;
}

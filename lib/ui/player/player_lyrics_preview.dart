import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/glass.dart';
import '../../state/app_settings.dart';
import '../../state/playback/playback_controller.dart';
import 'lyric_line_wrapper.dart';
import 'player_colors.dart';

/// 封面页单句歌词展示：仅显示当前一句歌词、左对齐、与歌词页共用标点小句换行规则，
/// 并在切句时提供可开关的平滑位移动画与淡入淡出过渡；淡出歌词向上移动时附带
/// 3D 向上仰翻透视效果，且在允许毛玻璃效果时同步逐渐高斯模糊。
class PlayerLyricsPreview extends StatefulWidget {
  const PlayerLyricsPreview({
    super.key,
    required this.controller,
    required this.onTap,
    this.animateTransition,
  });

  final PlaybackController controller;
  final VoidCallback onTap;

  /// 可选覆盖切句动画开关；为空时跟随 [AppSettings.coverLyricTransition]。
  final bool? animateTransition;

  @override
  State<PlayerLyricsPreview> createState() => _PlayerLyricsPreviewState();
}

class _PlayerLyricsPreviewState extends State<PlayerLyricsPreview>
    with SingleTickerProviderStateMixin {
  late final AnimationController _transition = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 380),
    value: 1,
  );
  final LyricWrapCache _wrapCache = LyricWrapCache();

  int? _renderedCenter;
  String? _renderedText;
  String? _previousText;
  int _direction = 1;

  static const double _outgoingTravel = 11;
  static const double _incomingTravel = 9;
  static const double _outgoingPerspective = 0.0022;
  static const double _maxOutgoingTiltRad = 0.72;
  static const double _maxOutgoingScaleDrop = 0.06;
  static const double _maxOutgoingBlurSigma = 2.8;

  @override
  void initState() {
    super.initState();
    _transition.addStatusListener(_onAnimationStatus);
    widget.controller.positionListenable.addListener(_onPositionChanged);
  }

  @override
  void didUpdateWidget(covariant PlayerLyricsPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.positionListenable.removeListener(
        _onPositionChanged,
      );
      widget.controller.positionListenable.addListener(_onPositionChanged);
    }
  }

  @override
  void dispose() {
    _transition.removeStatusListener(_onAnimationStatus);
    widget.controller.positionListenable.removeListener(_onPositionChanged);
    _transition.dispose();
    super.dispose();
  }

  void _onAnimationStatus(AnimationStatus status) {
    if (status == AnimationStatus.completed &&
        _previousText != null &&
        mounted) {
      setState(() => _previousText = null);
    }
  }

  void _onPositionChanged() {
    final lyric = widget.controller.lyric;
    if (lyric == null || lyric.cues.isEmpty || !lyric.isSynced || !mounted) {
      return;
    }
    final nextCenter = lyric
        .indexAt(widget.controller.position)
        .clamp(0, lyric.cues.length - 1);
    final nextText = lyric.cues[nextCenter].text;
    if (nextCenter != _renderedCenter || nextText != _renderedText) {
      setState(() {});
    }
  }

  void _syncCue(int center, String text, {required bool animate}) {
    final prevCenter = _renderedCenter;
    final prevText = _renderedText;
    if (prevCenter == center && prevText == text) {
      if (!animate && _previousText != null) {
        _previousText = null;
        _transition.value = 1;
      }
      return;
    }
    _direction = prevCenter == null || center >= prevCenter ? 1 : -1;
    _renderedCenter = center;
    _renderedText = text;
    if (!animate || prevText == null || prevText == text) {
      _previousText = null;
      _transition.value = 1;
      return;
    }
    _previousText = prevText;
    _transition.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final lyric = widget.controller.lyric;
    if (lyric == null || lyric.cues.isEmpty) return const SizedBox.shrink();
    final cues = lyric.cues;
    var center = lyric.isSynced ? lyric.indexAt(widget.controller.position) : 0;
    if (center < 0) center = 0;
    if (center >= cues.length) center = cues.length - 1;
    final currentText = cues[center].text;

    final settingEnabled =
        widget.animateTransition ??
        context.select<AppSettings, bool>((s) => s.coverLyricTransition);
    final shouldAnimate =
        settingEnabled && !MediaQuery.disableAnimationsOf(context);
    _syncCue(center, currentText, animate: shouldAnimate);

    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    // 与歌词页激活态当前行保持一致的大号加粗主前景样式。
    final style = (theme.textTheme.bodyLarge ?? const TextStyle()).copyWith(
      color: colors.foreground,
      fontSize: 19,
      height: 1.4,
      fontWeight: FontWeight.w700,
      shadows: null,
    );
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final currentWrapped = _wrapCache.wrap(
          _renderedText ?? currentText,
          maxStyle: style,
          maxWidth: maxWidth,
          textScaler: textScaler,
          textDirection: textDirection,
        );
        final previous = _previousText;
        final previousWrapped = previous == null
            ? null
            : _wrapCache.wrap(
                previous,
                maxStyle: style,
                maxWidth: maxWidth,
                textScaler: textScaler,
                textDirection: textDirection,
              );

        return RepaintBoundary(
          child: GestureDetector(
            key: const Key('player-lyrics-preview'),
            behavior: HitTestBehavior.opaque,
            onTap: widget.onTap,
            child: ClipRect(
              child: ValueListenableBuilder<bool>(
                valueListenable: AppEffects.glassEnabledNotifier,
                builder: (context, _, __) {
                  final glassAvailable = AppEffects.isGlassAvailable(context);
                  return AnimatedBuilder(
                    animation: _transition,
                    builder: (context, _) {
                      final raw = _transition.value.clamp(0.0, 1.0);
                      // 旧歌词在前 68% 内更快淡出，减少与新歌词的重叠拖影；
                      // 上移与 3D 上仰翻在前 75% 内平滑推进，模糊用缓入曲线温和加深。
                      final outProgress = (raw / 0.75).clamp(0.0, 1.0);
                      final outMoveT = Curves.easeOutQuad.transform(
                        outProgress,
                      );
                      final fadeOutT = Curves.easeOutQuad.transform(
                        (raw / 0.68).clamp(0.0, 1.0),
                      );
                      final blurT = Curves.easeInQuad.transform(outProgress);
                      final inProgress = ((raw - 0.10) / 0.90).clamp(0.0, 1.0);
                      final inMoveT = Curves.easeOutCubic.transform(inProgress);
                      return Stack(
                        alignment: Alignment.centerLeft,
                        fit: StackFit.expand,
                        children: [
                          if (previousWrapped != null)
                            _buildCueLayer(
                              key: const Key('player-lyrics-preview-outgoing'),
                              lines: previousWrapped,
                              style: style,
                              maxWidth: maxWidth,
                              opacity: 1 - fadeOutT,
                              translateY:
                                  -_direction * _outgoingTravel * outMoveT,
                              // 向上淡出（_direction == 1）时绕 X 轴负向旋转：上缘后仰收缩、
                              // 呈现 3D 向上仰翻效果；回退 seek 时对称反向翻转。
                              tiltX:
                                  -_direction * _maxOutgoingTiltRad * outMoveT,
                              scale: 1 - _maxOutgoingScaleDrop * outMoveT,
                              blurSigma: glassAvailable
                                  ? _maxOutgoingBlurSigma * blurT
                                  : 0,
                            ),
                          _buildCueLayer(
                            key: const Key('player-lyrics-preview-current'),
                            lines: currentWrapped,
                            style: style,
                            maxWidth: maxWidth,
                            opacity: previousWrapped == null ? 1 : inMoveT,
                            translateY: previousWrapped == null
                                ? 0
                                : _direction * _incomingTravel * (1 - inMoveT),
                          ),
                        ],
                      );
                    },
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildCueLayer({
    required Key key,
    required List<String> lines,
    required TextStyle style,
    required double maxWidth,
    required double opacity,
    required double translateY,
    double tiltX = 0,
    double scale = 1,
    double blurSigma = 0,
  }) {
    final displayText = lines.join('\n');
    Widget content = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: SizedBox(
        width: maxWidth.isFinite ? maxWidth : null,
        child: Text(
          displayText,
          textAlign: TextAlign.left,
          softWrap: true,
          style: style,
        ),
      ),
    );
    if (tiltX.abs() > 0.0005 || (scale - 1).abs() > 0.0005) {
      final matrix = Matrix4.identity()
        ..setEntry(3, 2, _outgoingPerspective)
        ..rotateX(tiltX)
        ..scaleByDouble(scale, scale, 1.0, 1.0);
      content = Transform(
        key: const Key('player-lyrics-preview-outgoing-tilt'),
        alignment: Alignment.center,
        transform: matrix,
        child: content,
      );
    }
    if (blurSigma > 0.01) {
      content = ImageFiltered(
        key: const Key('player-lyrics-preview-outgoing-blur'),
        imageFilter: ImageFilter.blur(
          sigmaX: blurSigma,
          sigmaY: blurSigma,
          tileMode: TileMode.decal,
        ),
        child: content,
      );
    }
    return Align(
      key: key,
      alignment: Alignment.centerLeft,
      child: Opacity(
        opacity: opacity.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, translateY),
          child: content,
        ),
      ),
    );
  }
}

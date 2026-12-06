import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../core/theme/glass.dart';
import '../../state/app_settings.dart';
import '../../state/lyric_render_params.dart';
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

  static const double _outgoingPerspective = 0.0022;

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

    final coverPrefs = context
        .select<AppSettings, ({bool animate, LyricRenderParams params})>(
          (s) => (animate: s.coverLyricTransition, params: s.lyricRenderParams),
        );
    final renderParams = coverPrefs.params;
    final nextDuration = Duration(
      milliseconds: renderParams.coverTransitionDurationMs,
    );
    if (_transition.duration != nextDuration) {
      _transition.duration = nextDuration;
    }

    final settingEnabled = widget.animateTransition ?? coverPrefs.animate;
    final shouldAnimate =
        settingEnabled && !MediaQuery.disableAnimationsOf(context);
    _syncCue(center, currentText, animate: shouldAnimate);

    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    final alignment = renderParams.coverLyricCenter
        ? Alignment.center
        : Alignment.centerLeft;
    final textAlign = renderParams.coverLyricCenter
        ? TextAlign.center
        : TextAlign.left;
    // 默认与大号加粗主前景一致，支持通过参数小窗实时微调。
    final style = (theme.textTheme.bodyLarge ?? const TextStyle()).copyWith(
      color: colors.foreground,
      fontSize: renderParams.coverLyricFontSize,
      height: renderParams.coverLyricLineHeight,
      fontWeight: renderParams.coverLyricFontWeight,
      letterSpacing: renderParams.effectiveCoverLyricLetterSpacing,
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
          clauseWrap: renderParams.coverLyricUseClauseWrapping,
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
                clauseWrap: renderParams.coverLyricUseClauseWrapping,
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
                  final moveSpan = renderParams.coverOutgoingMoveFraction.clamp(
                    0.10,
                    1.0,
                  );
                  final fadeSpan = renderParams.coverOutgoingFadeFraction.clamp(
                    0.10,
                    1.0,
                  );
                  final inDelay = renderParams.coverIncomingDelayFraction.clamp(
                    0.0,
                    0.85,
                  );
                  final baseOpacity = renderParams.coverLyricOpacity;
                  return AnimatedBuilder(
                    animation: _transition,
                    builder: (context, _) {
                      final raw = _transition.value.clamp(0.0, 1.0);
                      final outProgress = (raw / moveSpan).clamp(0.0, 1.0);
                      final outMoveT = Curves.easeOutQuad.transform(
                        outProgress,
                      );
                      final fadeOutT = Curves.easeOutQuad.transform(
                        (raw / fadeSpan).clamp(0.0, 1.0),
                      );
                      final blurT = Curves.easeInQuad.transform(outProgress);
                      final inProgress = ((raw - inDelay) / (1.0 - inDelay))
                          .clamp(0.0, 1.0);
                      final inMoveT = Curves.easeOutCubic.transform(inProgress);
                      return Stack(
                        alignment: alignment,
                        fit: StackFit.expand,
                        children: [
                          if (previousWrapped != null)
                            _buildCueLayer(
                              key: const Key('player-lyrics-preview-outgoing'),
                              lines: previousWrapped,
                              style: style,
                              maxWidth: maxWidth,
                              alignment: alignment,
                              textAlign: textAlign,
                              opacity: (1 - fadeOutT) * baseOpacity,
                              translateY:
                                  -_direction *
                                  renderParams.coverOutgoingTravel *
                                  outMoveT,
                              // 向上淡出（_direction == 1）时绕 X 轴负向旋转：上缘后仰收缩、
                              // 呈现 3D 向上仰翻效果；回退 seek 时对称反向翻转。
                              tiltX:
                                  -_direction *
                                  renderParams.coverOutgoingTiltRad *
                                  outMoveT,
                              scale:
                                  1 -
                                  renderParams.coverOutgoingScaleDrop *
                                      outMoveT,
                              blurSigma: glassAvailable
                                  ? renderParams.coverOutgoingBlurSigma * blurT
                                  : 0,
                            ),
                          _buildCueLayer(
                            key: const Key('player-lyrics-preview-current'),
                            lines: currentWrapped,
                            style: style,
                            maxWidth: maxWidth,
                            alignment: alignment,
                            textAlign: textAlign,
                            opacity:
                                (previousWrapped == null ? 1 : inMoveT) *
                                baseOpacity,
                            translateY: previousWrapped == null
                                ? 0
                                : _direction *
                                      renderParams.coverIncomingTravel *
                                      (1 - inMoveT),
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
    required Alignment alignment,
    required TextAlign textAlign,
    required double opacity,
    required double translateY,
    double tiltX = 0,
    double scale = 1,
    double blurSigma = 0,
  }) {
    final displayText = lines.join('\n');
    Widget content = FittedBox(
      fit: BoxFit.scaleDown,
      alignment: alignment,
      child: SizedBox(
        width: maxWidth.isFinite ? maxWidth : null,
        child: Text(
          displayText,
          textAlign: textAlign,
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
      alignment: alignment,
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

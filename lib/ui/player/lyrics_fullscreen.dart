import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:provider/provider.dart';

import '../../core/utils/format_utils.dart';
import '../../core/utils/subtitle_parser.dart';
import '../../state/app_settings.dart';
import '../../state/playback/playback_controller.dart';
import 'lyric_debug_tuner.dart';
import 'lyric_line_wrapper.dart';
import 'player_colors.dart';

/// 歌词模式主区域：左对齐（与标题行左缘一致）、按标点小句及最大字号稳定换行、
/// 上下边界按单句整体缩小与淡化、自由滑动时时间零占位浮放于句上方。
///
/// - 进入歌词模式后**立即跟随滚动**到当前行（列表懒加载时自动双向扫描）；
/// - 点击歌词行 → seek（无 Material 水波纹）；
/// - 自由滑动后停止跟随，对应时间零高度占位渐显在每句歌词上方，不触发行高与位置跳动；
///   **4 秒无任何操作自动恢复跟随并精确对齐垂直锚点**；
/// - 当前行下方细进度条平滑展开/收起，展示「当前行 → 下一行」的时间进度；
/// - 无歌词时只显示极简空态，不提供生成 ASR 的入口。
class FullLyricsView extends StatefulWidget {
  const FullLyricsView({
    super.key,
    required this.controller,
    this.isLandscape = false,
  });

  final PlaybackController controller;
  final bool isLandscape;

  /// 用户停止操作后自动恢复跟随的等待时长。
  static const Duration followResumeDelay = Duration(seconds: 4);

  @override
  State<FullLyricsView> createState() => _FullLyricsViewState();
}

class _LyricScrollMemo {
  const _LyricScrollMemo({
    required this.cueIndex,
    required this.pixels,
    required this.avgCueHeight,
    required this.followAlignment,
  });

  final int cueIndex;
  final double pixels;
  final double avgCueHeight;
  final double followAlignment;
}

class _FullLyricsViewState extends State<FullLyricsView> {
  /// 按歌词文档实例与竖/横屏模式分别记忆最近一次已对齐的滚动位置：从封面页切回歌词页
  /// 时直接以上次位置（或按行高推算的位置）初始化滚动偏移，避免先落到顶部再抽动滚动。
  static final Expando<_LyricScrollMemo> _portraitScrollMemos =
      Expando<_LyricScrollMemo>('kikoe_portrait_lyric_scroll_memo');
  static final Expando<_LyricScrollMemo> _landscapeScrollMemos =
      Expando<_LyricScrollMemo>('kikoe_landscape_lyric_scroll_memo');

  static const double _defaultCueHeight = 54.0;
  static const double _defaultInitialLead = 200.0;

  AppSettings? _settings;
  bool _scrollInitialized = false;
  late final ScrollController _scrollController;
  final Map<int, GlobalKey> _itemKeys = <int, GlobalKey>{};
  final LyricWrapCache _wrapCache = LyricWrapCache();

  bool _following = true;
  bool _hasInitialPositioned = false;
  int _lastFollowIndex = -2;
  int _pendingFollowIndex = -1;
  int _followRetries = 0;
  int _currentIndex = -1;
  SubtitleDocument? _lastLyric;
  LyricStyleParams _lastParams = LyricStyleParams.defaults;
  bool _lastPreviewTimestamps = false;

  /// 自由滚动后「无操作 4 秒自动恢复跟随」的计时器。
  Timer? _followResumeTimer;

  Expando<_LyricScrollMemo> get _scrollMemos =>
      widget.isLandscape ? _landscapeScrollMemos : _portraitScrollMemos;

  LyricStyleParams get _styleDefaults => widget.isLandscape
      ? LyricStyleParams.landscapeDefaults
      : LyricStyleParams.defaults;

  LyricStyleParams get _params {
    final root =
        _settings?.lyricRenderParams ?? LyricDebugTuner.instance.params;
    return root.forLyrics(isLandscape: widget.isLandscape);
  }

  bool get _previewTimestamps => LyricDebugTuner.instance.previewTimestamps;

  @override
  void initState() {
    super.initState();
    LyricDebugTuner.instance.addListener(_onDebugTunerChanged);
    widget.controller.positionListenable.addListener(_onPositionChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppSettings? nextSettings;
    try {
      nextSettings = Provider.of<AppSettings>(context, listen: false);
    } catch (_) {
      nextSettings = null;
    }
    if (!identical(_settings, nextSettings)) {
      _settings?.removeListener(_onDebugTunerChanged);
      _settings = nextSettings;
      _settings?.addListener(_onDebugTunerChanged);
    }
    if (!_scrollInitialized) {
      _scrollInitialized = true;
      _lastParams = _params;
      _lastPreviewTimestamps = _previewTimestamps;
      final lyric = widget.controller.lyric;
      final initialOffset = _initialScrollOffsetFor(
        lyric,
        widget.controller.position,
        followAlignment: _lastParams.followAlignment,
      );
      _scrollController = ScrollController(initialScrollOffset: initialOffset);
    }
  }

  void _onDebugTunerChanged() {
    if (!mounted) return;
    final next = _params;
    final preview = _previewTimestamps;
    if (next == _lastParams && preview == _lastPreviewTimestamps) {
      return;
    }
    final layoutChanged =
        next.followAlignment != _lastParams.followAlignment ||
        next.activeFontSize != _lastParams.activeFontSize ||
        next.inactiveFontSize != _lastParams.inactiveFontSize ||
        next.lineHeight != _lastParams.lineHeight ||
        next.cueVerticalPadding != _lastParams.cueVerticalPadding ||
        next.listTopPadding != _lastParams.listTopPadding ||
        next.useClauseWrapping != _lastParams.useClauseWrapping;
    _lastParams = next;
    _lastPreviewTimestamps = preview;
    if (layoutChanged && _following && _currentIndex >= 0) {
      _lastFollowIndex = -2;
      _pendingFollowIndex = -1;
    }
    setState(() {});
  }

  double _initialScrollOffsetFor(
    SubtitleDocument? lyric,
    Duration position, {
    required double followAlignment,
  }) {
    if (lyric == null || !lyric.isSynced || lyric.cues.isEmpty) return 0.0;
    final index = lyric.indexAt(position);
    if (index <= 0) return 0.0;
    final memo = _scrollMemos[lyric];
    if (memo != null &&
        (memo.followAlignment - followAlignment).abs() <= 0.01) {
      if (memo.cueIndex == index) {
        return math.max(0.0, memo.pixels);
      }
      return math.max(
        0.0,
        memo.pixels + (index - memo.cueIndex) * memo.avgCueHeight,
      );
    }
    final leadScale = (followAlignment / 0.44).clamp(0.4, 1.5);
    return math.max(
      0.0,
      index * _defaultCueHeight - _defaultInitialLead * leadScale,
    );
  }

  void _saveScrollMemo(SubtitleDocument lyric, int cueIndex) {
    if (!lyric.isSynced || cueIndex < 0 || !_scrollController.hasClients) {
      return;
    }
    final pos = _scrollController.position;
    if (!pos.hasContentDimensions || !pos.hasViewportDimension) return;
    final followAlignment = _params.followAlignment;
    final prevAvg = _scrollMemos[lyric]?.avgCueHeight ?? _defaultCueHeight;
    final avgHeight = cueIndex > 0 && pos.pixels > 0
        ? ((pos.pixels + pos.viewportDimension * followAlignment) / cueIndex)
              .clamp(32.0, 140.0)
        : prevAvg;
    _scrollMemos[lyric] = _LyricScrollMemo(
      cueIndex: cueIndex,
      pixels: pos.pixels,
      avgCueHeight: avgHeight,
      followAlignment: followAlignment,
    );
  }

  @override
  void didUpdateWidget(covariant FullLyricsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.positionListenable.removeListener(
        _onPositionChanged,
      );
      widget.controller.positionListenable.addListener(_onPositionChanged);
    }
    if (oldWidget.isLandscape != widget.isLandscape) {
      _hasInitialPositioned = false;
      _lastFollowIndex = -2;
      _pendingFollowIndex = -1;
      _lastParams = _params;
    }
  }

  @override
  void dispose() {
    final lyric = _lastLyric;
    if (_scrollInitialized &&
        lyric != null &&
        _following &&
        _hasInitialPositioned &&
        _lastFollowIndex >= 0 &&
        _scrollController.hasClients &&
        !_scrollController.position.isScrollingNotifier.value) {
      _saveScrollMemo(lyric, _lastFollowIndex);
    }
    _settings?.removeListener(_onDebugTunerChanged);
    LyricDebugTuner.instance.removeListener(_onDebugTunerChanged);
    widget.controller.positionListenable.removeListener(_onPositionChanged);
    _followResumeTimer?.cancel();
    _followResumeTimer = null;
    if (_scrollInitialized) {
      _scrollController.dispose();
    }
    super.dispose();
  }

  void _onPositionChanged() {
    final lyric = widget.controller.lyric;
    if (lyric == null || !lyric.isSynced || !mounted) return;
    final nextIndex = lyric.indexAt(widget.controller.position);
    if (nextIndex != _currentIndex) {
      setState(() => _currentIndex = nextIndex);
    }
  }

  GlobalKey _keyFor(int index) =>
      _itemKeys.putIfAbsent(index, () => GlobalKey());

  // ---------------------------------------------------------------------------
  // 自动跟随
  // ---------------------------------------------------------------------------

  /// 进入歌词模式 / 切歌 / 回到跟随时滚动到当前行。
  ///
  /// - 首次进入歌词页或切换歌词文档时使用无动画瞬时定位，避免刚切入歌词页时
  ///   歌词从错误位置抽动/回弹；
  /// - 已停留在歌词页时的常规切句或自由滑动后恢复跟随保持 320ms 平滑滚动。
  void _scheduleFollow(int index) {
    if (index < 0 || _pendingFollowIndex == index) return;
    _pendingFollowIndex = index;
    _followRetries = 0;
    WidgetsBinding.instance.addPostFrameCallback((_) => _performFollow(index));
  }

  double _nextScanOffset(SubtitleDocument lyric, int index) {
    final position = _scrollController.position;
    final max = position.maxScrollExtent;
    final current = position.pixels;
    final viewport = position.viewportDimension;
    final avgHeight = _scrollMemos[lyric]?.avgCueHeight ?? _defaultCueHeight;

    int? minVisible;
    int? maxVisible;
    for (final entry in _itemKeys.entries) {
      if (entry.value.currentContext == null) continue;
      final idx = entry.key;
      if (minVisible == null || idx < minVisible) minVisible = idx;
      if (maxVisible == null || idx > maxVisible) maxVisible = idx;
    }
    if (minVisible != null && maxVisible != null) {
      final visibleSpan = maxVisible - minVisible;
      final measuredAvg = visibleSpan > 0
          ? (viewport / visibleSpan).clamp(32.0, 220.0)
          : avgHeight;
      final centerVisible = (minVisible + maxVisible) / 2.0;
      if (index < minVisible) {
        final step = math.max(
          viewport * 0.5,
          (centerVisible - index) * measuredAvg,
        );
        return (current - step).clamp(0.0, max);
      }
      if (index > maxVisible) {
        final step = math.max(
          viewport * 0.5,
          (index - centerVisible) * measuredAvg,
        );
        return (current + step).clamp(0.0, max);
      }
    }
    if (_followRetries == 1) {
      final count = math.max(lyric.cues.length - 1, 1);
      return (max * (index / count)).clamp(0.0, max);
    }
    return math.min(max, current + viewport * 0.8);
  }

  void _performFollow(int index) {
    if (!mounted || !_following || index != _currentIndex) {
      if (_pendingFollowIndex == index) _pendingFollowIndex = -1;
      return;
    }
    final lyric = widget.controller.lyric;
    if (lyric == null || index >= lyric.cues.length) {
      _pendingFollowIndex = -1;
      return;
    }
    final animate = _hasInitialPositioned;
    final itemContext = _itemKeys[index]?.currentContext;
    if (itemContext != null) {
      _lastFollowIndex = index;
      _pendingFollowIndex = -1;
      _hasInitialPositioned = true;
      if (!animate) {
        Scrollable.ensureVisible(
          itemContext,
          alignment: _params.followAlignment,
          duration: Duration.zero,
        );
        _saveScrollMemo(lyric, index);
        return;
      }
      unawaited(_animateEnsureVisible(itemContext, lyric, index, _params));
      return;
    }
    if (!_scrollController.hasClients || _followRetries >= 24) {
      _pendingFollowIndex = -1;
      _hasInitialPositioned = true;
      return;
    }
    _followRetries++;
    final current = _scrollController.position.pixels;
    final next = _nextScanOffset(lyric, index);
    if ((next - current).abs() < 0.5) {
      _pendingFollowIndex = -1;
      _hasInitialPositioned = true;
      return;
    }
    if (!animate) {
      // 首次进入歌词页的懒加载定位采用同步 jumpTo，不产生可见抽动。
      _scrollController.jumpTo(next);
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _performFollow(index),
      );
      return;
    }
    // 已处于歌词页内的远距离跳转保持平滑动画滚动。
    unawaited(
      _scrollController
          .animateTo(
            next,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (!mounted || !_following || index != _currentIndex) return;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _performFollow(index),
            );
          }),
    );
  }

  /// 对齐当前句到垂直锚点；若动画期间因行高/列表估算微调产生残余偏差，平滑二次收敛。
  Future<void> _animateEnsureVisible(
    BuildContext itemContext,
    SubtitleDocument lyric,
    int index,
    LyricStyleParams params,
  ) async {
    await Scrollable.ensureVisible(
      itemContext,
      alignment: params.followAlignment,
      duration: Duration(milliseconds: params.followScrollDurationMs),
      curve: Curves.easeOutCubic,
    );
    if (!mounted ||
        !_following ||
        !identical(_lastLyric, lyric) ||
        index != _currentIndex ||
        !_scrollController.hasClients) {
      return;
    }
    final currentContext = _itemKeys[index]?.currentContext;
    final renderObject = currentContext?.findRenderObject();
    if (currentContext != null &&
        currentContext.mounted &&
        renderObject != null &&
        renderObject.attached) {
      final viewport = RenderAbstractViewport.maybeOf(renderObject);
      if (viewport != null) {
        final pos = _scrollController.position;
        final desired = viewport
            .getOffsetToReveal(renderObject, params.followAlignment)
            .offset
            .clamp(pos.minScrollExtent, pos.maxScrollExtent);
        if ((desired - pos.pixels).abs() > 1.5) {
          await Scrollable.ensureVisible(
            currentContext,
            alignment: params.followAlignment,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
          );
        }
      }
    }
    if (mounted && _following && identical(_lastLyric, lyric)) {
      _saveScrollMemo(lyric, index);
    }
  }

  void _enableFollow() {
    _followResumeTimer?.cancel();
    _followResumeTimer = null;
    if (_following) return;
    setState(() {
      _following = true;
      _lastFollowIndex = -2;
      _pendingFollowIndex = -1;
      _followRetries = 0;
    });
  }

  void _stopFollow() {
    if (_following) {
      setState(() => _following = false);
    }
    // 无论是否刚开始停止跟随，都重置「无操作自动恢复」计时。
    _scheduleFollowResume();
  }

  /// 重新计时：用户停止操作 [FullLyricsView.followResumeDelay] 后恢复跟随。
  void _scheduleFollowResume() {
    _followResumeTimer?.cancel();
    _followResumeTimer = Timer(FullLyricsView.followResumeDelay, () {
      _followResumeTimer = null;
      if (!mounted) return;
      _enableFollow();
    });
  }

  /// 任何用户交互（滚动 / 点击歌词等）都视为活动并重置自动恢复计时。
  void _onUserActivity() {
    if (_following) return;
    _scheduleFollowResume();
  }

  // ---------------------------------------------------------------------------
  // build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final lyric = controller.lyric;
    final hasLyric = lyric != null && lyric.cues.isNotEmpty;

    if (!identical(_lastLyric, lyric)) {
      _lastLyric = lyric;
      _hasInitialPositioned = false;
      _lastFollowIndex = -2;
      _pendingFollowIndex = -1;
      _followRetries = 0;
      _itemKeys.clear();
      _wrapCache.clear();
    }

    // 任何触摸（滚动 / 点击歌词 / seek）都重置「4 秒后自动恢复跟随」计时。
    return Listener(
      behavior: HitTestBehavior.translucent,
      onPointerDown: (_) => _onUserActivity(),
      child: Container(
        key: const Key('lyrics-fullscreen'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  if (!hasLyric) {
                    return _buildEmpty(context);
                  }
                  if (lyric.isSynced) {
                    return _buildSynced(
                      context,
                      controller,
                      lyric,
                      maxWidth: constraints.maxWidth,
                    );
                  }
                  return _buildPlain(
                    context,
                    controller,
                    lyric,
                    maxWidth: constraints.maxWidth,
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSynced(
    BuildContext context,
    PlaybackController controller,
    SubtitleDocument lyric, {
    required double maxWidth,
  }) {
    final currentIndex = lyric.isSynced
        ? lyric.indexAt(controller.position)
        : -1;
    _currentIndex = currentIndex;
    if (_following && currentIndex >= 0 && currentIndex != _lastFollowIndex) {
      _scheduleFollow(currentIndex);
    }
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        if (notification is ScrollStartNotification &&
            notification.dragDetails != null) {
          // 用户拖动歌词：停止跟随，并开始 4 秒无操作自动恢复计时。
          _stopFollow();
        } else if (notification is ScrollUpdateNotification &&
            notification.dragDetails != null) {
          // 拖动过程中的任何滚动都算活动，重置计时。
          _onUserActivity();
        }
        return false;
      },
      child: ListView.builder(
        controller: _scrollController,
        // 默认左内边距清零，确保歌词文本左缘与标题行严格对齐。
        padding: EdgeInsets.only(
          left: _params.horizontalInset,
          right: _params.horizontalInset,
          top: _params.listTopPadding,
          bottom: _params.listBottomPadding,
        ),
        itemCount: lyric.cues.length,
        itemBuilder: (context, index) => KeyedSubtree(
          key: _keyFor(index),
          child: _buildCue(
            context,
            controller,
            lyric,
            index,
            currentIndex,
            maxWidth: maxWidth,
          ),
        ),
      ),
    );
  }

  Widget _buildCue(
    BuildContext context,
    PlaybackController controller,
    SubtitleDocument lyric,
    int index,
    int currentIndex, {
    required double maxWidth,
  }) {
    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    final params = _params;
    final cue = lyric.cues[index];
    final active = index == currentIndex;
    final nextStart = index + 1 < lyric.cues.length
        ? lyric.cues[index + 1].start
        : null;
    final showProgress =
        params.showCueProgress &&
        active &&
        nextStart != null &&
        nextStart > cue.start;
    final baseStyle = theme.textTheme.bodyLarge ?? const TextStyle();
    final visualFollowing = _following && !_previewTimestamps;
    final activeColor = params.activeOpacity >= 0.999
        ? colors.foreground
        : colors.foreground.withValues(
            alpha: colors.foreground.a * params.activeOpacity,
          );
    final inactiveAlpha = params.resolvedInactiveOpacity(
      following: visualFollowing,
      isDark: colors.isDark,
    );
    final inactiveColor =
        params.inactiveOpacityFollowing ==
                _styleDefaults.inactiveOpacityFollowing &&
            params.inactiveOpacityScrollingOverride == null
        ? colors.lyricFullInactive(visualFollowing)
        : colors.foreground.withValues(
            alpha: colors.foreground.a * inactiveAlpha,
          );
    final activeTextStyle = baseStyle.copyWith(
      color: activeColor,
      fontSize: params.activeFontSize,
      height: params.lineHeight,
      fontWeight: params.activeFontWeight,
      letterSpacing: params.effectiveLetterSpacing,
      shadows: null,
    );
    final textStyle = active
        ? activeTextStyle
        : baseStyle.copyWith(
            color: inactiveColor,
            fontSize: params.inactiveFontSize,
            height: params.lineHeight,
            fontWeight: params.inactiveFontWeight,
            letterSpacing: params.effectiveLetterSpacing,
            shadows: null,
          );

    // 最大字体样式（取激活/非激活较大者）：用于预先计算稳定的标点小句换行位置，
    // 切换激活/未激活时绝不改变换行位置。
    final wrapMaxStyle = baseStyle.copyWith(
      color: activeColor,
      fontSize: math.max(params.activeFontSize, params.inactiveFontSize),
      height: params.lineHeight,
      fontWeight: params.activeFontWeightValue >= params.inactiveFontWeightValue
          ? params.activeFontWeight
          : params.inactiveFontWeight,
      letterSpacing: params.effectiveLetterSpacing,
      shadows: null,
    );
    final availableWidth = math.max(1.0, maxWidth - params.horizontalInset * 2);
    final wrappedLines = _wrapCache.wrap(
      cue.text,
      maxStyle: wrapMaxStyle,
      maxWidth: availableWidth,
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
      clauseWrap: params.useClauseWrapping,
    );

    final cueTimeColor = params.cueTimeOpacityOverride == null
        ? colors.lyricCueTime
        : colors.foreground.withValues(
            alpha:
                colors.foreground.a *
                params.resolvedCueTimeOpacity(isDark: colors.isDark),
          );
    final progressBgColor =
        params.progressBgOpacity == _styleDefaults.progressBgOpacity
        ? colors.lyricProgressBg
        : colors.foreground.withValues(
            alpha: colors.foreground.a * params.progressBgOpacity,
          );
    final collapseDuration = Duration(milliseconds: params.collapseDurationMs);

    return Semantics(
      label: cue.text,
      button: true,
      child: GestureDetector(
        key: ValueKey<String>('lyrics-line-$index'),
        behavior: HitTestBehavior.opaque,
        onTap: () => unawaited(controller.seek(cue.start)),
        child: Padding(
          padding: EdgeInsets.only(
            left: 0,
            right: 0,
            top: params.cueVerticalPadding,
            bottom: params.cueVerticalPadding,
          ),
          // 以整句为单位执行上下边界缩小与淡化，避免单句折行后多行过渡不一致。
          child: LyricEdgeLine(
            key: ValueKey<String>('lyrics-cue-edge-$index'),
            edgeZoneRatio: params.edgeZoneRatio,
            edgeZoneMaxHeight: params.edgeZoneMaxHeight,
            edgeMinScale: params.edgeMinScale,
            edgeMinOpacity: params.edgeMinOpacity,
            tolerant: widget.isLandscape,
            minEdgeFactor: (active && visualFollowing && widget.isLandscape)
                ? 0.85
                : 0.0,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    AnimatedDefaultTextStyle(
                      duration: Duration(
                        milliseconds: params.switchStyleDurationMs,
                      ),
                      curve: Curves.easeOutCubic,
                      style: textStyle,
                      textAlign: TextAlign.left,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (var row = 0; row < wrappedLines.length; row++)
                            KeyedSubtree(
                              key: ValueKey<String>(
                                'lyrics-line-$index-row-$row',
                              ),
                              child: AnimatedScale(
                                scale: active ? 1.0 : params.inactiveScale,
                                alignment: Alignment.centerLeft,
                                duration: Duration(
                                  milliseconds: params.switchScaleDurationMs,
                                ),
                                curve: Curves.easeOutCubic,
                                child: Text(
                                  wrappedLines[row],
                                  textAlign: TextAlign.left,
                                  softWrap: true,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    _SmoothCollapse(
                      visible: showProgress,
                      duration: collapseDuration,
                      child: Padding(
                        padding: EdgeInsets.only(top: params.progressTopGap),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(2),
                          child: SizedBox(
                            width: params.progressWidth,
                            child: _SmoothLineProgress(
                              controller: controller,
                              cue: cue,
                              nextStart: nextStart,
                              color: theme.colorScheme.primary,
                              backgroundColor: progressBgColor,
                              minHeight: params.progressHeight,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                // 时间戳零占位浮放在句文本上方留白中，不参与行间距与滚动高度计算，
                // 避免起滑/恢复跟随时词条高度变化导致手指下歌词相对位移。
                Positioned(
                  left: 0,
                  top: 0,
                  child: FractionalTranslation(
                    translation: const Offset(0, -1),
                    child: _SmoothCollapse(
                      visible: !visualFollowing,
                      duration: collapseDuration,
                      collapseHeight: false,
                      child: IgnorePointer(
                        child: Padding(
                          padding: EdgeInsets.only(
                            bottom: params.cueTimeBottomGap,
                          ),
                          child: Text(
                            FormatUtils.duration(cue.start),
                            key: ValueKey<String>('lyrics-cue-time-$index'),
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: cueTimeColor,
                              fontSize: params.cueTimeFontSizeOverride,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPlain(
    BuildContext context,
    PlaybackController controller,
    SubtitleDocument lyric, {
    required double maxWidth,
  }) {
    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    final params = _params;
    final plainColor = params.plainOpacityOverride == null
        ? colors.lyricPlain
        : colors.foreground.withValues(
            alpha:
                colors.foreground.a *
                params.resolvedPlainOpacity(isDark: colors.isDark),
          );
    final plainStyle = (theme.textTheme.bodyLarge ?? const TextStyle())
        .copyWith(
          color: plainColor,
          fontSize: params.inactiveFontSize,
          height: params.lineHeight,
          fontWeight: params.inactiveFontWeight,
          letterSpacing: params.effectiveLetterSpacing,
          shadows: null,
        );
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    final availableWidth = math.max(1.0, maxWidth - params.horizontalInset * 2);
    final topPadding = params.listTopPadding == _styleDefaults.listTopPadding
        ? (widget.isLandscape ? params.listTopPadding : 10.0)
        : params.listTopPadding;
    return ListView.builder(
      padding: EdgeInsets.only(
        left: params.horizontalInset,
        right: params.horizontalInset,
        top: topPadding,
        bottom: params.listBottomPadding,
      ),
      itemCount: lyric.cues.length,
      itemBuilder: (context, index) {
        final cue = lyric.cues[index];
        final wrappedLines = _wrapCache.wrap(
          cue.text,
          maxStyle: plainStyle,
          maxWidth: availableWidth,
          textScaler: textScaler,
          textDirection: textDirection,
          clauseWrap: params.useClauseWrapping,
        );
        return Semantics(
          label: cue.text,
          button: true,
          child: GestureDetector(
            key: ValueKey<String>('lyrics-line-$index'),
            behavior: HitTestBehavior.opaque,
            onTap: () => unawaited(controller.seek(cue.start)),
            child: Padding(
              padding: EdgeInsets.symmetric(
                vertical: params.cueVerticalPadding,
              ),
              child: LyricEdgeLine(
                key: ValueKey<String>('lyrics-cue-edge-$index'),
                edgeZoneRatio: params.edgeZoneRatio,
                edgeZoneMaxHeight: params.edgeZoneMaxHeight,
                edgeMinScale: params.edgeMinScale,
                edgeMinOpacity: params.edgeMinOpacity,
                tolerant: widget.isLandscape,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var row = 0; row < wrappedLines.length; row++)
                      KeyedSubtree(
                        key: ValueKey<String>('lyrics-line-$index-row-$row'),
                        child: Text(
                          wrappedLines[row],
                          textAlign: TextAlign.left,
                          softWrap: true,
                          style: plainStyle,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildEmpty(BuildContext context) {
    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    return Center(
      child: Text(
        '暂无歌词',
        style: theme.textTheme.bodyMedium?.copyWith(
          color: colors.foregroundFaint,
        ),
      ),
    );
  }
}

/// 单句歌词上下边界过渡包装器：以整句（单句）为单位，在靠近歌词视口上下边界时
/// 对该句整体做左锚定缩小与淡化（不再按单行拆分过渡，也不用 ShaderMask 截断文字）。
class LyricEdgeLine extends StatelessWidget {
  const LyricEdgeLine({
    super.key,
    required this.child,
    this.edgeZoneRatio = 0.18,
    this.edgeZoneMaxHeight = 76.0,
    this.edgeMinScale = 0.92,
    this.edgeMinOpacity = 0.0,
    this.tolerant = false,
    this.minEdgeFactor = 0.0,
  });

  final Widget child;
  final double edgeZoneRatio;
  final double edgeZoneMaxHeight;
  final double edgeMinScale;
  final double edgeMinOpacity;

  /// 是否启用窄垂直视口（如横屏模式）的宽容边界判定：限制上下过渡区最大占比，
  /// 并以接近句中线的位置判定边界距离，防止窄屏下非边缘/多行歌词过早淡出。
  final bool tolerant;

  /// 当 `tolerant` 或横屏场景需要保底当前句可读性时的最小过渡因子下限（0..1）。
  final double minEdgeFactor;

  @override
  Widget build(BuildContext context) {
    return _LyricEdgeLineRenderWidget(
      scrollPosition: Scrollable.maybeOf(context)?.position,
      edgeZoneRatio: edgeZoneRatio,
      edgeZoneMaxHeight: edgeZoneMaxHeight,
      edgeMinScale: edgeMinScale,
      edgeMinOpacity: edgeMinOpacity,
      tolerant: tolerant,
      minEdgeFactor: minEdgeFactor,
      child: child,
    );
  }
}

class _LyricEdgeLineRenderWidget extends SingleChildRenderObjectWidget {
  const _LyricEdgeLineRenderWidget({
    required this.scrollPosition,
    required this.edgeZoneRatio,
    required this.edgeZoneMaxHeight,
    required this.edgeMinScale,
    required this.edgeMinOpacity,
    required this.tolerant,
    required this.minEdgeFactor,
    required super.child,
  });

  final ScrollPosition? scrollPosition;
  final double edgeZoneRatio;
  final double edgeZoneMaxHeight;
  final double edgeMinScale;
  final double edgeMinOpacity;
  final bool tolerant;
  final double minEdgeFactor;

  @override
  RenderLyricEdgeLine createRenderObject(BuildContext context) =>
      RenderLyricEdgeLine(
        scrollPosition: scrollPosition,
        edgeZoneRatio: edgeZoneRatio,
        edgeZoneMaxHeight: edgeZoneMaxHeight,
        edgeMinScale: edgeMinScale,
        edgeMinOpacity: edgeMinOpacity,
        tolerant: tolerant,
        minEdgeFactor: minEdgeFactor,
      );

  @override
  void updateRenderObject(
    BuildContext context,
    RenderLyricEdgeLine renderObject,
  ) {
    renderObject
      ..scrollPosition = scrollPosition
      ..edgeZoneRatio = edgeZoneRatio
      ..edgeZoneMaxHeight = edgeZoneMaxHeight
      ..edgeMinScale = edgeMinScale
      ..edgeMinOpacity = edgeMinOpacity
      ..tolerant = tolerant
      ..minEdgeFactor = minEdgeFactor;
  }
}

/// 按单句距视口上下边界的位置实时计算缩小与淡化的 [RenderProxyBox]。
///
/// 仅在滚动监听中触发 `markNeedsPaint`，不触发整树 `setState` 与重新布局。
class RenderLyricEdgeLine extends RenderProxyBox {
  RenderLyricEdgeLine({
    ScrollPosition? scrollPosition,
    double edgeZoneRatio = 0.18,
    double edgeZoneMaxHeight = 76.0,
    double edgeMinScale = 0.92,
    double edgeMinOpacity = 0.0,
    bool tolerant = false,
    double minEdgeFactor = 0.0,
  }) : _scrollPosition = scrollPosition,
       _edgeZoneRatio = edgeZoneRatio,
       _edgeZoneMaxHeight = edgeZoneMaxHeight,
       _edgeMinScale = edgeMinScale,
       _edgeMinOpacity = edgeMinOpacity,
       _tolerant = tolerant,
       _minEdgeFactor = minEdgeFactor;

  ScrollPosition? _scrollPosition;
  double _edgeZoneRatio;
  double _edgeZoneMaxHeight;
  double _edgeMinScale;
  double _edgeMinOpacity;
  bool _tolerant;
  double _minEdgeFactor;
  final LayerHandle<TransformLayer> _transformLayer =
      LayerHandle<TransformLayer>();
  final LayerHandle<OpacityLayer> _opacityLayer = LayerHandle<OpacityLayer>();

  double _lastEdgeFactor = 1.0;
  double _lastScale = 1.0;
  double _lastOpacity = 1.0;

  /// 供测试验证当前行的边界过渡因子（0=边界完全隐去，1=视口内部正常显示）。
  @visibleForTesting
  double get debugEdgeFactor => _lastEdgeFactor;

  /// 供测试验证当前行边界缩放比。
  @visibleForTesting
  double get debugScale => _lastScale;

  /// 供测试验证当前行边界不透明度。
  @visibleForTesting
  double get debugOpacity => _lastOpacity;

  ScrollPosition? get scrollPosition => _scrollPosition;

  set scrollPosition(ScrollPosition? value) {
    if (identical(_scrollPosition, value)) return;
    if (attached) {
      _scrollPosition?.removeListener(_handleScroll);
    }
    _scrollPosition = value;
    if (attached) {
      _scrollPosition?.addListener(_handleScroll);
      markNeedsPaint();
    }
  }

  set edgeZoneRatio(double value) {
    if (_edgeZoneRatio == value) return;
    _edgeZoneRatio = value;
    markNeedsPaint();
  }

  set edgeZoneMaxHeight(double value) {
    if (_edgeZoneMaxHeight == value) return;
    _edgeZoneMaxHeight = value;
    markNeedsPaint();
  }

  set edgeMinScale(double value) {
    if (_edgeMinScale == value) return;
    _edgeMinScale = value;
    markNeedsPaint();
  }

  set edgeMinOpacity(double value) {
    if (_edgeMinOpacity == value) return;
    _edgeMinOpacity = value;
    markNeedsPaint();
  }

  set tolerant(bool value) {
    if (_tolerant == value) return;
    _tolerant = value;
    markNeedsPaint();
  }

  set minEdgeFactor(double value) {
    final clamped = value.clamp(0.0, 1.0);
    if (_minEdgeFactor == clamped) return;
    _minEdgeFactor = clamped;
    markNeedsPaint();
  }

  void _handleScroll() {
    if (attached) {
      markNeedsPaint();
    }
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _scrollPosition?.addListener(_handleScroll);
  }

  @override
  void detach() {
    _scrollPosition?.removeListener(_handleScroll);
    super.detach();
  }

  @override
  void dispose() {
    _transformLayer.layer = null;
    _opacityLayer.layer = null;
    super.dispose();
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    var edgeFactor = 1.0;
    final pos = _scrollPosition;
    final RenderObject? viewport = RenderAbstractViewport.maybeOf(this);
    if (pos != null &&
        pos.hasContentDimensions &&
        viewport is RenderBox &&
        viewport.attached &&
        viewport.hasSize &&
        hasSize) {
      final viewportHeight = viewport.size.height;
      if (viewportHeight > 0 && _edgeZoneRatio > 0 && _edgeZoneMaxHeight > 0) {
        final effectiveMaxHeight = _tolerant
            ? math.min(_edgeZoneMaxHeight, viewportHeight * 0.20)
            : _edgeZoneMaxHeight;
        final edgeMinHeight = _tolerant
            ? math.min(10.0, effectiveMaxHeight)
            : math.min(28.0, effectiveMaxHeight);
        final edgeZone = (viewportHeight * _edgeZoneRatio).clamp(
          edgeMinHeight,
          math.max(edgeMinHeight, effectiveMaxHeight),
        );
        final lineTop = localToGlobal(Offset.zero, ancestor: viewport).dy;
        final lineBottom = lineTop + size.height;
        final midY = (lineTop + lineBottom) * 0.5;
        final judgeTop = _tolerant
            ? ui.lerpDouble(lineTop, midY, 0.40)!
            : lineTop;
        final judgeBottom = _tolerant
            ? ui.lerpDouble(lineBottom, midY, 0.40)!
            : lineBottom;

        // 顶部边界：列表位于最顶（pixels == 0）时首行不淡化，向下滚动后渐进启用顶部过渡。
        final topScrollFactor = (pos.pixels / edgeZone).clamp(0.0, 1.0);
        final rawTop = (judgeTop / edgeZone).clamp(0.0, 1.0);
        final topFactor = 1.0 - (1.0 - rawTop) * topScrollFactor;

        // 底部边界：已滚动到底或全篇可一屏展示时不淡化尾行，下方仍有内容时启用底部过渡。
        final remaining = math.max(0.0, pos.maxScrollExtent - pos.pixels);
        final bottomScrollFactor = (remaining / edgeZone).clamp(0.0, 1.0);
        final rawBottom = ((viewportHeight - judgeBottom) / edgeZone).clamp(
          0.0,
          1.0,
        );
        final bottomFactor = 1.0 - (1.0 - rawBottom) * bottomScrollFactor;

        edgeFactor = math
            .max(_minEdgeFactor, math.min(topFactor, bottomFactor))
            .clamp(0.0, 1.0);
      }
    }

    _lastEdgeFactor = edgeFactor;
    if (edgeFactor >= 0.999) {
      _lastScale = 1.0;
      _lastOpacity = 1.0;
      _transformLayer.layer = null;
      _opacityLayer.layer = null;
      super.paint(context, offset);
      return;
    }

    // smoothstep 曲线：进入边缘区平缓起始，触及视口边前平滑缩小并淡出。
    final curved = edgeFactor * edgeFactor * (3.0 - 2.0 * edgeFactor);
    final scale = ui.lerpDouble(_edgeMinScale, 1.0, curved)!;
    final opacity = ui
        .lerpDouble(_edgeMinOpacity, 1.0, curved)!
        .clamp(0.0, 1.0);
    _lastScale = scale;
    _lastOpacity = opacity;

    final alpha = (opacity * 255).round().clamp(0, 255);
    if (alpha == 0) {
      _transformLayer.layer = null;
      _opacityLayer.layer = null;
      return;
    }

    // 左边缘中点锚定缩放（x 恒贴齐左缘，不破坏标题与歌词左对齐）。
    final anchorY = size.height / 2;
    final transform = Matrix4.identity()
      ..setEntry(0, 0, scale)
      ..setEntry(1, 1, scale)
      ..setEntry(1, 3, anchorY * (1.0 - scale));

    _transformLayer.layer = context.pushTransform(
      needsCompositing,
      offset,
      transform,
      (innerContext, innerOffset) {
        _opacityLayer.layer = innerContext.pushOpacity(
          innerOffset,
          alpha,
          super.paint,
          oldLayer: _opacityLayer.layer,
        );
      },
      oldLayer: _transformLayer.layer,
    );
  }
}

/// 显隐平滑过渡容器：支持当前句进度条的垂直展开/收起，以及浮放时间戳的无高度淡入淡出。
class _SmoothCollapse extends StatefulWidget {
  const _SmoothCollapse({
    required this.visible,
    required this.child,
    this.duration = const Duration(milliseconds: 220),
    this.collapseHeight = true,
  });

  final bool visible;
  final Widget child;
  final Duration duration;
  final bool collapseHeight;

  @override
  State<_SmoothCollapse> createState() => _SmoothCollapseState();
}

class _SmoothCollapseState extends State<_SmoothCollapse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: widget.visible ? 1.0 : 0.0,
  );
  Widget? _cachedChild;

  @override
  void initState() {
    super.initState();
    if (widget.visible) {
      _cachedChild = widget.child;
    }
    _controller.addStatusListener(_onStatus);
  }

  @override
  void didUpdateWidget(covariant _SmoothCollapse oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.duration != oldWidget.duration) {
      _controller.duration = widget.duration;
    }
    if (widget.visible) {
      _cachedChild = widget.child;
    }
    if (widget.visible != oldWidget.visible) {
      final disableAnim = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
      if (disableAnim) {
        _controller.value = widget.visible ? 1.0 : 0.0;
        if (!widget.visible) _cachedChild = null;
      } else if (widget.visible) {
        _controller.forward();
      } else {
        _controller.reverse();
      }
    }
  }

  void _onStatus(AnimationStatus status) {
    if (status == AnimationStatus.dismissed && !widget.visible && mounted) {
      setState(() => _cachedChild = null);
    }
  }

  @override
  void dispose() {
    _controller.removeStatusListener(_onStatus);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.visible && _controller.isDismissed) {
      return const SizedBox.shrink();
    }
    final child = _cachedChild;
    if (child == null) return const SizedBox.shrink();
    return AnimatedBuilder(
      animation: _controller,
      child: child,
      builder: (context, builtChild) {
        final t = Curves.easeOutCubic.transform(
          _controller.value.clamp(0.0, 1.0),
        );
        if (!widget.collapseHeight) {
          return Transform.translate(
            offset: Offset(0, -3.0 * (1.0 - t)),
            child: Opacity(opacity: t, child: builtChild),
          );
        }
        return ClipRect(
          child: Align(
            alignment: Alignment.topLeft,
            heightFactor: t,
            child: Opacity(opacity: t, child: builtChild),
          ),
        );
      },
    );
  }
}

/// 当前行进度条：以 Ticker 在帧间平滑推进，避免随播放器位置回调跳动。
class _SmoothLineProgress extends StatefulWidget {
  const _SmoothLineProgress({
    required this.controller,
    required this.cue,
    required this.nextStart,
    required this.color,
    required this.backgroundColor,
    this.minHeight = 2.0,
  });

  final PlaybackController controller;
  final SubtitleCue cue;
  final Duration? nextStart;
  final Color color;
  final Color backgroundColor;
  final double minHeight;

  @override
  State<_SmoothLineProgress> createState() => _SmoothLineProgressState();
}

class _SmoothLineProgressState extends State<_SmoothLineProgress>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final Stopwatch _watch = Stopwatch();
  Duration _anchorPosition = Duration.zero;
  Duration? _cueStart;
  Duration _lastRawPosition = Duration.zero;
  bool _buffering = false;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_onTick);
    widget.controller.positionListenable.addListener(_onPositionChanged);
    _resync(force: true);
  }

  @override
  void didUpdateWidget(covariant _SmoothLineProgress oldWidget) {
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
    widget.controller.positionListenable.removeListener(_onPositionChanged);
    _ticker.dispose();
    _watch.stop();
    super.dispose();
  }

  void _onPositionChanged() {
    if (mounted) setState(() {});
  }

  void _onTick(Duration _) {
    if (mounted) setState(() {});
  }

  void _startTicker() {
    if (!_ticker.isActive) _ticker.start();
  }

  void _stopTicker() {
    if (_ticker.isActive) _ticker.stop();
  }

  /// 把本地平滑时钟与播放器位置对齐（切行/暂停/拖动进度时强制对齐）。
  ///
  /// 缓冲（isBuffering/isLoading）或位置回退/大跳变时冻结进度，避免进度条
  /// 随播放器位置回调来回跳动；缓冲结束后再重新锚定到真实位置。
  void _resync({bool force = false}) {
    final controller = widget.controller;
    final position = controller.position;
    final playing = controller.isPlaying;
    final buffering = controller.isBuffering || controller.isLoading;
    final cueChanged = _cueStart != widget.cue.start;
    if (cueChanged) _cueStart = widget.cue.start;

    final predicted = _anchorPosition + _watch.elapsed;
    final regressed = position < _lastRawPosition;
    final jumped =
        (position - predicted).abs() > const Duration(milliseconds: 1200);
    _lastRawPosition = position;

    if (buffering) {
      // 冻结：不推进本地时钟，也不跟随抖动的 position。
      _buffering = true;
      _watch.stop();
      _stopTicker();
      if (force || cueChanged) {
        _anchorPosition = position;
        _watch.reset();
      }
      return;
    }

    if (_buffering) {
      // 缓冲结束：以真实位置重新锚定，进度条从当前位置继续。
      _buffering = false;
      _anchorPosition = position;
      _watch.reset();
      if (playing) {
        _watch.start();
        _startTicker();
      } else {
        _stopTicker();
      }
      return;
    }

    if (force || cueChanged || !playing || regressed || jumped) {
      _anchorPosition = position;
      _watch.reset();
      if (playing) {
        _watch.start();
        _startTicker();
      } else {
        _stopTicker();
      }
      return;
    }

    final drift = (position - predicted).abs();
    if (drift > const Duration(milliseconds: 400)) {
      // 位置跳变（seek / 播放速率变化）：重新锚定，避免进度条漂移。
      _anchorPosition = position;
      _watch
        ..reset()
        ..start();
    }
    if (playing) _startTicker();
  }

  double _progress() {
    final next = widget.nextStart;
    if (next == null) return 0;
    final span = (next - widget.cue.start).inMilliseconds;
    if (span <= 0) return 0;
    final position = _anchorPosition + _watch.elapsed;
    return ((position - widget.cue.start).inMilliseconds / span).clamp(
      0.0,
      1.0,
    );
  }

  @override
  Widget build(BuildContext context) {
    _resync();
    return RepaintBoundary(
      child: LinearProgressIndicator(
        value: _progress(),
        minHeight: widget.minHeight,
        backgroundColor: widget.backgroundColor,
        color: widget.color,
      ),
    );
  }
}

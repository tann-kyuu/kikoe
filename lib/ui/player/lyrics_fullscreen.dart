import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart' show Ticker;

import '../../core/utils/format_utils.dart';
import '../../core/utils/subtitle_parser.dart';
import '../../state/playback/playback_controller.dart';
import 'lyric_line_wrapper.dart';
import 'player_colors.dart';

/// 歌词模式主区域：左对齐（与标题行左缘一致）、按标点小句及最大字号稳定换行、
/// 上下边界按视觉行单位缩小与淡化、自由滑动时时间置于对应行上方并带平滑位移动画。
///
/// - 进入歌词模式后**立即跟随滚动**到当前行（列表懒加载时自动向下扫描）；
/// - 点击歌词行 → seek（无 Material 水波纹）；
/// - 自由滑动后停止跟随，对应时间平滑展开显示在每句歌词上方；**4 秒无任何操作自动恢复跟随**；
/// - 当前行下方细进度条平滑展开/收起，展示「当前行 → 下一行」的时间进度；
/// - 无歌词时只显示极简空态，不提供生成 ASR 的入口。
class FullLyricsView extends StatefulWidget {
  const FullLyricsView({super.key, required this.controller});

  final PlaybackController controller;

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
  });

  final int cueIndex;
  final double pixels;
  final double avgCueHeight;
}

class _FullLyricsViewState extends State<FullLyricsView> {
  /// 按歌词文档实例记忆最近一次已对齐的滚动位置：从封面页切回歌词页时直接以
  /// 上次位置（或按行高推算的位置）初始化滚动偏移，避免先落到顶部再抽动滚动。
  static final Expando<_LyricScrollMemo> _scrollMemos =
      Expando<_LyricScrollMemo>('kikoe_lyric_scroll_memo');

  static const double _defaultCueHeight = 54.0;
  static const double _defaultInitialLead = 200.0;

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

  /// 自由滚动后「无操作 4 秒自动恢复跟随」的计时器。
  Timer? _followResumeTimer;

  @override
  void initState() {
    super.initState();
    final lyric = widget.controller.lyric;
    final initialOffset = _initialScrollOffsetFor(
      lyric,
      widget.controller.position,
    );
    _scrollController = ScrollController(initialScrollOffset: initialOffset);
    widget.controller.positionListenable.addListener(_onPositionChanged);
  }

  static double _initialScrollOffsetFor(
    SubtitleDocument? lyric,
    Duration position,
  ) {
    if (lyric == null || !lyric.isSynced || lyric.cues.isEmpty) return 0.0;
    final index = lyric.indexAt(position);
    if (index <= 0) return 0.0;
    final memo = _scrollMemos[lyric];
    if (memo != null) {
      if (memo.cueIndex == index) {
        return math.max(0.0, memo.pixels);
      }
      return math.max(
        0.0,
        memo.pixels + (index - memo.cueIndex) * memo.avgCueHeight,
      );
    }
    return math.max(0.0, index * _defaultCueHeight - _defaultInitialLead);
  }

  void _saveScrollMemo(SubtitleDocument lyric, int cueIndex) {
    if (!lyric.isSynced || cueIndex < 0 || !_scrollController.hasClients) {
      return;
    }
    final pos = _scrollController.position;
    if (!pos.hasContentDimensions || !pos.hasViewportDimension) return;
    final prevAvg = _scrollMemos[lyric]?.avgCueHeight ?? _defaultCueHeight;
    final avgHeight = cueIndex > 0 && pos.pixels > 0
        ? ((pos.pixels + pos.viewportDimension * 0.45) / cueIndex).clamp(
            32.0,
            140.0,
          )
        : prevAvg;
    _scrollMemos[lyric] = _LyricScrollMemo(
      cueIndex: cueIndex,
      pixels: pos.pixels,
      avgCueHeight: avgHeight,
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
  }

  @override
  void dispose() {
    final lyric = _lastLyric;
    if (lyric != null &&
        _following &&
        _hasInitialPositioned &&
        _lastFollowIndex >= 0 &&
        _scrollController.hasClients &&
        !_scrollController.position.isScrollingNotifier.value) {
      _saveScrollMemo(lyric, _lastFollowIndex);
    }
    widget.controller.positionListenable.removeListener(_onPositionChanged);
    _followResumeTimer?.cancel();
    _followResumeTimer = null;
    _scrollController.dispose();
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
    if (!mounted || !_following) {
      _pendingFollowIndex = -1;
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
          alignment: 0.45,
          duration: Duration.zero,
        );
        _saveScrollMemo(lyric, index);
        return;
      }
      unawaited(
        Scrollable.ensureVisible(
          itemContext,
          alignment: 0.45,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        ).whenComplete(() {
          if (mounted && _following && identical(_lastLyric, lyric)) {
            _saveScrollMemo(lyric, index);
          }
        }),
      );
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
            if (!mounted) return;
            WidgetsBinding.instance.addPostFrameCallback(
              (_) => _performFollow(index),
            );
          }),
    );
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
        // 左内边距清零，确保歌词文本左缘与标题行严格对齐。
        padding: const EdgeInsets.only(left: 0, right: 0, top: 8, bottom: 24),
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
    final cue = lyric.cues[index];
    final active = index == currentIndex;
    final nextStart = index + 1 < lyric.cues.length
        ? lyric.cues[index + 1].start
        : null;
    final showProgress = active && nextStart != null && nextStart > cue.start;
    final baseStyle = theme.textTheme.bodyLarge ?? const TextStyle();
    // 最大字体样式（激活态）：用于预先计算稳定的标点小句换行位置，
    // 切换激活/未激活时绝不改变换行位置。
    final maxTextStyle = baseStyle.copyWith(
      color: colors.foreground,
      fontSize: 19,
      height: 1.4,
      fontWeight: FontWeight.w700,
      shadows: null,
    );
    final textStyle = active
        ? maxTextStyle
        : baseStyle.copyWith(
            color: colors.lyricFullInactive(_following),
            fontSize: 17.5,
            height: 1.4,
            fontWeight: FontWeight.w600,
            shadows: null,
          );

    final wrappedLines = _wrapCache.wrap(
      cue.text,
      maxStyle: maxTextStyle,
      maxWidth: maxWidth,
      textScaler: MediaQuery.textScalerOf(context),
      textDirection: Directionality.of(context),
    );

    return Semantics(
      label: cue.text,
      button: true,
      child: GestureDetector(
        key: ValueKey<String>('lyrics-line-$index'),
        behavior: HitTestBehavior.opaque,
        onTap: () => unawaited(controller.seek(cue.start)),
        child: Padding(
          padding: const EdgeInsets.only(left: 0, right: 0, top: 9, bottom: 9),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              // 自由滑动时将对应时间显示在该行歌词上方，通过平滑高度/透明度过渡避免文字突变跳动。
              _SmoothCollapse(
                visible: !_following,
                child: LyricEdgeLine(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text(
                      FormatUtils.duration(cue.start),
                      key: ValueKey<String>('lyrics-cue-time-$index'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.lyricCueTime,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedDefaultTextStyle(
                duration: const Duration(milliseconds: 280),
                curve: Curves.easeOutCubic,
                style: textStyle,
                textAlign: TextAlign.left,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var row = 0; row < wrappedLines.length; row++)
                      LyricEdgeLine(
                        key: ValueKey<String>('lyrics-line-$index-row-$row'),
                        child: AnimatedScale(
                          scale: active ? 1.0 : 0.965,
                          alignment: Alignment.centerLeft,
                          duration: const Duration(milliseconds: 260),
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
                child: LyricEdgeLine(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(2),
                      child: SizedBox(
                        width: 150,
                        child: _SmoothLineProgress(
                          controller: controller,
                          cue: cue,
                          nextStart: nextStart,
                          color: theme.colorScheme.primary,
                          backgroundColor: colors.lyricProgressBg,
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
    final plainStyle = (theme.textTheme.bodyLarge ?? const TextStyle())
        .copyWith(
          color: colors.lyricPlain,
          fontSize: 17.5,
          height: 1.4,
          fontWeight: FontWeight.w600,
          shadows: null,
        );
    final textScaler = MediaQuery.textScalerOf(context);
    final textDirection = Directionality.of(context);
    return ListView.builder(
      padding: const EdgeInsets.only(left: 0, right: 0, top: 10, bottom: 24),
      itemCount: lyric.cues.length,
      itemBuilder: (context, index) {
        final cue = lyric.cues[index];
        final wrappedLines = _wrapCache.wrap(
          cue.text,
          maxStyle: plainStyle,
          maxWidth: maxWidth,
          textScaler: textScaler,
          textDirection: textDirection,
        );
        return Semantics(
          label: cue.text,
          button: true,
          child: GestureDetector(
            key: ValueKey<String>('lyrics-line-$index'),
            behavior: HitTestBehavior.opaque,
            onTap: () => unawaited(controller.seek(cue.start)),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var row = 0; row < wrappedLines.length; row++)
                    LyricEdgeLine(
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

/// 单行歌词上下边界过渡包装器：以单个视觉行为单位，在靠近歌词视口上下边界时
/// 对该行整体做左锚定缩小与淡化（不再用 ShaderMask 像素渐变截断文字）。
class LyricEdgeLine extends StatelessWidget {
  const LyricEdgeLine({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return _LyricEdgeLineRenderWidget(
      scrollPosition: Scrollable.maybeOf(context)?.position,
      child: child,
    );
  }
}

class _LyricEdgeLineRenderWidget extends SingleChildRenderObjectWidget {
  const _LyricEdgeLineRenderWidget({
    required this.scrollPosition,
    required super.child,
  });

  final ScrollPosition? scrollPosition;

  @override
  RenderLyricEdgeLine createRenderObject(BuildContext context) =>
      RenderLyricEdgeLine(scrollPosition: scrollPosition);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderLyricEdgeLine renderObject,
  ) {
    renderObject.scrollPosition = scrollPosition;
  }
}

/// 按行距视口上下边界的位置实时计算缩小与淡化的 [RenderProxyBox]。
///
/// 仅在滚动监听中触发 `markNeedsPaint`，不触发整树 `setState` 与重新布局。
class RenderLyricEdgeLine extends RenderProxyBox {
  RenderLyricEdgeLine({ScrollPosition? scrollPosition})
    : _scrollPosition = scrollPosition;

  ScrollPosition? _scrollPosition;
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
      if (viewportHeight > 0) {
        final edgeZone = (viewportHeight * 0.18).clamp(28.0, 76.0);
        final lineTop = localToGlobal(Offset.zero, ancestor: viewport).dy;
        final lineBottom = lineTop + size.height;

        // 顶部边界：列表位于最顶（pixels == 0）时首行不淡化，向下滚动后渐进启用顶部过渡。
        final topScrollFactor = (pos.pixels / edgeZone).clamp(0.0, 1.0);
        final rawTop = (lineTop / edgeZone).clamp(0.0, 1.0);
        final topFactor = 1.0 - (1.0 - rawTop) * topScrollFactor;

        // 底部边界：已滚动到底或全篇可一屏展示时不淡化尾行，下方仍有内容时启用底部过渡。
        final remaining = math.max(0.0, pos.maxScrollExtent - pos.pixels);
        final bottomScrollFactor = (remaining / edgeZone).clamp(0.0, 1.0);
        final rawBottom = ((viewportHeight - lineBottom) / edgeZone).clamp(
          0.0,
          1.0,
        );
        final bottomFactor = 1.0 - (1.0 - rawBottom) * bottomScrollFactor;

        edgeFactor = math.min(topFactor, bottomFactor).clamp(0.0, 1.0);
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

    // smoothstep 曲线：进入边缘区平缓起始，触及视口边前平滑缩小并完全淡出。
    final curved = edgeFactor * edgeFactor * (3.0 - 2.0 * edgeFactor);
    final scale = ui.lerpDouble(0.80, 1.0, curved)!;
    final opacity = curved.clamp(0.0, 1.0);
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

/// 垂直展开/收起平滑过渡容器：用于时间戳行与当前句进度条的出现/隐藏，
/// 确保歌词文字在上下位置变化时平滑滑动而不瞬间跳变；完全收起后移除子节点。
class _SmoothCollapse extends StatefulWidget {
  const _SmoothCollapse({required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  State<_SmoothCollapse> createState() => _SmoothCollapseState();
}

class _SmoothCollapseState extends State<_SmoothCollapse>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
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
  });

  final PlaybackController controller;
  final SubtitleCue cue;
  final Duration? nextStart;
  final Color color;
  final Color backgroundColor;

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
        minHeight: 2,
        backgroundColor: widget.backgroundColor,
        color: widget.color,
      ),
    );
  }
}

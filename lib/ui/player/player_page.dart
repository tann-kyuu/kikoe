import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide RepeatMode;
import 'package:flutter/services.dart'
    show HapticFeedback, SystemUiOverlayStyle;
import 'package:provider/provider.dart';

import '../../core/theme/app_theme.dart';
import '../../core/theme/glass.dart';
import '../../core/utils/format_utils.dart';
import '../../data/models/playback_marker.dart';
import '../../data/models/playback_track.dart';
import '../../data/models/work.dart';
import '../../services/translation/translation_models.dart';
import '../../state/app_settings.dart';
import '../../state/auth_state.dart';
import '../../state/playback/playback_controller.dart' hide RepeatMode;
import '../../state/playback/playback_controller.dart'
    as playback
    show RepeatMode;
import '../../state/playback_source_state.dart';
import '../../state/user_reviews_state.dart';
import '../common/states.dart';
import '../navigation/app_routes.dart';
import 'lyric_debug_tuner.dart';
import 'lyric_source_sheet.dart';
import 'lyrics_fullscreen.dart';
import 'marker_menu.dart';
import 'player_colors.dart';
import 'player_common.dart';
import 'player_cover_area.dart';
import 'player_lyrics_preview.dart';
import 'player_queue_list.dart';
import 'player_sheet_style.dart';
import 'player_system_ui.dart';
import 'player_translated_text.dart';
import 'sleep_timer_sheet.dart';

/// 全屏播放页：**固定单屏布局，不滚动**。
///
/// 结构（参考用户另一客户端）：
/// 顶栏[返回 | 作品名 | 分享 / 更多] → 封面（完整比例，左右 -10s/+10s，
/// 左下 CV）→ 曲目标题 → 次级控件行[定时 / A-B / 收藏 / 词] →
/// 进度条（缓冲 + A-B 标记 + 拖动预览）→ 主控件行[队列 / 上一首 /
/// 播放暂停 / 下一首 / 循环]。
///
/// 返回键层级（见 `AppBack`）：
/// - 播放页由 [AppRoutes.openPlayer] 推到**根 Navigator**，返回键只作用于
///   播放页本身，绝不会弹出压在下面的 AppShell 页面；
/// - 队列页 / 歌词页是播放页内部的视图（不是独立路由）：系统返回先收起它们，
///   收起后 `canPop` 变 true，下一次返回由根 Navigator 关闭播放页；
/// - 顶栏返回键 / 歌词页关闭键表达「退出播放页」，始终直接关闭播放页，
///   不经过内部视图的收起流程。
class PlayerPage extends StatefulWidget {
  const PlayerPage({super.key});

  /// 打开播放页时直接进入沉浸式播放列表（迷你播放器「播放列表」键使用）。
  static bool openQueueOnStart = false;

  @override
  State<PlayerPage> createState() => _PlayerPageState();
}

/// 更多菜单项。
enum _MoreAction { sleep, speed, volume, quality, mono, orientation }

/// 播放模式（列表单次 / 列表循环 / 单曲循环 / 列表随机）。
enum _QueueMode { once, all, one, shuffle }

_QueueMode _queueModeOf(PlaybackController controller) {
  if (controller.shuffleEnabled) return _QueueMode.shuffle;
  return switch (controller.repeatMode) {
    playback.RepeatMode.off => _QueueMode.once,
    playback.RepeatMode.all => _QueueMode.all,
    playback.RepeatMode.one => _QueueMode.one,
  };
}

IconData _queueModeIcon(_QueueMode mode) => switch (mode) {
  _QueueMode.once => Icons.playlist_play_rounded,
  _QueueMode.all => Icons.repeat_rounded,
  _QueueMode.one => Icons.repeat_one_rounded,
  _QueueMode.shuffle => Icons.shuffle_rounded,
};

String _queueModeLabel(_QueueMode mode) => switch (mode) {
  _QueueMode.once => '列表单次',
  _QueueMode.all => '列表循环',
  _QueueMode.one => '单曲循环',
  _QueueMode.shuffle => '列表随机',
};

Future<void> _cycleQueueMode(PlaybackController controller) async {
  final next = _QueueMode
      .values[(_queueModeOf(controller).index + 1) % _QueueMode.values.length];
  switch (next) {
    case _QueueMode.once:
      if (controller.shuffleEnabled) await controller.toggleShuffle();
      await controller.setRepeatMode(playback.RepeatMode.off);
    case _QueueMode.all:
      if (controller.shuffleEnabled) await controller.toggleShuffle();
      await controller.setRepeatMode(playback.RepeatMode.all);
    case _QueueMode.one:
      if (controller.shuffleEnabled) await controller.toggleShuffle();
      await controller.setRepeatMode(playback.RepeatMode.one);
    case _QueueMode.shuffle:
      if (!controller.shuffleEnabled) await controller.toggleShuffle();
      await controller.setRepeatMode(playback.RepeatMode.all);
  }
}

class _PlayerPageState extends State<PlayerPage>
    with SingleTickerProviderStateMixin {
  static const int _kPageQueue = 0;
  static const int _kPageCover = 1;
  static const int _kPageLyrics = 2;

  PlaybackController? _controller;
  String? _lastErrorShown;

  /// 竖屏横向分页索引：0=播放列表页（左），1=封面页（中），2=歌词页（右）。
  int _portraitPage = _kPageCover;

  /// 当前是否处于播放列表视图（竖屏与 `_portraitPage == _kPageQueue` 同步，横屏独立开关）。
  bool _queueMode = false;
  bool _targetImmersive = false;
  bool _appliedImmersive = false;
  bool _scheduledImmersiveSync = false;
  bool _hasOrientationOverride = false;
  bool _exiting = false;
  bool _debugTunerOpen = false;

  /// 竖屏三页横向无缝切换进度：0=播放列表页，1=封面页，2=歌词页。
  /// 背景与底部主控栏固定不动，页间采用「封面微幅视差淡化 + 目标页跟手滑入淡入」过渡。
  late final AnimationController _portraitPager;
  double _portraitDragStart = _kPageCover.toDouble();

  // 播放页下滑退出手势（独立通知，拖动时只移动位移层，不触发整页重建）。
  final ValueNotifier<({double offset, bool dragging})> _pageDrag =
      ValueNotifier<({double offset, bool dragging})>((
        offset: 0,
        dragging: false,
      ));

  @override
  void initState() {
    super.initState();
    if (PlayerPage.openQueueOnStart) {
      PlayerPage.openQueueOnStart = false;
      _portraitPage = _kPageQueue;
      _queueMode = true;
    }
    _portraitPager = AnimationController(
      vsync: this,
      lowerBound: _kPageQueue.toDouble(),
      upperBound: _kPageLyrics.toDouble(),
      value: _portraitPage.toDouble(),
      duration: const Duration(milliseconds: 260),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final controller = context.read<PlaybackController>();
    if (!identical(_controller, controller)) {
      _controller?.removeListener(_handleControllerEvent);
      _controller = controller;
      controller.addListener(_handleControllerEvent);
      // 进入页面时控制器可能已处于错误状态，补一次检查以弹出 SnackBar。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _handleControllerEvent();
      });
    }
  }

  void _handleControllerEvent() {
    final controller = _controller;
    if (controller == null || !mounted) return;
    if (controller.current == null) {
      // 队列清空后保留沉浸式队列页以展示空态；歌词页回到封面。
      if (_portraitPage == _kPageLyrics) {
        setState(() {
          _portraitPage = _kPageCover;
          _portraitPager.value = _kPageCover.toDouble();
        });
      }
    }
    final message = controller.errorMessage;
    if (controller.hasError && message != null && message != _lastErrorShown) {
      _lastErrorShown = message;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final messenger = ScaffoldMessenger.maybeOf(context);
        if (messenger == null) return;
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text(message),
              duration: const Duration(seconds: 5),
              action: SnackBarAction(
                label: '重试',
                onPressed: () => unawaited(controller.play()),
              ),
            ),
          );
      });
    }
    if (!controller.hasError) _lastErrorShown = null;
  }

  @override
  void dispose() {
    _exiting = true;
    _restoreImmersiveIfNeeded();
    LyricDebugTuner.instance.setPreviewTimestamps(false);
    _controller?.removeListener(_handleControllerEvent);
    _portraitPager.dispose();
    _pageDrag.dispose();
    super.dispose();
  }

  void _syncImmersiveLandscape(bool landscape) {
    _targetImmersive = landscape;
    if (_targetImmersive == _appliedImmersive || _scheduledImmersiveSync)
      return;
    _scheduledImmersiveSync = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduledImmersiveSync = false;
      if (!mounted || _exiting) return;
      if (_targetImmersive == _appliedImmersive) return;
      _appliedImmersive = _targetImmersive;
      unawaited(PlayerSystemUi.setImmersive(_appliedImmersive));
    });
  }

  void _restoreImmersiveIfNeeded() {
    _targetImmersive = false;
    _scheduledImmersiveSync = false;
    if (_appliedImmersive) {
      _appliedImmersive = false;
      unawaited(PlayerSystemUi.setImmersive(false));
    }
    if (_hasOrientationOverride) {
      _hasOrientationOverride = false;
      unawaited(PlayerSystemUi.setPreferredLandscape(null));
    }
  }

  void _animatePortraitTo(int targetPage) {
    final clamped = targetPage.clamp(_kPageQueue, _kPageLyrics);
    final nextQueue = clamped == _kPageQueue;
    final distance = (_portraitPager.value - clamped).abs();
    final duration = Duration(milliseconds: distance > 1.2 ? 320 : 260);
    if (_portraitPage != clamped || _queueMode != nextQueue) {
      setState(() {
        _portraitPage = clamped;
        _queueMode = nextQueue;
      });
    }
    unawaited(
      _portraitPager.animateTo(
        clamped.toDouble(),
        duration: duration,
        curve: Curves.easeOutCubic,
      ),
    );
  }

  void _onPortraitDragStart(DragStartDetails _, bool canSwipe) {
    if (!canSwipe) return;
    _portraitPager.stop();
    _portraitDragStart = _portraitPager.value;
  }

  void _onPortraitDragUpdate(
    DragUpdateDetails details,
    double width, {
    required bool canSwipe,
  }) {
    if (!canSwipe || width <= 0) return;
    final next = (_portraitPager.value - details.delta.dx / width).clamp(
      _kPageQueue.toDouble(),
      _kPageLyrics.toDouble(),
    );
    _portraitPager.value = next;
  }

  void _onPortraitDragEnd(double velocityX, {required bool canSwipe}) {
    if (!canSwipe) return;
    final current = _portraitPager.value;
    int target;
    if (velocityX < -450) {
      target = (current.floor() + 1).clamp(_kPageQueue, _kPageLyrics);
    } else if (velocityX > 450) {
      target = (current.ceil() - 1).clamp(_kPageQueue, _kPageLyrics);
    } else {
      final startIdx = _portraitDragStart.round().clamp(
        _kPageQueue,
        _kPageLyrics,
      );
      final delta = current - startIdx;
      if (delta.abs() >= 0.72) {
        target = current.round().clamp(_kPageQueue, _kPageLyrics);
      } else if (delta > 0.28) {
        target = (startIdx + 1).clamp(_kPageQueue, _kPageLyrics);
      } else if (delta < -0.28) {
        target = (startIdx - 1).clamp(_kPageQueue, _kPageLyrics);
      } else {
        target = startIdx;
      }
    }
    _animatePortraitTo(target);
  }

  void _openLyrics() {
    _animatePortraitTo(_kPageLyrics);
  }

  void _toggleDebugTuner() {
    setState(() {
      _debugTunerOpen = !_debugTunerOpen;
      if (!_debugTunerOpen) {
        LyricDebugTuner.instance.setPreviewTimestamps(false);
      }
    });
  }

  void _closeDebugTuner() {
    if (_debugTunerOpen) {
      setState(() => _debugTunerOpen = false);
    }
    LyricDebugTuner.instance.setPreviewTimestamps(false);
  }

  void _toggleQueueMode() {
    final media = MediaQuery.of(context);
    final isLandscape = _isLandscapeSize(media.size.width, media.size.height);
    if (isLandscape) {
      setState(() {
        _queueMode = !_queueMode;
        _portraitPage = _queueMode ? _kPageQueue : _kPageCover;
        _portraitPager.value = _portraitPage.toDouble();
      });
      return;
    }
    final target = _portraitPage == _kPageQueue ? _kPageCover : _kPageQueue;
    _animatePortraitTo(target);
  }

  /// 退出播放页（只关闭根 Navigator 上的播放页路由）。
  ///
  /// 播放页内部视图（队列 / 歌词）不是独立页面，顶栏返回与歌词页关闭按钮
  /// 都表达「退出播放页」，因此这里显式 `pop` 根 Navigator、绕过 [PopScope]
  /// 的内层收起逻辑；不会经由内部 Navigator 或 AppShell 页面处理。
  void _exitPlayerPage(BuildContext context) {
    _exiting = true;
    _restoreImmersiveIfNeeded();
    Navigator.of(context, rootNavigator: true).pop();
  }

  /// 系统返回：先回到封面页（收起播放列表页或歌词页），再让根 Navigator 关闭播放页。
  ///
  /// 回到封面页后 [PopScope.canPop] 变 true，返回事件不再被拦截，
  /// 下一次返回直接关闭播放页本身。
  void _handleSystemBack() {
    final media = MediaQuery.of(context);
    final isLandscape = _isLandscapeSize(media.size.width, media.size.height);
    if (isLandscape) {
      if (_queueMode) {
        setState(() {
          _queueMode = false;
          _portraitPage = _kPageCover;
          _portraitPager.value = _kPageCover.toDouble();
        });
      }
      return;
    }
    if (_portraitPage != _kPageCover) {
      _animatePortraitTo(_kPageCover);
    }
  }

  // ---------------------------------------------------------------------------
  // 页面下滑退出（配合 AppRoutes 的上滑进入路由）
  // ---------------------------------------------------------------------------

  Future<void> _endPageDrag(BuildContext context, double velocityY) async {
    final current = _pageDrag.value;
    final height = MediaQuery.sizeOf(context).height;
    final shouldPop = current.offset > height * 0.16 || velocityY > 700;
    if (!shouldPop) {
      _pageDrag.value = (offset: 0, dragging: false);
      return;
    }
    // 保持手指拖出的位移，交给路由反向动画继续下滑，避免回弹抖动。
    _pageDrag.value = (offset: current.offset, dragging: false);
    final navigator = Navigator.of(context);
    final popped = await navigator.maybePop();
    if (!popped && mounted) {
      _pageDrag.value = (offset: 0, dragging: false);
    }
  }

  static bool _isLandscapeSize(double width, double height) =>
      width > height && width >= 480;

  /// 计算横屏下避开摄像头挖孔与全面屏四角 R 角死区的安全内边距。
  ///
  /// 横屏沉浸式下系统状态栏与导航栏已隐藏，`media.padding` 仅保留物理挖孔安全区；
  /// 默认按横向充裕/纵向紧凑设置最小安全边距，并支持通过参数小窗独立覆盖。
  static EdgeInsets _landscapeSafeInsets(
    MediaQueryData media, {
    required bool tight,
    double? horizontalMarginOverride,
    double? topMarginOverride,
    double? bottomMarginOverride,
  }) {
    final defaultHoriz = media.size.width >= 600 ? 28.0 : 20.0;
    final minHoriz = horizontalMarginOverride ?? defaultHoriz;
    final minTop = topMarginOverride ?? (tight ? 8.0 : 12.0);
    final minBottom = bottomMarginOverride ?? (tight ? 10.0 : 14.0);
    return EdgeInsets.fromLTRB(
      math.max(media.padding.left, minHoriz),
      math.max(media.padding.top, minTop),
      math.max(media.padding.right, minHoriz),
      math.max(media.padding.bottom, minBottom),
    );
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final isLandscape = _isLandscapeSize(media.size.width, media.size.height);
    if (!_exiting) {
      _syncImmersiveLandscape(isLandscape);
    }

    final controller = context.watch<PlaybackController>();
    final track = controller.current;
    if (track == null && !_queueMode) {
      return PopScope(
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) return;
          _exiting = true;
          _restoreImmersiveIfNeeded();
        },
        child: Scaffold(
          appBar: AppBar(title: const Text('正在播放')),
          body: const Center(
            child: SingleChildScrollView(
              child: EmptyState(
                icon: Icons.music_note_rounded,
                title: '暂无播放内容',
                subtitle: '去作品详情页选择曲目开始播放',
              ),
            ),
          ),
        ),
      );
    }

    final tunerEnabled = context.select<AppSettings, bool>(
      (s) => s.lyricTunerEnabled,
    );
    final playerTheme = _playerTheme(context);
    final colors = PlayerColors(
      isDark: playerTheme.brightness == Brightness.dark,
      scheme: playerTheme.colorScheme,
    );

    late Widget body;
    if (isLandscape) {
      // 横屏全屏沉浸双栏：无顶部占位栏；切换播放列表时左侧封面与标题保持不动，
      // 仅右侧区域从「歌词 + 功能按键」平滑切换为队列列表。
      body = _buildLandscapeBody(
        context,
        controller,
        media: media,
        colors: colors,
      );
    } else {
      // 竖屏：播放列表页（左）| 封面页（中）| 歌词页（右）无缝滑动衔接，
      // 过渡采用「封面微幅视差淡化 + 目标页跟手滑入淡入」，底部播放列表按键平滑变色。
      body = SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxHeight < 650;
            return _buildPortraitPlayerBody(
              context,
              controller,
              compact: compact,
            );
          },
        ),
      );
    }

    final showDebugTunerOverlay =
        tunerEnabled &&
        _debugTunerOpen &&
        track != null &&
        (isLandscape
            ? !_queueMode
            : (_portraitPage == _kPageCover || _portraitPage == _kPageLyrics));
    final activeTunerScope = isLandscape
        ? (controller.hasLyric
              ? PlayerTunerScope.landscapeLyrics
              : PlayerTunerScope.landscapeLayout)
        : (_portraitPage == _kPageCover
              ? PlayerTunerScope.cover
              : PlayerTunerScope.lyrics);
    final content = Scaffold(
      backgroundColor: colors.scaffoldBackground,
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (track != null)
            PlayerBackground(track: track)
          else
            ColoredBox(color: colors.backgroundPlaceholder),
          body,
        ],
      ),
    );

    final hasInnerLayer = isLandscape
        ? _queueMode
        : _portraitPage != _kPageCover;
    // 始终保持相同的外层包裹结构，仅通过开关手势回调控制下滑退出，
    // 避免切换队列/歌词时重建下层 Scaffold、PlayerBackground 与 PageView。
    final dragChild = GestureDetector(
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: hasInnerLayer
          ? null
          : (_) {
              _pageDrag.value = (
                offset: _pageDrag.value.offset,
                dragging: true,
              );
            },
      onVerticalDragUpdate: hasInnerLayer
          ? null
          : (details) {
              final delta = details.delta.dy;
              final current = _pageDrag.value;
              if (delta <= 0 && current.offset <= 0) return;
              _pageDrag.value = (
                offset: math.max(0, current.offset + delta),
                dragging: true,
              );
            },
      onVerticalDragCancel: hasInnerLayer
          ? null
          : () => _endPageDrag(context, 0),
      onVerticalDragEnd: hasInnerLayer
          ? null
          : (details) => _endPageDrag(context, details.primaryVelocity ?? 0),
      child: content,
    );
    final page = ValueListenableBuilder<({double offset, bool dragging})>(
      valueListenable: _pageDrag,
      child: dragChild,
      builder: (context, drag, child) {
        final height = MediaQuery.sizeOf(context).height;
        return AnimatedSlide(
          offset: Offset(0, (drag.offset / height).clamp(0.0, 1.0)),
          duration: drag.dragging
              ? Duration.zero
              : const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          child: child,
        );
      },
    );
    // 调参浮窗放在 page 下滑手势容器之外，避免在封面页拖动浮窗时被外层下拉退出手势抢占。
    final overlayHost = Stack(
      fit: StackFit.expand,
      children: [
        page,
        if (showDebugTunerOverlay)
          LyricDebugTunerOverlay(
            isLandscape: isLandscape,
            activeScope: activeTunerScope,
            onClose: _closeDebugTuner,
          ),
      ],
    );
    // 播放页跟随应用明暗模式：暗色使用沉浸式暗色主题，浅色保留浅色主题与磨砂底色。
    final themed = AnnotatedRegion<SystemUiOverlayStyle>(
      value: colors.isDark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Theme(data: playerTheme, child: overlayHost),
    );

    // 系统返回键：先收起播放页内部视图（队列 → 竖屏歌词），再退出播放页。
    // 播放页压在根 Navigator 上，返回事件不可能作用到下面的 AppShell 页面。
    return PopScope(
      canPop: !hasInnerLayer,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          _exiting = true;
          _restoreImmersiveIfNeeded();
          return;
        }
        _handleSystemBack();
      },
      child: themed,
    );
  }

  /// 播放页主题：缓存深/浅主题并全局禁用播放器内控制按钮的 Material 水波纹。
  ThemeData? _cachedBaseTheme;
  ThemeData? _playerThemeCache;

  static const IconButtonThemeData _noRippleIconButtonTheme =
      IconButtonThemeData(
        style: ButtonStyle(
          splashFactory: NoSplash.splashFactory,
          overlayColor: WidgetStatePropertyAll<Color>(Colors.transparent),
        ),
      );

  ThemeData _playerTheme(BuildContext context) {
    final base = Theme.of(context);
    final cached = _playerThemeCache;
    if (cached != null && identical(_cachedBaseTheme, base)) {
      return cached;
    }
    final ThemeData theme;
    if (base.brightness == Brightness.light) {
      theme = base.copyWith(
        splashFactory: NoSplash.splashFactory,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        iconButtonTheme: _noRippleIconButtonTheme,
      );
    } else {
      final scheme = ColorScheme.fromSeed(
        seedColor: base.colorScheme.primary,
        brightness: Brightness.dark,
      );
      theme = ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: scheme,
        textTheme: base.textTheme,
        primaryTextTheme: base.primaryTextTheme,
        splashFactory: NoSplash.splashFactory,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        iconButtonTheme: _noRippleIconButtonTheme,
      );
    }
    _cachedBaseTheme = base;
    _playerThemeCache = theme;
    return theme;
  }

  // ---------------------------------------------------------------------------
  // 顶栏
  // ---------------------------------------------------------------------------

  /// 封面模式顶栏：仅保留操作按钮（返回 / 可选调参入口 / 更多），不再显示标题。
  ///
  /// 标题信息由封面区下方的标题行与歌词页顶部的两行标题承担。
  Widget _buildTopBar(BuildContext context, PlaybackController controller) {
    final colors = PlayerColors.of(context);
    final tunerEnabled = context.select<AppSettings, bool>(
      (s) => s.lyricTunerEnabled,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 46),
      child: Row(
        children: [
          PlayerNoRippleButton(
            key: const Key('player-back'),
            tooltip: '返回',
            width: 48,
            height: 46,
            // 顶栏返回 = 退出播放页，不先经过内部视图收起流程。
            onTap: () => _exitPlayerPage(context),
            child: Icon(
              Icons.keyboard_arrow_down_rounded,
              color: colors.foreground,
              size: 30,
            ),
          ),
          const Spacer(),
          if (tunerEnabled && controller.current != null)
            PlayerNoRippleButton(
              key: const Key('lyrics-debug-tune-toggle'),
              tooltip: '调整封面与歌词参数',
              width: 44,
              height: 46,
              onTap: _toggleDebugTuner,
              child: Icon(
                Icons.tune_rounded,
                size: 20,
                color: _debugTunerOpen
                    ? Theme.of(context).colorScheme.primary
                    : colors.foregroundSecondary,
              ),
            ),
          PlayerNoRippleButton(
            key: const Key('player-more'),
            tooltip: '更多',
            width: 48,
            height: 46,
            onTap: () => unawaited(_showMoreMenu(context, controller)),
            child: Icon(
              Icons.more_vert_rounded,
              color: colors.foregroundSecondary,
            ),
          ),
        ],
      ),
    );
  }

  /// 歌词模式顶栏：仅保留操作按钮（退出播放页 / 可选调参入口 / 更多）。
  ///
  /// 歌词页顶部的两行标题位于歌词内容层，随歌词页一起参与左右平移滑动。
  Widget _buildLyricsTopBar(
    BuildContext context,
    PlaybackController controller,
  ) {
    final colors = PlayerColors.of(context);
    final tunerEnabled = context.select<AppSettings, bool>(
      (s) => s.lyricTunerEnabled,
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 46),
      child: Row(
        children: [
          PlayerNoRippleButton(
            key: const Key('lyrics-close'),
            tooltip: '退出播放页',
            width: 48,
            height: 46,
            // 歌词页关闭键 = 退出播放页：绕过 PopScope 的内层收起拦截，
            // 只关闭根 Navigator 上的播放页。
            onTap: () => _exitPlayerPage(context),
            child: Icon(
              Icons.keyboard_arrow_down_rounded,
              color: colors.foreground,
              size: 30,
            ),
          ),
          const Spacer(),
          if (tunerEnabled && controller.current != null)
            PlayerNoRippleButton(
              key: const Key('lyrics-debug-tune-toggle'),
              tooltip: '调整歌词与封面参数',
              width: 44,
              height: 46,
              onTap: _toggleDebugTuner,
              child: Icon(
                Icons.tune_rounded,
                size: 20,
                color: _debugTunerOpen
                    ? Theme.of(context).colorScheme.primary
                    : colors.foregroundSecondary,
              ),
            ),
          PlayerNoRippleButton(
            key: const Key('player-more'),
            tooltip: '更多',
            width: 48,
            height: 46,
            onTap: () => unawaited(_showMoreMenu(context, controller)),
            child: Icon(
              Icons.more_vert_rounded,
              color: colors.foregroundSecondary,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 顶栏 / 更多菜单（随播放页明暗模式自适应毛玻璃）
  // ---------------------------------------------------------------------------

  Widget _buildQueueTopBar(
    BuildContext context,
    PlaybackController controller,
  ) {
    final colors = PlayerColors.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 46),
      child: Row(
        children: [
          PlayerNoRippleButton(
            key: const Key('player-queue-close'),
            tooltip: '收起播放列表',
            width: 48,
            height: 46,
            onTap: _toggleQueueMode,
            child: Icon(
              Icons.keyboard_arrow_down_rounded,
              color: colors.foreground,
              size: 30,
            ),
          ),
          const Spacer(),
        ],
      ),
    );
  }

  List<(IconData, String, _MoreAction)> _moreMenuItems(
    PlaybackController controller, {
    required bool isLandscape,
  }) {
    return [
      const (Icons.bedtime_rounded, '睡眠模式', _MoreAction.sleep),
      const (Icons.speed_rounded, '播放速度', _MoreAction.speed),
      const (Icons.volume_up_rounded, '音量', _MoreAction.volume),
      const (Icons.high_quality_rounded, '音质与缓存', _MoreAction.quality),
      (
        Icons.call_merge_rounded,
        controller.monoChannelEnabled ? '关闭合并声道' : '合并声道',
        _MoreAction.mono,
      ),
      (
        isLandscape
            ? Icons.stay_current_portrait_rounded
            : Icons.stay_current_landscape_rounded,
        isLandscape ? '竖屏模式' : '横屏模式',
        _MoreAction.orientation,
      ),
    ];
  }

  /// 播放页更多菜单：自身背景采用毛玻璃（降级时回落不透明），无全屏遮罩。
  Future<void> _showMoreMenu(
    BuildContext context,
    PlaybackController controller,
  ) async {
    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    final media = MediaQuery.of(context);
    final isLandscape = _isLandscapeSize(media.size.width, media.size.height);
    final tight = isLandscape && media.size.height < 460;
    final renderParams = context.read<AppSettings>().lyricRenderParams;
    final safeInsets = isLandscape
        ? _landscapeSafeInsets(
            media,
            tight: tight,
            horizontalMarginOverride:
                renderParams.landscapeHorizontalMarginOverride,
            topMarginOverride: renderParams.landscapeTopMarginOverride,
            bottomMarginOverride: renderParams.landscapeBottomMarginOverride,
          )
        : EdgeInsets.zero;
    final action = await showGeneralDialog<_MoreAction>(
      context: context,
      barrierDismissible: true,
      barrierLabel: '更多',
      barrierColor: Colors.transparent,
      transitionDuration: const Duration(milliseconds: 180),
      pageBuilder: (dialogContext, _, __) {
        final maxMenuHeight = isLandscape
            ? math.max(
                160.0,
                media.size.height - safeInsets.top - safeInsets.bottom - 48,
              )
            : math.max(180.0, media.size.height - 80);
        final menuContainer = Theme(
          data: theme,
          child: GlassContainer(
            key: const Key('player-more-menu'),
            blurSigma: AppGlass.sheetSigma,
            tint: colors.moreMenuTint,
            fallbackTint: colors.moreMenuFallback,
            borderRadius: AppRadius.radiusLg,
            border: Border.all(color: colors.moreMenuBorder, width: 0.8),
            child: Material(
              type: MaterialType.transparency,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxMenuHeight),
                  child: SingleChildScrollView(
                    child: IntrinsicWidth(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final item in _moreMenuItems(
                            controller,
                            isLandscape: isLandscape,
                          ))
                            InkWell(
                              key: Key('player-more-${item.$3.name}'),
                              onTap: () =>
                                  Navigator.of(dialogContext).pop(item.$3),
                              borderRadius: AppRadius.radiusMd,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      item.$1,
                                      size: 18,
                                      color: colors.foregroundSecondary,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Text(
                                        item.$2,
                                        textAlign: TextAlign.center,
                                        style: theme.textTheme.bodyMedium
                                            ?.copyWith(
                                              color: colors.foreground,
                                              fontSize: 14,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        return Align(
          alignment: Alignment.topRight,
          child: isLandscape
              ? MediaQuery.removePadding(
                  context: dialogContext,
                  removeLeft: true,
                  removeTop: true,
                  removeRight: true,
                  removeBottom: true,
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: safeInsets.top + 38,
                      right: safeInsets.right,
                      left: safeInsets.left,
                      bottom: safeInsets.bottom,
                    ),
                    child: menuContainer,
                  ),
                )
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 50, right: 12),
                    child: menuContainer,
                  ),
                ),
        );
      },
      transitionBuilder: (context, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: ScaleTransition(
            scale: Tween<double>(begin: 0.94, end: 1).animate(curved),
            alignment: Alignment.topRight,
            child: child,
          ),
        );
      },
    );
    if (action != null && context.mounted) {
      _handleMoreAction(context, controller, action, isLandscape: isLandscape);
    }
  }

  void _handleMoreAction(
    BuildContext context,
    PlaybackController controller,
    _MoreAction action, {
    required bool isLandscape,
  }) {
    switch (action) {
      case _MoreAction.sleep:
        unawaited(showSleepTimerSheet(context));
      case _MoreAction.speed:
        unawaited(_showSpeedSheet(context, controller));
      case _MoreAction.volume:
        unawaited(_showVolumeDialog(context, controller));
      case _MoreAction.quality:
        unawaited(_showQualityInfoDialog(context, controller));
      case _MoreAction.mono:
        if (controller.current != null) {
          unawaited(controller.toggleMonoChannel());
        }
      case _MoreAction.orientation:
        _hasOrientationOverride = true;
        unawaited(PlayerSystemUi.setPreferredLandscape(!isLandscape));
    }
  }

  // ---------------------------------------------------------------------------
  // 主体（固定单屏，横竖屏自适应）
  // ---------------------------------------------------------------------------

  Widget _buildTrackHeadingSwitcher(
    PlaybackTrack? track,
    PlaybackController controller, {
    required bool compact,
    bool tight = false,
    bool isLandscape = false,
    TextAlign textAlign = TextAlign.center,
  }) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 260),
      switchInCurve: Curves.easeOutCubic,
      layoutBuilder: (currentChild, previousChildren) => Stack(
        alignment: textAlign == TextAlign.left
            ? Alignment.topLeft
            : Alignment.center,
        children: [...previousChildren, if (currentChild != null) currentChild],
      ),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, 0.06),
            end: Offset.zero,
          ).animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey<String>(track?.trackKey ?? 'none'),
        child: _TrackHeading(
          controller: controller,
          compact: compact,
          tight: tight,
          isLandscape: isLandscape,
          textAlign: textAlign,
        ),
      ),
    );
  }

  /// 竖屏主体：顶栏 → 三页横向无缝滑动区（左：播放列表 | 中：封面 | 右：歌词）→ 固定底部控件。
  ///
  /// 切换过渡沿用原封面 ↔ 歌词的视差交叉淡化风格：
  /// - 封面页作小幅视差偏移（±24dp）并交叉淡出/淡入；
  /// - 播放列表页从左侧（-width → 0）跟手滑入并淡入；
  /// - 歌词页从右侧（+width → 0）跟手滑入并淡入。
  Widget _buildPortraitPlayerBody(
    BuildContext context,
    PlaybackController controller, {
    required bool compact,
  }) {
    final track = controller.current;
    final canSwipe = track != null;
    final secondaryGap = compact ? 2.0 : 6.0;
    final secondaryReserved = 44.0 + secondaryGap;
    return Column(
      children: [
        // 顶栏：固定高度，随连续页码在队列顶栏 ↔ 播放顶栏之间平滑交叉淡化。
        AnimatedBuilder(
          animation: _portraitPager,
          builder: (context, _) => _buildPortraitTopBar(
            context,
            controller,
            page: _portraitPager.value.clamp(0.0, 2.0),
          ),
        ),
        // 中间内容区：播放列表页（左）| 封面页（中）| 歌词页（右）横向无缝滑动衔接；
        // 次级动作行叠放在封面与歌词页底端，切向播放列表时与封面页同步微幅视差淡出。
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              return GestureDetector(
                key: const Key('player-portrait-pager'),
                behavior: HitTestBehavior.translucent,
                onHorizontalDragStart: canSwipe
                    ? (details) => _onPortraitDragStart(details, canSwipe)
                    : null,
                onHorizontalDragUpdate: canSwipe
                    ? (details) => _onPortraitDragUpdate(
                        details,
                        width,
                        canSwipe: canSwipe,
                      )
                    : null,
                onHorizontalDragEnd: canSwipe
                    ? (details) => _onPortraitDragEnd(
                        details.primaryVelocity ?? 0,
                        canSwipe: canSwipe,
                      )
                    : null,
                onHorizontalDragCancel: canSwipe
                    ? () => _onPortraitDragEnd(0, canSwipe: canSwipe)
                    : null,
                child: AnimatedBuilder(
                  animation: _portraitPager,
                  builder: (context, _) {
                    final page = _portraitPager.value.clamp(0.0, 2.0);
                    final queueT = (1.0 - page).clamp(0.0, 1.0);
                    final lyricsT = (page - 1.0).clamp(0.0, 1.0);
                    final coverT = (1.0 - (page - 1.0).abs()).clamp(0.0, 1.0);
                    return ClipRect(
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          if (coverT > 0.001)
                            Positioned.fill(
                              child: IgnorePointer(
                                ignoring: coverT <= 0.5,
                                child: Opacity(
                                  opacity: coverT,
                                  child: Transform.translate(
                                    offset: Offset(24 * (1.0 - page), 0),
                                    child: RepaintBoundary(
                                      child: Padding(
                                        padding: EdgeInsets.only(
                                          bottom: secondaryReserved,
                                        ),
                                        child: _buildCoverMiddle(
                                          context,
                                          controller,
                                          compact: compact,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (queueT > 0.001)
                            Positioned.fill(
                              child: IgnorePointer(
                                ignoring: queueT <= 0.5,
                                child: Opacity(
                                  opacity: queueT,
                                  child: Transform.translate(
                                    offset: Offset(-(1.0 - queueT) * width, 0),
                                    child: RepaintBoundary(
                                      child: _buildQueueMiddle(
                                        context,
                                        controller,
                                        compact: compact,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (lyricsT > 0.001)
                            Positioned.fill(
                              child: IgnorePointer(
                                ignoring: lyricsT <= 0.5,
                                child: Opacity(
                                  opacity: lyricsT,
                                  child: Transform.translate(
                                    offset: Offset((1.0 - lyricsT) * width, 0),
                                    child: RepaintBoundary(
                                      child: Padding(
                                        padding: EdgeInsets.only(
                                          bottom: secondaryReserved,
                                        ),
                                        child: _buildLyricsMiddle(
                                          context,
                                          controller,
                                          compact: compact,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          if (track != null && queueT < 0.999)
                            Positioned(
                              left: 18,
                              right: 18,
                              bottom: secondaryGap,
                              child: IgnorePointer(
                                ignoring: queueT > 0.05,
                                child: Opacity(
                                  opacity: (1.0 - queueT).clamp(0.0, 1.0),
                                  child: Transform.translate(
                                    offset: Offset(24 * queueT, 0),
                                    child: _SecondaryActionsRow(
                                      controller: controller,
                                      onOpenMarkers: () => unawaited(
                                        showMarkerManagerSheet(
                                          context,
                                          controller,
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              );
            },
          ),
        ),
        // 底部固定控制栏（进度条 + 主控行）：三页共享同一实例、位置不动；
        // 底部播放列表按钮随滑动进度实时平滑变色。
        AnimatedBuilder(
          animation: _portraitPager,
          builder: (context, _) {
            final queueProgress = (1.0 - _portraitPager.value).clamp(0.0, 1.0);
            return _buildFixedBottomControls(
              context,
              controller,
              compact: compact,
              showSecondaryActions: false,
              queueActiveProgress: queueProgress,
            );
          },
        ),
      ],
    );
  }

  Widget _buildPortraitTopBar(
    BuildContext context,
    PlaybackController controller, {
    required double page,
  }) {
    final queueProgress = (1.0 - page).clamp(0.0, 1.0);
    final onLyrics = page >= 1.5;
    return Stack(
      alignment: Alignment.topCenter,
      children: [
        if (queueProgress < 0.999)
          IgnorePointer(
            ignoring: queueProgress > 0.5,
            child: Opacity(
              opacity: (1.0 - queueProgress).clamp(0.0, 1.0),
              child: onLyrics
                  ? _buildLyricsTopBar(context, controller)
                  : _buildTopBar(context, controller),
            ),
          ),
        if (queueProgress > 0.001)
          IgnorePointer(
            ignoring: queueProgress <= 0.5,
            child: Opacity(
              opacity: queueProgress,
              child: _buildQueueTopBar(context, controller),
            ),
          ),
      ],
    );
  }

  /// 横屏沉浸式双栏主体：
  /// - 无顶栏收起键，右上角「更多」与右栏顶部左对齐标题同行，最大程度节省纵向空间；
  /// - 左栏：封面 + 底部控制区（进度条、主播放控制）；
  /// - 右栏：左侧为顶部左对齐各级标题（与歌词文本左缘对齐）+ 全屏滚动歌词
  ///   （无歌词留白；打开播放列表时仅将标题下方切换为队列面板），右侧为竖向工具列
  ///   （顶部三点「更多」+ 底部竖排次级功能按钮）。
  Widget _buildLandscapeBody(
    BuildContext context,
    PlaybackController controller, {
    required MediaQueryData media,
    required PlayerColors colors,
  }) {
    final layoutParams = context
        .select<
          AppSettings,
          ({
            double leftRatio,
            double? columnGapOverride,
            double rightMaxWidth,
            double? horizontalMarginOverride,
            double? topMarginOverride,
            double? bottomMarginOverride,
            double coverPadding,
            double? coverControlsGapOverride,
            double? headingMaxHeightOverride,
            double rightToolGap,
            double toolRailWidth,
          })
        >(
          (s) => (
            leftRatio: s.lyricRenderParams.landscapeLeftRatio,
            columnGapOverride: s.lyricRenderParams.landscapeColumnGapOverride,
            rightMaxWidth: s.lyricRenderParams.landscapeRightMaxWidth,
            horizontalMarginOverride:
                s.lyricRenderParams.landscapeHorizontalMarginOverride,
            topMarginOverride: s.lyricRenderParams.landscapeTopMarginOverride,
            bottomMarginOverride:
                s.lyricRenderParams.landscapeBottomMarginOverride,
            coverPadding: s.lyricRenderParams.landscapeCoverPadding,
            coverControlsGapOverride:
                s.lyricRenderParams.landscapeCoverControlsGapOverride,
            headingMaxHeightOverride:
                s.lyricRenderParams.landscapeHeadingMaxHeightOverride,
            rightToolGap: s.lyricRenderParams.landscapeRightToolGap,
            toolRailWidth: s.lyricRenderParams.landscapeToolRailWidth,
          ),
        );
    final provisionalTight = media.size.height < 460;
    final safeInsets = _landscapeSafeInsets(
      media,
      tight: provisionalTight,
      horizontalMarginOverride: layoutParams.horizontalMarginOverride,
      topMarginOverride: layoutParams.topMarginOverride,
      bottomMarginOverride: layoutParams.bottomMarginOverride,
    );
    final innerHeight = media.size.height - safeInsets.top - safeInsets.bottom;
    final compact = innerHeight < 650;
    final tight = innerHeight < 460;
    final tunerEnabled = context.select<AppSettings, bool>(
      (s) => s.lyricTunerEnabled,
    );
    final track = controller.current;
    final lyric = controller.lyric;
    final hasLyric = lyric != null && lyric.cues.isNotEmpty;
    final heading = _buildTrackHeadingSwitcher(
      track,
      controller,
      compact: compact || tight,
      tight: tight,
      isLandscape: true,
      textAlign: TextAlign.left,
    );
    final controls = TweenAnimationBuilder<double>(
      tween: Tween<double>(end: _queueMode ? 1.0 : 0.0),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
      builder: (context, queueProgress, _) => _buildFixedBottomControls(
        context,
        controller,
        compact: compact,
        tight: tight,
        horizontalPadding: 0,
        showSecondaryActions: false,
        queueActiveProgress: queueProgress,
      ),
    );
    final leftFlex = (layoutParams.leftRatio * 100).round().clamp(28, 62);
    final rightFlex = 100 - leftFlex;

    return Padding(
      padding: safeInsets,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: leftFlex,
            child: Column(
              children: [
                Expanded(
                  child: track == null
                      ? Center(
                          child: Text(
                            '暂无播放内容',
                            style: Theme.of(context).textTheme.bodyMedium
                                ?.copyWith(color: colors.foregroundSubtle),
                          ),
                        )
                      : Center(
                          child: Padding(
                            padding: EdgeInsets.all(layoutParams.coverPadding),
                            child: RepaintBoundary(
                              child: _buildCoverWindow(context, controller),
                            ),
                          ),
                        ),
                ),
                if (track != null) ...[
                  SizedBox(
                    height:
                        layoutParams.coverControlsGapOverride ??
                        (tight ? 6 : 12),
                  ),
                  controls,
                ],
              ],
            ),
          ),
          SizedBox(width: layoutParams.columnGapOverride ?? (tight ? 18 : 28)),
          Expanded(
            flex: rightFlex,
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: layoutParams.rightMaxWidth,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ConstrainedBox(
                            constraints: BoxConstraints(
                              maxHeight:
                                  layoutParams.headingMaxHeightOverride ??
                                  (tight ? 96 : 144),
                            ),
                            child: SingleChildScrollView(child: heading),
                          ),
                          _LyricsHeadingGap(
                            defaultHeight: tight ? 4 : 8,
                            isLandscape: true,
                          ),
                          Expanded(
                            child: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 240),
                              reverseDuration: const Duration(
                                milliseconds: 200,
                              ),
                              switchInCurve: Curves.easeOutCubic,
                              switchOutCurve: Curves.easeInCubic,
                              layoutBuilder: (currentChild, previousChildren) =>
                                  Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      for (final prev in previousChildren)
                                        IgnorePointer(
                                          child: ExcludeFocus(child: prev),
                                        ),
                                      if (currentChild != null) currentChild,
                                    ],
                                  ),
                              child: _queueMode
                                  ? KeyedSubtree(
                                      key: const ValueKey<String>(
                                        'landscape-queue',
                                      ),
                                      child: _buildLandscapeQueuePanel(
                                        context,
                                        controller,
                                        colors: colors,
                                        tight: tight,
                                      ),
                                    )
                                  : hasLyric
                                  ? KeyedSubtree(
                                      key: const ValueKey<String>(
                                        'landscape-lyrics',
                                      ),
                                      child: RepaintBoundary(
                                        child: FullLyricsView(
                                          controller: controller,
                                          isLandscape: true,
                                        ),
                                      ),
                                    )
                                  : const SizedBox.expand(
                                      key: ValueKey<String>(
                                        'landscape-empty-lyrics',
                                      ),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(width: layoutParams.rightToolGap),
                    SizedBox(
                      width: layoutParams.toolRailWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          _buildLandscapeMoreButton(
                            context,
                            controller,
                            colors: colors,
                          ),
                          if (tunerEnabled && track != null && !_queueMode) ...[
                            const SizedBox(height: 2),
                            PlayerNoRippleButton(
                              key: const Key('lyrics-debug-tune-toggle'),
                              tooltip: '调整封面与歌词参数',
                              width: 34,
                              height: 34,
                              onTap: _toggleDebugTuner,
                              child: Icon(
                                Icons.tune_rounded,
                                size: 18,
                                color: _debugTunerOpen
                                    ? Theme.of(context).colorScheme.primary
                                    : colors.foregroundSecondary,
                              ),
                            ),
                          ],
                          if (track != null) ...[
                            const SizedBox(height: 8),
                            Expanded(
                              child: Align(
                                alignment: Alignment.bottomCenter,
                                child: SingleChildScrollView(
                                  child: _SecondaryActionsRow(
                                    controller: controller,
                                    tight: tight,
                                    direction: Axis.vertical,
                                    onOpenMarkers: () => unawaited(
                                      showMarkerManagerSheet(
                                        context,
                                        controller,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLandscapeQueuePanel(
    BuildContext context,
    PlaybackController controller, {
    required PlayerColors colors,
    required bool tight,
  }) {
    final theme = Theme.of(context);
    final mode = _queueModeOf(controller);
    return Column(
      children: [
        SizedBox(
          height: tight ? 34 : 38,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '当前播放队列 · ${controller.queue.length} 首',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colors.foregroundSubtle,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                  ),
                ),
              ),
              PlayerNoRippleButton(
                key: const Key('player-queue-mode'),
                tooltip: '播放模式：${_queueModeLabel(mode)}（点击切换）',
                width: 34,
                height: 34,
                onTap: () => unawaited(_cycleQueueMode(controller)),
                child: Icon(
                  _queueModeIcon(mode),
                  size: 19,
                  color: colors.foregroundSecondary,
                ),
              ),
              PlayerNoRippleButton(
                key: const Key('player-queue-close'),
                tooltip: '关闭播放列表',
                width: 34,
                height: 34,
                onTap: _toggleQueueMode,
                child: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: colors.foreground,
                ),
              ),
            ],
          ),
        ),
        Divider(height: 1, thickness: 1, color: colors.queueDivider),
        Expanded(
          child: PlayerQueueList(
            queue: controller.queue,
            currentIndex: controller.currentIndex,
            showHeader: false,
            onPlay: (index) => unawaited(controller.playAt(index)),
            onRemove: (index) => unawaited(controller.removeAt(index)),
            onMenu: (index) =>
                unawaited(_showQueueItemMenu(context, controller, index)),
            onReorder: (oldIndex, newIndex) =>
                unawaited(controller.move(oldIndex, newIndex)),
          ),
        ),
      ],
    );
  }

  Widget _buildLandscapeMoreButton(
    BuildContext context,
    PlaybackController controller, {
    required PlayerColors colors,
  }) {
    return PlayerNoRippleButton(
      key: const Key('player-more'),
      tooltip: '更多',
      width: 34,
      height: 34,
      onTap: () => unawaited(_showMoreMenu(context, controller)),
      child: Icon(
        Icons.more_vert_rounded,
        size: 20,
        color: colors.foregroundSecondary,
      ),
    );
  }

  /// 封面模式的中间内容区（位于竖屏三页横向滑动的中间页）。
  ///
  /// 用自定义布局先量出标题行高度，再按真实比例确定封面的高度与宽度：
  /// 有/无歌词使用同一宽度上限与同一高度计算方式，因此封面宽度一致（取
  /// 无歌词时较大的那个宽度）。标题与单句歌词均左对齐，与封面左缘齐平；
  /// 有歌词且纵向空间充裕时，保持封面与标题行紧密相邻，将多余高度主要分配给
  /// 封面顶距使「封面 + 标题」整体适当下移、单句歌词区保持紧凑；无歌词时剩余
  /// 空间按 1:1:1 分配，标题行上下 padding 相同、整体视觉居中。
  /// 底部控制栏由 [_buildFixedBottomControls] 单独固定渲染。
  Widget _buildCoverMiddle(
    BuildContext context,
    PlaybackController controller, {
    required bool compact,
  }) {
    final lyric = controller.lyric;
    final hasLyric = lyric != null && lyric.cues.isNotEmpty;
    final track = controller.current;
    final coverParams = context
        .select<
          AppSettings,
          ({
            double horizontalPadding,
            double? headingGapOverride,
            double? previewGapOverride,
            double? targetPreviewHeightOverride,
            double topShiftRatio,
            bool previewCenter,
          })
        >(
          (s) => (
            horizontalPadding: s.lyricRenderParams.coverHorizontalPadding,
            headingGapOverride: s.lyricRenderParams.coverHeadingGapOverride,
            previewGapOverride: s.lyricRenderParams.coverPreviewGapOverride,
            targetPreviewHeightOverride:
                s.lyricRenderParams.coverTargetPreviewHeightOverride,
            topShiftRatio: s.lyricRenderParams.coverTopShiftRatio,
            previewCenter: s.lyricRenderParams.coverLyricCenter,
          ),
        );
    // 有歌词时：封面与标题行之间 / 标题行与单句歌词区之间的基础间距。
    final headingTopGap =
        coverParams.headingGapOverride ?? (compact ? 8.0 : 12.0);
    final headingBottomGap =
        coverParams.previewGapOverride ?? (compact ? 4.0 : 6.0);
    final targetPreviewHeight =
        coverParams.targetPreviewHeightOverride ?? (compact ? 84.0 : 96.0);
    final coverUrl = track == null ? null : trackCoverUrl(context, track);
    final heading = _buildTrackHeadingSwitcher(
      track,
      controller,
      compact: compact,
      textAlign: TextAlign.left,
    );

    return PlayerAspectCover(
      url: coverUrl,
      builder: (context, ratio) => Padding(
        padding: EdgeInsets.symmetric(
          horizontal: coverParams.horizontalPadding,
        ),
        child: CustomMultiChildLayout(
          delegate: _CoverPageLayout(
            hasLyric: hasLyric,
            compact: compact,
            headingTopGap: headingTopGap,
            headingBottomGap: headingBottomGap,
            hasHeadingGapOverride: coverParams.headingGapOverride != null,
            targetPreviewHeight: targetPreviewHeight,
            topShiftRatio: coverParams.topShiftRatio,
            aspectRatio: ratio,
          ),
          children: [
            LayoutId(
              id: _CoverPageLayout.coverId,
              child: _buildCoverWindow(context, controller),
            ),
            LayoutId(id: _CoverPageLayout.headingId, child: heading),
            if (hasLyric)
              LayoutId(
                id: _CoverPageLayout.previewId,
                child: Container(
                  key: const Key('player-lyrics-preview-area'),
                  alignment: coverParams.previewCenter
                      ? Alignment.center
                      : Alignment.centerLeft,
                  child: PlayerLyricsPreview(
                    controller: controller,
                    onTap: _openLyrics,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// 封面窗口：按真实比例完整显示；切歌时做淡入+缩放过渡。
  ///
  /// 封面左右滑动微调实验组件已抽离至 `CoverScrubHost`（见 `player_scrub_overlay.dart`），
  /// 当前因手势冲突未启用，避免每帧无意义构建 `IgnorePointer` + `LayoutBuilder`。
  Widget _buildCoverWindow(
    BuildContext context,
    PlaybackController controller,
  ) {
    final track = controller.current;
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 300),
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1).animate(animation),
          child: child,
        ),
      ),
      child: KeyedSubtree(
        key: ValueKey<String>(track?.trackKey ?? 'none'),
        child: PlayerCoverArea(controller: controller),
      ),
    );
  }

  /// 歌词模式的中间内容区（位于竖屏三页横向滑动的右侧页）。
  ///
  /// 顶部两行标题（作品名 / 文件名）与歌词区严格共享同一左缘；标题区使用
  /// [AnimatedSize] 保证切歌时标题行数变化带动下方歌词平滑上下移动。
  Widget _buildLyricsMiddle(
    BuildContext context,
    PlaybackController controller, {
    required bool compact,
  }) {
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, compact ? 2 : 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: Alignment.topLeft,
            child: _LyricsHeading(controller: controller, compact: compact),
          ),
          _LyricsHeadingGap(defaultHeight: compact ? 4 : 6),
          Expanded(child: FullLyricsView(controller: controller)),
        ],
      ),
    );
  }

  /// 三页共享的固定底部控制栏（单实例，不参与页面横向平移）。
  Widget _buildFixedBottomControls(
    BuildContext context,
    PlaybackController controller, {
    required bool compact,
    bool tight = false,
    double horizontalPadding = 18,
    bool showSecondaryActions = true,
    double queueActiveProgress = 0.0,
  }) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        horizontalPadding,
        tight || compact ? 0 : 2,
        horizontalPadding,
        tight
            ? 2
            : compact
            ? 6
            : 10,
      ),
      child: Column(
        key: const Key('player-bottom-controls'),
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showSecondaryActions) ...[
            _SecondaryActionsRow(
              controller: controller,
              tight: tight,
              onOpenMarkers: () =>
                  unawaited(showMarkerManagerSheet(context, controller)),
            ),
            SizedBox(height: tight || compact ? 2 : 6),
          ],
          _ProgressRow(controller: controller, tight: tight),
          SizedBox(height: tight || compact ? 2 : 4),
          _MainControlsRow(
            controller: controller,
            compact: compact,
            tight: tight,
            queueActiveProgress: queueActiveProgress,
            onToggleQueue: _toggleQueueMode,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // 沉浸式播放列表（位于竖屏三页横向滑动的左侧页）
  // ---------------------------------------------------------------------------

  Widget _buildQueueMiddle(
    BuildContext context,
    PlaybackController controller, {
    required bool compact,
  }) {
    final track = controller.current;
    return Padding(
      padding: EdgeInsets.fromLTRB(18, 0, 18, compact ? 2 : 6),
      child: Column(
        children: [
          if (track != null) _buildQueueNowPlaying(context, controller, track),
          SizedBox(height: compact ? 4 : 8),
          Expanded(
            child: PlayerQueueList(
              queue: controller.queue,
              currentIndex: controller.currentIndex,
              // 竖屏队列位于横向 PageView 左侧，禁用行左滑移除避免抢占切回封面页手势。
              enableSwipeRemove: false,
              onPlay: (index) => unawaited(controller.playAt(index)),
              onRemove: (index) => unawaited(controller.removeAt(index)),
              onMenu: (index) =>
                  unawaited(_showQueueItemMenu(context, controller, index)),
              // ReorderableListView 的 newIndex 是「移除前」的插入位；
              // PlaybackController.move 内部负责向下移动时减 1。
              onReorder: (oldIndex, newIndex) =>
                  unawaited(controller.move(oldIndex, newIndex)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQueueNowPlaying(
    BuildContext context,
    PlaybackController controller,
    PlaybackTrack track,
  ) {
    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    final mode = _queueModeOf(controller);
    return Row(
      children: [
        PlayerCoverThumb(
          url: trackCoverUrl(context, track),
          size: 46,
          borderRadius: 8,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              PlayerTranslatedText(
                text: track.trackTitle,
                scene: TranslationScene.fileName,
                textAlign: TextAlign.left,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: colors.foreground,
                  fontWeight: FontWeight.w600,
                ),
              ),
              PlayerTranslatedText(
                text: cleanPlayerWorkTitle(track.workTitle),
                scene: TranslationScene.title,
                textAlign: TextAlign.left,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.foregroundSoft,
                ),
              ),
            ],
          ),
        ),
        PlayerNoRippleButton(
          key: const Key('player-queue-mode'),
          tooltip: '播放模式：${_queueModeLabel(mode)}（点击切换）',
          width: 44,
          height: 44,
          onTap: () => unawaited(_cycleQueueMode(controller)),
          child: Icon(_queueModeIcon(mode), color: colors.foregroundSecondary),
        ),
      ],
    );
  }

  Future<void> _showQueueItemMenu(
    BuildContext context,
    PlaybackController controller,
    int index,
  ) async {
    if (index < 0 || index >= controller.queue.length) return;
    final action = await showPlayerGlassSheet<String>(
      context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                key: const Key('player-queue-menu-next'),
                leading: const Icon(Icons.playlist_play_rounded),
                title: const Text('下一首播放'),
                onTap: () => Navigator.of(sheetContext).pop('next'),
              ),
              ListTile(
                key: const Key('player-queue-menu-up'),
                enabled: index > 0,
                leading: const Icon(Icons.arrow_upward_rounded),
                title: const Text('上移'),
                onTap: () => Navigator.of(sheetContext).pop('up'),
              ),
              ListTile(
                key: const Key('player-queue-menu-down'),
                enabled: index < controller.queue.length - 1,
                leading: const Icon(Icons.arrow_downward_rounded),
                title: const Text('下移'),
                onTap: () => Navigator.of(sheetContext).pop('down'),
              ),
              ListTile(
                key: const Key('player-queue-menu-remove'),
                leading: const Icon(Icons.delete_outline_rounded),
                title: const Text('从队列移除'),
                onTap: () => Navigator.of(sheetContext).pop('remove'),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    final queue = controller.queue;
    if (index < 0 || index >= queue.length) return;
    switch (action) {
      case 'next':
        final track = queue[index];
        await controller.removeAt(index);
        await controller.addNext(track);
      case 'up':
        await controller.move(index, index - 1);
      case 'down':
        await controller.move(index, index + 2);
      case 'remove':
        await controller.removeAt(index);
    }
  }

  Future<void> _showSpeedSheet(
    BuildContext context,
    PlaybackController controller,
  ) {
    const speeds = <double>[0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
    return showPlayerGlassSheet<void>(
      context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.86,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const PlayerSheetHeader(
                  title: '播放速度',
                  closeKey: Key('player-speed-close'),
                ),
                for (final speed in speeds)
                  ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                    title: Text(speed == 1.0 ? '1.0x（正常）' : '${speed}x'),
                    trailing: (controller.speed - speed).abs() < 0.01
                        ? Icon(
                            Icons.check_rounded,
                            color: Theme.of(sheetContext).colorScheme.primary,
                          )
                        : null,
                    onTap: () {
                      unawaited(controller.setSpeed(speed));
                      Navigator.of(sheetContext).pop();
                    },
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showVolumeDialog(
    BuildContext context,
    PlaybackController controller,
  ) {
    var value = controller.volume;
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('音量'),
          content: Row(
            children: [
              const Icon(Icons.volume_mute_rounded),
              Expanded(
                child: Slider(
                  value: value,
                  onChanged: (next) {
                    setState(() => value = next);
                    unawaited(controller.setVolume(next));
                  },
                ),
              ),
              Text('${(value * 100).round()}%'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('完成'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showQualityInfoDialog(
    BuildContext context,
    PlaybackController controller,
  ) {
    final track = controller.current;
    if (track == null) return Future<void>.value();
    final settings = context.read<AppSettings>();
    final isLocal = track.localPath != null && track.localPath!.isNotEmpty;
    final rows = <String>[
      '音质偏好：${settings.preferLowQuality ? '压缩（省流）' : '原声'}',
      '边听边缓存：${settings.enableStreamCache ? '已开启' : '已关闭'}',
      '曲目音质标记：${track.quality == 'low' ? '压缩' : '原声'}',
      '当前来源：${isLocal ? '本地文件' : '网络流'}',
      '作品：${track.workTitle}',
      if (track.groupPath.isNotEmpty) '分组：${track.groupPath}',
      if (isLocal) '本地路径：${track.localPath}',
    ];
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('音质与缓存'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final row in rows)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Text(row),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 曲目信息
// -----------------------------------------------------------------------------

/// 播放页展示作品标题时移除【】中的冗余标注（如「【简体中文版】」「【KU100录音】」）。
String cleanPlayerWorkTitle(String title) {
  final cleaned = title
      .replaceAll(RegExp(r'【[^】]*】'), '')
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .trim();
  return cleaned.isEmpty ? title.trim() : cleaned;
}

/// 歌词页顶部第一行标题：播放列表名优先（来自专门播放列表时），否则作品标题。
///
/// 第 20 轮起不再使用单行跑马灯：改为普通可换行文本（`softWrap`、行数不限、
/// 不截断、不横向滚动），长作品名 / 列表名完整换行显示。
class _PlayerTopTitle extends StatelessWidget {
  const _PlayerTopTitle({
    required this.workTitle,
    this.playlistName,
    this.style,
    this.textAlign = TextAlign.center,
  });

  /// 作品标题（已由 [cleanPlayerWorkTitle] 清洗）。
  final String workTitle;

  /// 来自专门播放列表时的列表名；非空时优先显示。
  final String? playlistName;

  final TextStyle? style;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final name = playlistName;
    if (name != null && name.isNotEmpty) {
      return Text(
        name,
        key: const Key('player-playlist-title'),
        textAlign: textAlign,
        softWrap: true,
        style: style,
      );
    }
    // 作品名保留译文能力：marquee: false → 普通换行文本（softWrap + 不限行）。
    return PlayerTranslatedText(
      key: const Key('player-work-title-bar'),
      text: workTitle,
      scene: TranslationScene.title,
      textAlign: textAlign,
      marquee: false,
      style: style,
    );
  }
}

/// 歌词页顶部的标题区：两行标题（作品名 / 播放列表名在文件名上方）。
///
/// 与歌词列表同属歌词页内容层，随页面左右切换一起移动。
/// - 第一行作品名：不再跑马灯，改为可换行普通文本（来自专门播放列表时显示
///   列表名），完整换行显示；
/// - 第二行文件名：加大字号并完整换行显示（不跑马灯、不左右滚动、不截断），
///   长文件名换行为多行时标题区高度自适应，歌词区相应下移。
class _LyricsHeading extends StatelessWidget {
  const _LyricsHeading({required this.controller, required this.compact});

  final PlaybackController controller;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    final track = controller.current;
    final workTitle = cleanPlayerWorkTitle(
      controller.currentWork?.title ?? track?.workTitle ?? '',
    );
    final source = context.watch<PlaybackSourceState>();
    final playlistName = source.fromPlaylist ? source.playlistName : null;
    final showTopTitle = playlistName != null || workTitle.isNotEmpty;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showTopTitle) ...[
          _PlayerTopTitle(
            workTitle: workTitle,
            playlistName: playlistName,
            textAlign: TextAlign.left,
            style: (theme.textTheme.labelSmall ?? const TextStyle()).copyWith(
              color: colors.foregroundSoft,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 1),
        ],
        // 文件名：走「完整换行」路径（marquee: false → softWrap + maxLines 不限），
        // 字号较原 titleSmall（14sp）加大，长文件名多行时由外层 Column 自适应高度。
        PlayerTranslatedText(
          key: const Key('lyrics-track-title'),
          text: track?.trackTitle ?? '歌词',
          scene: TranslationScene.fileName,
          textAlign: TextAlign.left,
          marquee: false,
          style: (theme.textTheme.titleSmall ?? const TextStyle()).copyWith(
            color: colors.foreground,
            fontWeight: FontWeight.w600,
            fontSize: compact ? 16 : 17,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}

/// 封面页中间内容的布局：先量标题行，再据此决定封面可用高度。
///
/// 有歌词：纵向空间充裕时，以单句歌词的目标高度为基准回收多余留白，保持
/// 封面与标题紧密相邻并将多余空间主要分配给封面顶距，使「封面 + 标题」整体
/// 适当下移、歌词区域紧凑不空旷；空间紧张时保持基础间距不挤压歌词。
/// 无歌词：封面之上、封面与标题行之间、标题行之下按 1:1:1 分配剩余空间，
/// 标题行上下 padding 相同、整体视觉居中。
class _CoverPageLayout extends MultiChildLayoutDelegate {
  _CoverPageLayout({
    required this.hasLyric,
    required this.compact,
    required this.headingTopGap,
    required this.headingBottomGap,
    required this.hasHeadingGapOverride,
    required this.targetPreviewHeight,
    required this.topShiftRatio,
    required this.aspectRatio,
  });

  final bool hasLyric;
  final bool compact;
  final double headingTopGap;
  final double headingBottomGap;
  final bool hasHeadingGapOverride;
  final double targetPreviewHeight;
  final double topShiftRatio;

  /// 封面真实宽高比（宽 / 高）。
  final double aspectRatio;

  static const int coverId = 0;
  static const int headingId = 1;
  static const int previewId = 2;

  @override
  void performLayout(Size size) {
    final width = size.width;
    // 先量标题行：宽度撑满、高度自适应（长标题可换行）。
    final headingSize = layoutChild(
      headingId,
      BoxConstraints.tightFor(width: width),
    );

    // 封面：按真实比例由完整宽度算出理想高度；高度不足时整体等比收窄。
    // 有/无歌词使用同一高度上限（预留同一份标题行间距），因此宽度一致。
    final gapReserve = headingTopGap + headingBottomGap;
    final maxCoverHeight = math.max(
      0.0,
      size.height - headingSize.height - gapReserve,
    );
    final coverHeight = math.min(width / aspectRatio, maxCoverHeight);
    layoutChild(
      coverId,
      BoxConstraints(minWidth: width, maxWidth: width, maxHeight: coverHeight),
    );

    final noLyricUnit = math.max(
      0.0,
      (size.height - coverHeight - headingSize.height) / 3,
    );

    if (hasLyric) {
      final rawPreview = math.max(
        0.0,
        size.height -
            coverHeight -
            headingTopGap -
            headingSize.height -
            headingBottomGap,
      );
      // 单句大号歌词所需的舒适基础高度；保持封面与标题紧密相连，
      // 将多余纵向空间按比例分配给封面顶距（可通过调参小窗覆盖）。
      final surplus = math.max(0.0, rawPreview - targetPreviewHeight);
      final extraHeadingGap = hasHeadingGapOverride
          ? 0.0
          : math.min(surplus * 0.06, compact ? 4.0 : 6.0);
      final maxCoverTop = noLyricUnit * math.max(0.65, topShiftRatio);
      final coverTop = math.min(
        (surplus - extraHeadingGap) * topShiftRatio,
        maxCoverTop,
      );
      positionChild(coverId, Offset(0, coverTop));
      final headingTop =
          coverTop + coverHeight + headingTopGap + extraHeadingGap;
      positionChild(headingId, Offset(0, headingTop));
      final previewTop = headingTop + headingSize.height + headingBottomGap;
      final previewHeight = math.max(0.0, size.height - previewTop);
      layoutChild(
        previewId,
        BoxConstraints.tightFor(width: width, height: previewHeight),
      );
      positionChild(previewId, Offset(0, previewTop));
      return;
    }

    // 无歌词：剩余空间按 1:1:1 分配（封面之上 : 封面与标题行之间 : 标题行
    // 之下），标题行上下 padding 相同、整体视觉居中。
    positionChild(coverId, Offset(0, noLyricUnit));
    positionChild(
      headingId,
      Offset(0, noLyricUnit + coverHeight + noLyricUnit),
    );
  }

  @override
  bool shouldRelayout(covariant _CoverPageLayout oldDelegate) =>
      oldDelegate.hasLyric != hasLyric ||
      oldDelegate.compact != compact ||
      oldDelegate.headingTopGap != headingTopGap ||
      oldDelegate.headingBottomGap != headingBottomGap ||
      oldDelegate.hasHeadingGapOverride != hasHeadingGapOverride ||
      oldDelegate.targetPreviewHeight != targetPreviewHeight ||
      oldDelegate.topShiftRatio != topShiftRatio ||
      oldDelegate.aspectRatio != aspectRatio;
}

class _TrackHeading extends StatelessWidget {
  const _TrackHeading({
    required this.controller,
    required this.compact,
    this.tight = false,
    this.isLandscape = false,
    this.textAlign = TextAlign.center,
  });

  final PlaybackController controller;
  final bool compact;
  final bool tight;
  final bool isLandscape;
  final TextAlign textAlign;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    final track = controller.current;
    if (track == null) return const SizedBox.shrink();
    final headingStyle = context
        .select<
          AppSettings,
          ({
            double? trackSize,
            int trackWeight,
            double? workSize,
            double innerGap,
          })
        >(
          (s) => isLandscape
              ? (
                  trackSize:
                      s.lyricRenderParams.landscapeTrackTitleFontSizeOverride,
                  trackWeight:
                      s.lyricRenderParams.landscapeTrackTitleFontWeightValue,
                  workSize:
                      s.lyricRenderParams.landscapeWorkTitleFontSizeOverride,
                  innerGap: s.lyricRenderParams.landscapeTitleInnerGap,
                )
              : (
                  trackSize:
                      s.lyricRenderParams.coverTrackTitleFontSizeOverride,
                  trackWeight:
                      s.lyricRenderParams.coverTrackTitleFontWeightValue,
                  workSize: s.lyricRenderParams.coverWorkTitleFontSizeOverride,
                  innerGap: s.lyricRenderParams.coverTitleInnerGap,
                ),
        );
    final workTitle = cleanPlayerWorkTitle(track.workTitle);
    final path = track.groupPath.trim();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: textAlign == TextAlign.left
          ? CrossAxisAlignment.stretch
          : CrossAxisAlignment.center,
      children: [
        // 曲目名：完整显示不截断（可换行）。
        PlayerTranslatedText(
          key: const Key('player-track-title'),
          text: track.trackTitle,
          scene: TranslationScene.fileName,
          textAlign: textAlign,
          style: (theme.textTheme.titleLarge ?? const TextStyle()).copyWith(
            color: colors.foreground,
            fontWeight: LyricRenderParams.weightFromValue(
              headingStyle.trackWeight,
            ),
            fontSize:
                headingStyle.trackSize ?? (tight ? 17.5 : (compact ? 19 : 22)),
            height: 1.22,
          ),
        ),
        SizedBox(height: headingStyle.innerGap),
        // 作品标题一行、文件路径另起一行（弱化副文字）。
        PlayerTranslatedText(
          key: const Key('player-work-title'),
          text: workTitle,
          scene: TranslationScene.title,
          textAlign: textAlign,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.foregroundMuted,
            fontSize: headingStyle.workSize ?? (compact ? 11.5 : 12.5),
            height: 1.3,
          ),
        ),
        if (path.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Text(
              path,
              key: const Key('player-path'),
              textAlign: textAlign,
              softWrap: true,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.foregroundSubtle,
                fontSize: compact ? 10 : 10.5,
                height: 1.2,
              ),
            ),
          ),
      ],
    );
  }
}

// -----------------------------------------------------------------------------
// 次级动作行（睡眠模式 / A-B / 收藏 / 合并声道 / 选择字幕 / 作品详情）
// -----------------------------------------------------------------------------

class _SecondaryActionsRow extends StatelessWidget {
  const _SecondaryActionsRow({
    required this.controller,
    required this.onOpenMarkers,
    this.tight = false,
    this.direction = Axis.horizontal,
  });

  final PlaybackController controller;
  final VoidCallback onOpenMarkers;
  final bool tight;
  final Axis direction;

  @override
  Widget build(BuildContext context) {
    final track = controller.current;
    final colors = PlayerColors.of(context);
    final reviews = context.watch<UserReviewsState>();
    final work = track == null
        ? null
        : workForTrack(track, controller.currentWork);
    final isFavorite = work != null && reviews.isMarked(work);
    final sleep = controller.sleepTimer;
    final loop = controller.abLoop;
    final monoEnabled = controller.monoChannelEnabled;

    List<Widget> buildLeading(double actionSize, double actionIconSize) => [
      _RoundAction(
        key: const Key('player-sleep'),
        icon: Icons.bedtime_rounded,
        tooltip: '睡眠模式',
        active: sleep.isActive,
        badge: _sleepBadge(sleep),
        boxSize: actionSize,
        iconSize: actionIconSize,
        onTap: () => unawaited(showSleepTimerSheet(context)),
      ),
      _RoundAction(
        key: const Key('player-ab-loop'),
        icon: Icons.linear_scale_rounded,
        tooltip: _abTooltip(loop),
        active: loop.enabled,
        badge: loop.isComplete ? 'A-B' : (loop.a != null ? 'A' : null),
        boxSize: actionSize,
        iconSize: actionIconSize,
        onTap: () => _cycleAbLoop(context),
        onLongPress: () => unawaited(
          handleAbButtonLongPress(
            context,
            controller,
            onOpenManager: onOpenMarkers,
          ),
        ),
      ),
      _RoundAction(
        key: const Key('player-favorite'),
        icon: isFavorite ? Icons.star_rounded : Icons.star_outline_rounded,
        tooltip: isFavorite ? '取消收藏（在听）' : '收藏并标记为在听',
        active: isFavorite,
        activeColor: colors.favoriteActiveColor,
        boxSize: actionSize,
        iconSize: actionIconSize,
        onTap: () => unawaited(_toggleFavorite(context, work, isFavorite)),
      ),
    ];

    List<Widget> buildTrailing(double actionSize, double actionIconSize) => [
      if (monoEnabled)
        _RoundAction(
          key: const Key('player-mono-channel'),
          icon: Icons.call_merge_rounded,
          tooltip: '关闭合并声道',
          active: true,
          boxSize: actionSize,
          iconSize: actionIconSize,
          onTap: () => unawaited(controller.setMonoChannelEnabled(false)),
        ),
      _RoundAction(
        key: const Key('player-lyric-source'),
        icon: Icons.subtitles_rounded,
        tooltip: '选择字幕',
        active: controller.hasLyric,
        boxSize: actionSize,
        iconSize: actionIconSize,
        onTap: () => unawaited(showLyricSourceSheet(context, controller)),
      ),
      _RoundAction(
        key: const Key('player-work-detail'),
        icon: Icons.album_rounded,
        tooltip: '作品详情',
        boxSize: actionSize,
        iconSize: actionIconSize,
        onTap: () {
          if (track == null) return;
          final work = workForTrack(track, controller.currentWork);
          // 播放页压在根 Navigator（全屏无底栏）上：直接 push 详情会让详情页
          // 脱离 AppShell、没有底部控制栏。先关闭播放页，再把详情压回内部
          // Navigator，保持底栏与迷你播放器常驻。
          final rootNavigator = Navigator.of(context, rootNavigator: true);
          unawaited(() async {
            final popped = await rootNavigator.maybePop();
            // 未真正关闭（例如内层浮层拦截）时不把详情压在播放页下面。
            if (!popped) return;
            await AppRoutes.openWorkOnShell(work);
          }());
        },
      ),
    ];

    if (direction == Axis.vertical) {
      final actionSize = tight ? 36.0 : 40.0;
      final actionIconSize = tight ? 18.0 : 20.0;
      final gap = tight ? 6.0 : 8.0;
      final items = [
        ...buildLeading(actionSize, actionIconSize),
        ...buildTrailing(actionSize, actionIconSize),
      ];
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) SizedBox(height: gap),
            items[i],
          ],
        ],
      );
    }

    return SizedBox(
      height: tight ? 40 : 44,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 260;
          final actionSize = constraints.maxWidth < 224
              ? math.max(28.0, (constraints.maxWidth / 6.2).floorToDouble())
              : (narrow ? 36.0 : 40.0);
          final actionIconSize = actionSize < 34 ? 17.0 : 20.0;
          final gap = narrow ? 0.0 : 2.0;
          final leading = buildLeading(actionSize, actionIconSize);
          final trailing = buildTrailing(actionSize, actionIconSize);
          return Row(
            children: [
              for (var i = 0; i < leading.length; i++) ...[
                if (i > 0) SizedBox(width: gap),
                leading[i],
              ],
              const Spacer(),
              for (var i = 0; i < trailing.length; i++) ...[
                if (i > 0) SizedBox(width: gap),
                trailing[i],
              ],
            ],
          );
        },
      ),
    );
  }

  static Future<void> _toggleFavorite(
    BuildContext context,
    Work? work,
    bool marked,
  ) async {
    if (work == null) return;
    if (!context.read<AuthState>().isLoggedIn) {
      showSnack(context, '请先登录后再收藏', error: true);
      return;
    }
    final error = await context.read<UserReviewsState>().toggleListening(work);
    if (!context.mounted) return;
    if (error != null) {
      showSnack(context, error, error: true);
      return;
    }
    showSnack(context, marked ? '已取消收藏（在听）' : '已收藏，进度标记为在听');
  }

  /// A-B 按钮单击状态循环：初始 → 标记 A → 标记 B 并循环 → 取消。
  void _cycleAbLoop(BuildContext context) {
    final loop = controller.abLoop;
    if (loop.a == null && loop.b == null) {
      controller.setLoopPointA(controller.position);
      showSnack(
        context,
        '已标记 A 点 ${FormatUtils.duration(controller.position)}',
      );
      return;
    }
    if (loop.a != null && loop.b == null) {
      final aPoint = loop.a!;
      controller.setLoopPointB(controller.position);
      final updated = controller.abLoop;
      if (updated.isComplete) {
        controller.setAbLoopEnabled(true);
        showSnack(context, '已标记 B 点，开始 A-B 循环');
      } else {
        showSnack(
          context,
          'B 点需在 A 点 ${FormatUtils.duration(aPoint)} 之后',
          error: true,
        );
      }
      return;
    }
    controller.clearAbLoop();
    showSnack(context, '已取消 A-B 循环');
  }

  /// 长按：标记命名保存 / 标记管理（由 marker_menu 处理）。
  static String _abTooltip(AbLoopState loop) {
    if (loop.isComplete) {
      return loop.enabled ? '取消 A-B 循环（长按管理标记）' : '开启 A-B 循环（长按管理标记）';
    }
    if (loop.a != null) return '标记 B 点（长按保存标记点）';
    return '标记 A 点（长按标记管理）';
  }

  static String? _sleepBadge(SleepTimerState sleep) {
    if (!sleep.isActive) return null;
    if (sleep.mode == SleepTimerMode.endOfTrack) return '曲末';
    final remaining = sleep.remaining;
    if (remaining == null) return '定时';
    if (remaining.inHours > 0) return '${remaining.inHours}h';
    if (remaining.inMinutes > 0) return '${remaining.inMinutes}m';
    return '${remaining.inSeconds}s';
  }
}

class _RoundAction extends StatelessWidget {
  const _RoundAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.onLongPress,
    this.active = false,
    this.activeColor,
    this.badge,
    this.boxSize = 40,
    this.iconSize = 20,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  final bool active;
  final Color? activeColor;
  final String? badge;
  final double boxSize;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    final color = active
        ? (activeColor ?? colors.foreground)
        : colors.foregroundSecondary;
    final circleSize = boxSize - 4;
    return PlayerNoRippleButton(
      tooltip: tooltip,
      onTap: onTap,
      onLongPress: onLongPress,
      width: boxSize,
      height: boxSize,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Container(
            width: circleSize,
            height: circleSize,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: colors.actionFill(active),
            ),
            child: Icon(icon, color: color, size: iconSize),
          ),
          if (badge != null)
            Positioned(
              right: -2,
              top: -2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  borderRadius: AppRadius.radiusPill,
                ),
                child: Text(
                  badge!,
                  style: TextStyle(
                    color: theme.colorScheme.onPrimary,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w700,
                    height: 1.2,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 进度条（缓冲 + A-B 标记 + 拖动预览）
// -----------------------------------------------------------------------------

class _ProgressRow extends StatefulWidget {
  const _ProgressRow({required this.controller, this.tight = false});

  final PlaybackController controller;
  final bool tight;

  @override
  State<_ProgressRow> createState() => _ProgressRowState();
}

class _ProgressRowState extends State<_ProgressRow> {
  /// Slider 轨道真实内边距：overlayRadius(14)*2/2 = 14。
  static const double _sliderTrackInset = 14.0;

  bool _dragging = false;
  Duration _dragValue = Duration.zero;
  PlaybackMarker? _snappedMarker;

  @override
  Widget build(BuildContext context) {
    // 独立订阅位置 / 缓冲 / 标记与控制器，避免位置高频推进触发整页重建。
    return RepaintBoundary(
      child: ListenableBuilder(
        listenable: Listenable.merge([
          widget.controller,
          widget.controller.positionListenable,
          widget.controller.bufferedPositionListenable,
          widget.controller.markerStore,
        ]),
        builder: (context, _) => _buildRow(context),
      ),
    );
  }

  Widget _buildRow(BuildContext context) {
    final controller = widget.controller;
    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    final totalMs = math.max(controller.duration.inMilliseconds, 1);
    final displayed = _dragging ? _dragValue : controller.position;
    final valueMs = displayed.inMilliseconds.clamp(0, totalMs).toDouble();
    final bufferedMs = controller.bufferedPosition.inMilliseconds
        .clamp(0, totalMs)
        .toDouble();
    final loop = controller.abLoop;
    final markers = controller.markers;

    double ratio(Duration value) =>
        (value.inMilliseconds / totalMs).clamp(0.0, 1.0);

    final timeStyle = theme.textTheme.bodySmall?.copyWith(
      color: colors.progressTime,
      fontSize: 11,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

    return SizedBox(
      height: widget.tight ? 36 : 40,
      child: MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: Row(
          children: [
            SizedBox(
              width: 44,
              child: Text(
                FormatUtils.duration(displayed),
                textAlign: TextAlign.left,
                style: timeStyle,
              ),
            ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth;
                  const trackInset = _sliderTrackInset;
                  final usable = math.max(width - trackInset * 2, 1.0);
                  return Stack(
                    alignment: Alignment.center,
                    children: [
                      // 用户标记：时间段用色带，时间点用细竖线。
                      for (final marker in markers)
                        if (marker.isSegment)
                          Positioned(
                            key: Key('progress-marker-${marker.id}'),
                            left: trackInset + ratio(marker.start) * usable,
                            width: math.max(
                              (ratio(marker.end!) - ratio(marker.start)) *
                                  usable,
                              1.0,
                            ),
                            child: IgnorePointer(
                              child: Container(
                                height: 4,
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.tertiary.withValues(
                                    alpha: 0.35,
                                  ),
                                  borderRadius: BorderRadius.circular(2),
                                ),
                              ),
                            ),
                          )
                        else
                          Positioned(
                            key: Key('progress-marker-${marker.id}'),
                            left:
                                trackInset + ratio(marker.start) * usable - 1.0,
                            child: IgnorePointer(
                              child: Container(
                                width: 2,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: theme.colorScheme.tertiary.withValues(
                                    alpha: 0.8,
                                  ),
                                  borderRadius: BorderRadius.circular(1),
                                ),
                              ),
                            ),
                          ),
                      if (loop.isComplete)
                        Positioned(
                          key: const Key('progress-ab-band'),
                          left: trackInset + ratio(loop.a!) * usable,
                          width: math.max(
                            (ratio(loop.b!) - ratio(loop.a!)) * usable,
                            1.0,
                          ),
                          child: IgnorePointer(
                            child: Container(
                              height: 6,
                              decoration: BoxDecoration(
                                color: colors.abEndColor.withValues(
                                  alpha: 0.28,
                                ),
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ),
                          ),
                        ),
                      SliderTheme(
                        data: SliderTheme.of(context).copyWith(
                          trackHeight: 3,
                          activeTrackColor: colors.sliderActive,
                          inactiveTrackColor: colors.sliderInactive,
                          secondaryActiveTrackColor: colors.sliderBuffered,
                          thumbColor: colors.sliderActive,
                          overlayColor: colors.sliderOverlay,
                          thumbShape: const RoundSliderThumbShape(
                            enabledThumbRadius: 6,
                          ),
                          overlayShape: const RoundSliderOverlayShape(
                            overlayRadius: 14,
                          ),
                        ),
                        child: Slider(
                          key: const Key('player-seek'),
                          min: 0,
                          max: totalMs.toDouble(),
                          value: valueMs,
                          secondaryTrackValue: bufferedMs,
                          onChangeStart: _updateDrag,
                          onChanged: _updateDrag,
                          onChangeEnd: (value) {
                            final target = _snappedMarker == null
                                ? Duration(milliseconds: value.round())
                                : _dragValue;
                            setState(() {
                              _dragging = false;
                              _dragValue = Duration.zero;
                              _snappedMarker = null;
                            });
                            unawaited(controller.seek(target));
                          },
                        ),
                      ),
                      if (loop.a != null)
                        Positioned(
                          key: const Key('progress-ab-a'),
                          left: trackInset + ratio(loop.a!) * usable - 7,
                          top: 0,
                          bottom: 0,
                          child: _AbMarker(
                            enabled: loop.enabled,
                            label: 'A',
                            color: colors.abPointColor,
                          ),
                        ),
                      if (loop.b != null)
                        Positioned(
                          key: const Key('progress-ab-b'),
                          left: trackInset + ratio(loop.b!) * usable - 7,
                          top: 0,
                          bottom: 0,
                          child: _AbMarker(
                            enabled: loop.enabled,
                            label: 'B',
                            color: colors.abEndColor,
                          ),
                        ),
                      if (_snappedMarker != null)
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: IgnorePointer(
                            child: Center(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.snapPillBg,
                                  borderRadius: AppRadius.radiusPill,
                                ),
                                child: Text(
                                  '吸附「${_snappedMarker!.name}」',
                                  softWrap: true,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: theme.colorScheme.tertiary,
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
            SizedBox(
              width: 44,
              child: Text(
                FormatUtils.duration(Duration(milliseconds: totalMs)),
                textAlign: TextAlign.right,
                style: timeStyle,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 拖动 seek 时吸附到 ±500ms 内的标记点/时间段端点。
  void _updateDrag(double value) {
    final raw = Duration(milliseconds: value.round());
    final snap = _snapToMarker(raw);
    final snapped = snap?.$2;
    if (snapped?.id != _snappedMarker?.id) {
      unawaited(HapticFeedback.selectionClick());
    }
    setState(() {
      _dragging = true;
      _dragValue = snap?.$1 ?? raw;
      _snappedMarker = snapped;
    });
  }

  (Duration, PlaybackMarker)? _snapToMarker(Duration raw) {
    const maxDistanceMs = 500;
    final rawMs = raw.inMilliseconds;
    var bestDistance = maxDistanceMs + 1;
    Duration? bestTime;
    PlaybackMarker? bestMarker;
    for (final marker in widget.controller.markers) {
      final candidates = <Duration>[
        marker.start,
        if (marker.isSegment) marker.end!,
      ];
      for (final candidate in candidates) {
        final distance = (candidate.inMilliseconds - rawMs).abs();
        if (distance > maxDistanceMs || distance >= bestDistance) continue;
        bestDistance = distance;
        bestTime = candidate;
        bestMarker = marker;
      }
    }
    if (bestMarker == null || bestTime == null) return null;
    return (bestTime, bestMarker);
  }
}

class _AbMarker extends StatelessWidget {
  const _AbMarker({
    required this.enabled,
    required this.label,
    required this.color,
  });

  final bool enabled;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final effective = enabled ? color : color.withValues(alpha: 0.45);
    return IgnorePointer(
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 0.5),
              decoration: BoxDecoration(
                color: effective,
                borderRadius: BorderRadius.circular(3),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.35),
                    blurRadius: 2,
                  ),
                ],
              ),
              child: Text(
                label,
                style: const TextStyle(
                  color: Colors.black87,
                  fontSize: 8.5,
                  fontWeight: FontWeight.w800,
                  height: 1.1,
                ),
              ),
            ),
            Container(
              width: 2,
              height: 10,
              decoration: BoxDecoration(
                color: effective,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// -----------------------------------------------------------------------------
// 主控件行：队列 / 上一首 / 播放暂停 / 下一首 / 循环
// -----------------------------------------------------------------------------

class _MainControlsRow extends StatelessWidget {
  const _MainControlsRow({
    required this.controller,
    required this.compact,
    required this.onToggleQueue,
    this.tight = false,
    this.queueActiveProgress = 0.0,
  });

  final PlaybackController controller;
  final bool compact;
  final bool tight;
  final VoidCallback onToggleQueue;

  /// 播放列表激活进度（0.0 = 非队列页，1.0 = 队列页），驱动底部按钮平滑变色。
  final double queueActiveProgress;

  @override
  Widget build(BuildContext context) {
    final queueActive = queueActiveProgress >= 0.5;
    return LayoutBuilder(
      builder: (context, constraints) {
        final tinyNarrow = constraints.maxWidth < 212;
        final ultraNarrow = constraints.maxWidth < 252;
        final iconSize = tinyNarrow ? 19.0 : (ultraNarrow ? 21.0 : 24.0);
        final skipSize = tinyNarrow
            ? 22.0
            : (ultraNarrow ? 25.0 : (tight ? 28.0 : (compact ? 30.0 : 34.0)));
        final paddingBoost = tinyNarrow ? 10.0 : (ultraNarrow ? 12.0 : 18.0);
        final circleBoost = tight || ultraNarrow ? 8.0 : 10.0;
        final row = Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            _MainIconButton(
              key: const Key('player-queue'),
              icon: Icons.queue_music_rounded,
              tooltip: queueActive ? '收起播放列表' : '播放队列',
              iconSize: iconSize,
              placeholderPadding: paddingBoost,
              circlePadding: circleBoost,
              activeProgress: queueActiveProgress,
              onTap: onToggleQueue,
            ),
            _MainIconButton(
              key: const Key('player-previous'),
              icon: Icons.skip_previous_rounded,
              tooltip: '上一首',
              iconSize: skipSize,
              placeholderPadding: paddingBoost,
              circlePadding: circleBoost,
              onTap: () => unawaited(controller.previous()),
            ),
            _PlayPauseButton(
              controller: controller,
              compact: compact,
              tight: tight,
              ultraNarrow: ultraNarrow,
              tinyNarrow: tinyNarrow,
            ),
            _MainIconButton(
              key: const Key('player-next'),
              icon: Icons.skip_next_rounded,
              tooltip: '下一首',
              iconSize: skipSize,
              placeholderPadding: paddingBoost,
              circlePadding: circleBoost,
              onTap: () => unawaited(controller.next()),
            ),
            _MainIconButton(
              key: const Key('player-repeat'),
              icon: _queueModeIcon(_queueModeOf(controller)),
              tooltip:
                  '播放模式：${_queueModeLabel(_queueModeOf(controller))}（点击切换）',
              iconSize: iconSize,
              placeholderPadding: paddingBoost,
              circlePadding: circleBoost,
              onTap: () => unawaited(_cycleQueueMode(controller)),
            ),
          ],
        );
        if (constraints.maxWidth < 180) {
          return Center(
            child: FittedBox(fit: BoxFit.scaleDown, child: row),
          );
        }
        return row;
      },
    );
  }
}

class _MainIconButton extends StatelessWidget {
  const _MainIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.iconSize = 24,
    this.placeholderPadding = 18,
    this.circlePadding = 10,
    this.activeProgress = 0.0,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  final double iconSize;
  final double placeholderPadding;
  final double circlePadding;
  final double activeProgress;

  @override
  Widget build(BuildContext context) {
    final colors = PlayerColors.of(context);
    final placeholder = iconSize + placeholderPadding;
    final t = activeProgress.clamp(0.0, 1.0);
    final fillColor = Color.lerp(
      colors.mainButtonFillActive.withValues(alpha: 0),
      colors.mainButtonFillActive,
      t,
    )!;
    final iconColor = Color.lerp(
      colors.mainButtonIconInactive,
      colors.mainButtonIconActive,
      t,
    )!;
    return PlayerNoRippleButton(
      tooltip: tooltip,
      onTap: onTap,
      width: placeholder,
      height: placeholder,
      // active/inactive 使用完全相同的固定占位，避免高亮圆导致图标横向位移。
      child: SizedBox(
        width: placeholder,
        height: placeholder,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (t > 0.001)
              Container(
                width: iconSize + circlePadding,
                height: iconSize + circlePadding,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: fillColor,
                ),
              ),
            Icon(icon, size: iconSize, color: iconColor),
          ],
        ),
      ),
    );
  }
}

class _PlayPauseButton extends StatelessWidget {
  const _PlayPauseButton({
    required this.controller,
    required this.compact,
    this.tight = false,
    this.ultraNarrow = false,
    this.tinyNarrow = false,
  });

  final PlaybackController controller;
  final bool compact;
  final bool tight;
  final bool ultraNarrow;
  final bool tinyNarrow;

  @override
  Widget build(BuildContext context) {
    final colors = PlayerColors.of(context);
    final size = tinyNarrow
        ? 42.0
        : (ultraNarrow ? 48.0 : (tight ? 54.0 : (compact ? 62.0 : 74.0)));
    final busy = controller.isLoading || controller.isBuffering;
    return PlayerNoRippleButton(
      key: const Key('player-play-pause'),
      tooltip: controller.isPlaying ? '暂停' : '播放',
      width: size + 12,
      height: size + 12,
      pressedScale: 0.94,
      pressedOpacity: 0.86,
      onTap: () => unawaited(controller.togglePlay()),
      child: SizedBox(
        width: size + 12,
        height: size + 12,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 缓冲中：围绕播放/暂停键的环形进度（不再用角标文字）。
            if (busy)
              SizedBox(
                width: size + 10,
                height: size + 10,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: colors.playButtonBusy,
                ),
              ),
            Container(
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.playButtonFill,
                boxShadow: [
                  BoxShadow(
                    color: colors.playButtonShadow,
                    blurRadius: 18,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
              child: Center(
                child: Icon(
                  controller.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  size: size * 0.56,
                  color: colors.playButtonIcon,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 歌词页标题与歌词列表之间的垂直间距：响应设置中竖/横屏各自保存的调参覆盖值。
class _LyricsHeadingGap extends StatelessWidget {
  const _LyricsHeadingGap({
    required this.defaultHeight,
    this.isLandscape = false,
  });

  final double defaultHeight;
  final bool isLandscape;

  @override
  Widget build(BuildContext context) {
    final override = context.select<AppSettings, double?>(
      (s) => s.lyricRenderParams
          .forLyrics(isLandscape: isLandscape)
          .headingGapOverride,
    );
    return SizedBox(height: override ?? defaultHeight);
  }
}

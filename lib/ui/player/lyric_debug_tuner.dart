import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../state/app_settings.dart';
import '../../state/lyric_render_params.dart';
import 'player_colors.dart';
import 'player_common.dart';

export '../../state/lyric_render_params.dart';

/// 参数调参小窗当前展示的页面作用域。
enum PlayerTunerScope { cover, lyrics, landscapeLayout, landscapeLyrics }

/// 播放页调参浮窗的临时状态（预览开关及无 Settings 注入时的内存兜底）。
class LyricDebugTuner extends ChangeNotifier {
  LyricDebugTuner._();

  static final LyricDebugTuner instance = LyricDebugTuner._();

  LyricRenderParams _params = LyricRenderParams.defaults;
  bool _previewTimestamps = false;

  LyricRenderParams get params => _params;

  /// 是否强制在每句上方预览自由滑动时间戳（方便持续微调时间戳字号/透明度）。
  bool get previewTimestamps => _previewTimestamps;

  void update(LyricRenderParams next) {
    if (next == _params) return;
    _params = next;
    notifyListeners();
  }

  void updateWith(LyricRenderParams Function(LyricRenderParams current) build) {
    update(build(_params));
  }

  void setPreviewTimestamps(bool value) {
    if (_previewTimestamps == value) return;
    _previewTimestamps = value;
    notifyListeners();
  }

  void reset() {
    if (_params == LyricRenderParams.defaults && !_previewTimestamps) return;
    _params = LyricRenderParams.defaults;
    _previewTimestamps = false;
    notifyListeners();
  }
}

/// 播放页（封面页与歌词页）可拖动参数调整浮窗：实时调整渲染参数并自动持久保留至 [AppSettings]。
class LyricDebugTunerOverlay extends StatefulWidget {
  const LyricDebugTunerOverlay({
    super.key,
    required this.onClose,
    this.isLandscape = false,
    this.activeScope = PlayerTunerScope.lyrics,
  });

  final VoidCallback onClose;
  final bool isLandscape;
  final PlayerTunerScope activeScope;

  @override
  State<LyricDebugTunerOverlay> createState() => _LyricDebugTunerOverlayState();
}

class _LyricDebugTunerOverlayState extends State<LyricDebugTunerOverlay> {
  static const List<String> _lyricsTabTitles = <String>[
    '排版',
    '间距边界',
    '透明时间',
    '动画进度',
  ];
  static const List<String> _coverTabTitles = <String>['布局封面', '标题歌词', '切句动效'];
  static const List<String> _landscapeLayoutTabTitles = <String>[
    '分栏边距',
    '左栏与右栏',
  ];

  AppSettings? _settings;
  late PlayerTunerScope _scope = widget.activeScope;
  int _lyricsTabIndex = 0;
  int _coverTabIndex = 0;
  int _landscapeLayoutTabIndex = 0;
  int _landscapeLyricsTabIndex = 0;
  bool _minimized = false;
  bool _translucent = false;
  bool _copied = false;
  Timer? _copiedTimer;
  Offset? _offset;

  @override
  void initState() {
    super.initState();
    _scope = widget.activeScope;
    LyricDebugTuner.instance.addListener(_onChanged);
  }

  @override
  void didUpdateWidget(covariant LyricDebugTunerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.activeScope != oldWidget.activeScope) {
      _scope = widget.activeScope;
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    AppSettings? next;
    try {
      next = Provider.of<AppSettings>(context, listen: false);
    } catch (_) {
      next = null;
    }
    if (!identical(_settings, next)) {
      _settings?.removeListener(_onChanged);
      _settings = next;
      _settings?.addListener(_onChanged);
    }
  }

  @override
  void dispose() {
    _settings?.removeListener(_onChanged);
    LyricDebugTuner.instance.removeListener(_onChanged);
    _copiedTimer?.cancel();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  LyricRenderParams get _currentParams =>
      _settings?.lyricRenderParams ?? LyricDebugTuner.instance.params;

  void _updateParams(LyricRenderParams Function(LyricRenderParams current) fn) {
    final settings = _settings;
    if (settings != null) {
      settings.lyricRenderParams = fn(settings.lyricRenderParams);
      return;
    }
    LyricDebugTuner.instance.updateWith(fn);
  }

  void _resetAll() {
    final settings = _settings;
    if (settings != null) {
      settings.lyricRenderParams = LyricRenderParams.defaults;
    }
    LyricDebugTuner.instance.reset();
  }

  void _copyParams(bool isDark) {
    final report = _currentParams.formatReport(isDark: isDark);
    unawaited(Clipboard.setData(ClipboardData(text: report)));
    _copiedTimer?.cancel();
    setState(() => _copied = true);
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      _copiedTimer = null;
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = PlayerColors.of(context);
    final tuner = LyricDebugTuner.instance;
    final params = _currentParams;
    final modified = params.modifiedCount;
    final safePadding = MediaQuery.paddingOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxW = constraints.maxWidth;
        final maxH = constraints.maxHeight;
        final safeLeft = safePadding.left;
        final safeTop = safePadding.top;
        final availW = math.max(
          180.0,
          maxW - safePadding.left - safePadding.right,
        );
        final availH = math.max(
          120.0,
          maxH - safePadding.top - safePadding.bottom,
        );

        final panelWidth = _minimized
            ? math.min(208.0, availW - 12)
            : math.min(
                widget.isLandscape ? 304.0 : 318.0,
                math.max(220.0, availW - 16),
              );
        final panelHeight = _minimized
            ? 38.0
            : math.min(
                358.0,
                math.max(204.0, availH * (widget.isLandscape ? 0.88 : 0.46)),
              );

        final minX = safeLeft + 6.0;
        final maxX = math.max(minX, safeLeft + availW - panelWidth - 6.0);
        final minY = safeTop + 6.0;
        final maxY = math.max(minY, safeTop + availH - panelHeight - 6.0);

        final defaultOffset = widget.isLandscape
            ? Offset(
                safeLeft + 10.0,
                safeTop + math.max(6.0, (availH - panelHeight) / 2),
              )
            : Offset(
                safeLeft + math.max(6.0, (availW - panelWidth) / 2),
                safeTop + math.max(46.0, availH - panelHeight - 128.0),
              );

        final rawOffset = _offset ?? defaultOffset;
        final left = rawOffset.dx.clamp(minX, maxX);
        final top = rawOffset.dy.clamp(minY, maxY);

        final bgColor = colors.isDark
            ? const Color(0xFF17171D)
                  .withValues(alpha: _translucent ? 0.56 : 0.90)
            : Colors.white.withValues(alpha: _translucent ? 0.62 : 0.93);
        final borderColor = colors.isDark
            ? Colors.white.withValues(alpha: 0.16)
            : Colors.black.withValues(alpha: 0.12);

        return Stack(
          children: [
            Positioned(
              left: left,
              top: top,
              width: panelWidth,
              height: panelHeight,
              child: Material(
                key: const Key('lyrics-debug-tuner-panel'),
                color: bgColor,
                elevation: 8,
                shadowColor: Colors.black.withValues(alpha: 0.35),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: borderColor, width: 0.9),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    _buildHeader(
                      context,
                      colors: colors,
                      modified: modified,
                      onDragUpdate: (delta) {
                        setState(() {
                          final current = _offset ?? Offset(left, top);
                          _offset = Offset(
                            (current.dx + delta.dx).clamp(minX, maxX),
                            (current.dy + delta.dy).clamp(minY, maxY),
                          );
                        });
                      },
                    ),
                    if (!_minimized) ...[
                      Divider(height: 1, thickness: 0.7, color: borderColor),
                      _buildScopeBar(context, params: params, colors: colors),
                      Divider(height: 1, thickness: 0.7, color: borderColor),
                      _buildTabBar(context, colors),
                      Divider(height: 1, thickness: 0.7, color: borderColor),
                      Expanded(
                        child: _buildTabBody(
                          context,
                          tuner: tuner,
                          params: params,
                          colors: colors,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context, {
    required PlayerColors colors,
    required int modified,
    required ValueChanged<Offset> onDragUpdate,
  }) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return SizedBox(
      height: 36,
      child: Row(
        children: [
          Expanded(
            child: GestureDetector(
              key: const Key('lyrics-debug-tuner-drag'),
              behavior: HitTestBehavior.opaque,
              onPanUpdate: (details) => onDragUpdate(details.delta),
              child: Padding(
                padding: const EdgeInsets.only(left: 8, right: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.drag_indicator_rounded,
                      size: 16,
                      color: colors.foregroundSubtle,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        _copied
                            ? '已复制参数'
                            : modified > 0
                            ? '界面参数($modified)'
                            : '界面参数',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: _copied ? accent : colors.foreground,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          if (!_minimized) ...[
            _headerIconButton(
              key: const Key('lyrics-debug-tuner-copy'),
              tooltip: '复制当前参数',
              icon: _copied ? Icons.check_rounded : Icons.copy_rounded,
              color: _copied ? accent : colors.foregroundSecondary,
              onTap: () => _copyParams(colors.isDark),
            ),
            _headerIconButton(
              key: const Key('lyrics-debug-tuner-reset'),
              tooltip: '恢复默认值',
              icon: Icons.restart_alt_rounded,
              color: modified > 0 ? accent : colors.foregroundSubtle,
              onTap: _resetAll,
            ),
            _headerIconButton(
              key: const Key('lyrics-debug-tuner-opacity'),
              tooltip: _translucent ? '恢复不透明背景' : '半透明查看底层歌词',
              icon: _translucent
                  ? Icons.visibility_rounded
                  : Icons.visibility_outlined,
              color: _translucent ? accent : colors.foregroundSecondary,
              onTap: () => setState(() => _translucent = !_translucent),
            ),
          ],
          _headerIconButton(
            key: const Key('lyrics-debug-tuner-minimize'),
            tooltip: _minimized ? '展开调参窗口' : '折叠调参窗口',
            icon: _minimized
                ? Icons.open_in_full_rounded
                : Icons.minimize_rounded,
            color: colors.foregroundSecondary,
            onTap: () => setState(() => _minimized = !_minimized),
          ),
          _headerIconButton(
            key: const Key('lyrics-debug-tuner-close'),
            tooltip: '关闭调参窗口',
            icon: Icons.close_rounded,
            color: colors.foregroundSecondary,
            onTap: widget.onClose,
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _headerIconButton({
    required Key key,
    required String tooltip,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return PlayerNoRippleButton(
      key: key,
      tooltip: tooltip,
      width: 26,
      height: 28,
      onTap: onTap,
      child: Icon(icon, size: 15, color: color),
    );
  }

  Widget _buildScopeBar(
    BuildContext context, {
    required LyricRenderParams params,
    required PlayerColors colors,
  }) {
    final accent = Theme.of(context).colorScheme.primary;
    final lyricsMod = params.lyricsModifiedCount;
    final coverMod = params.coverModifiedCount;
    final layoutMod = params.landscapeLayoutModifiedCount;
    final landscapeLyricsMod = params.landscapeLyricsModifiedCount;
    return SizedBox(
      height: 26,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        child: Row(
          children: [
            _scopeButton(
              key: const Key('lyrics-debug-scope-lyrics'),
              label: lyricsMod > 0 ? '竖屏词($lyricsMod)' : '竖屏歌词',
              selected: _scope == PlayerTunerScope.lyrics,
              accent: accent,
              colors: colors,
              onTap: () => setState(() => _scope = PlayerTunerScope.lyrics),
            ),
            const SizedBox(width: 4),
            _scopeButton(
              key: const Key('lyrics-debug-scope-cover'),
              label: coverMod > 0 ? '封面($coverMod)' : '封面页',
              selected: _scope == PlayerTunerScope.cover,
              accent: accent,
              colors: colors,
              onTap: () => setState(() => _scope = PlayerTunerScope.cover),
            ),
            const SizedBox(width: 4),
            _scopeButton(
              key: const Key('lyrics-debug-scope-landscape-layout'),
              label: layoutMod > 0 ? '横布局($layoutMod)' : '横屏布局',
              selected: _scope == PlayerTunerScope.landscapeLayout,
              accent: accent,
              colors: colors,
              onTap: () =>
                  setState(() => _scope = PlayerTunerScope.landscapeLayout),
            ),
            const SizedBox(width: 4),
            _scopeButton(
              key: const Key('lyrics-debug-scope-landscape-lyrics'),
              label: landscapeLyricsMod > 0
                  ? '横屏词($landscapeLyricsMod)'
                  : '横屏歌词',
              selected: _scope == PlayerTunerScope.landscapeLyrics,
              accent: accent,
              colors: colors,
              onTap: () =>
                  setState(() => _scope = PlayerTunerScope.landscapeLyrics),
            ),
          ],
        ),
      ),
    );
  }

  Widget _scopeButton({
    required Key key,
    required String label,
    required bool selected,
    required Color accent,
    required PlayerColors colors,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        key: key,
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 3),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? accent.withValues(alpha: 0.22)
                : colors.actionFill(false),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: selected ? accent : Colors.transparent,
              width: 0.8,
            ),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              label,
              maxLines: 1,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                color: selected ? accent : colors.foregroundSecondary,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabBar(BuildContext context, PlayerColors colors) {
    final accent = Theme.of(context).colorScheme.primary;
    final titles = switch (_scope) {
      PlayerTunerScope.cover => _coverTabTitles,
      PlayerTunerScope.lyrics ||
      PlayerTunerScope.landscapeLyrics => _lyricsTabTitles,
      PlayerTunerScope.landscapeLayout => _landscapeLayoutTabTitles,
    };
    final activeIndex = switch (_scope) {
      PlayerTunerScope.cover => _coverTabIndex,
      PlayerTunerScope.lyrics => _lyricsTabIndex,
      PlayerTunerScope.landscapeLayout => _landscapeLayoutTabIndex,
      PlayerTunerScope.landscapeLyrics => _landscapeLyricsTabIndex,
    };
    final keyPrefix = switch (_scope) {
      PlayerTunerScope.cover => 'cover-debug-tab-',
      PlayerTunerScope.lyrics => 'lyrics-debug-tab-',
      PlayerTunerScope.landscapeLayout => 'landscape-layout-tab-',
      PlayerTunerScope.landscapeLyrics => 'landscape-lyrics-tab-',
    };
    return SizedBox(
      height: 28,
      child: Row(
        children: [
          for (var i = 0; i < titles.length; i++)
            Expanded(
              child: GestureDetector(
                key: Key('$keyPrefix$i'),
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() {
                  switch (_scope) {
                    case PlayerTunerScope.cover:
                      _coverTabIndex = i;
                    case PlayerTunerScope.lyrics:
                      _lyricsTabIndex = i;
                    case PlayerTunerScope.landscapeLayout:
                      _landscapeLayoutTabIndex = i;
                    case PlayerTunerScope.landscapeLyrics:
                      _landscapeLyricsTabIndex = i;
                  }
                }),
                child: Container(
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: activeIndex == i
                        ? accent.withValues(alpha: 0.14)
                        : Colors.transparent,
                    border: Border(
                      bottom: BorderSide(
                        color: activeIndex == i ? accent : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      titles[i],
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: activeIndex == i
                            ? FontWeight.w700
                            : FontWeight.w500,
                        color: activeIndex == i
                            ? accent
                            : colors.foregroundSecondary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTabBody(
    BuildContext context, {
    required LyricDebugTuner tuner,
    required LyricRenderParams params,
    required PlayerColors colors,
  }) {
    final isLandscapeLyrics = _scope == PlayerTunerScope.landscapeLyrics;
    final activeIndex = switch (_scope) {
      PlayerTunerScope.cover => _coverTabIndex,
      PlayerTunerScope.lyrics => _lyricsTabIndex,
      PlayerTunerScope.landscapeLayout => _landscapeLayoutTabIndex,
      PlayerTunerScope.landscapeLyrics => _landscapeLyricsTabIndex,
    };

    List<Widget> buildLyricsTabs(
      LyricStyleParams style,
      LyricStyleParams styleDefaults,
      void Function(LyricStyleParams Function(LyricStyleParams) fn) updateStyle,
    ) {
      return switch (activeIndex) {
        0 => _buildTypographyControls(
          params: params,
          style: style,
          styleDefaults: styleDefaults,
          isLandscapeLyrics: isLandscapeLyrics,
          colors: colors,
          onUpdateStyle: updateStyle,
        ),
        1 => _buildSpacingAndEdgeControls(
          style: style,
          styleDefaults: styleDefaults,
          isLandscapeLyrics: isLandscapeLyrics,
          colors: colors,
          onUpdateStyle: updateStyle,
        ),
        2 => _buildOpacityAndTimeControls(
          tuner: tuner,
          style: style,
          styleDefaults: styleDefaults,
          colors: colors,
          onUpdateStyle: updateStyle,
        ),
        _ => _buildAnimationAndProgressControls(
          style: style,
          styleDefaults: styleDefaults,
          colors: colors,
          onUpdateStyle: updateStyle,
        ),
      };
    }

    final children = switch (_scope) {
      PlayerTunerScope.cover => switch (activeIndex) {
        0 => _buildCoverLayoutControls(params, colors),
        1 => _buildCoverTextControls(params, colors),
        _ => _buildCoverMotionControls(params, colors),
      },
      PlayerTunerScope.landscapeLayout => switch (activeIndex) {
        0 => _buildLandscapeSplitAndMarginControls(params, colors),
        _ => _buildLandscapePanelsControls(params, colors),
      },
      PlayerTunerScope.lyrics => buildLyricsTabs(
        params.portraitLyrics,
        LyricStyleParams.defaults,
        (fn) => _updateParams(
          (c) => c.copyWith(portraitLyrics: fn(c.portraitLyrics)),
        ),
      ),
      PlayerTunerScope.landscapeLyrics => buildLyricsTabs(
        params.landscapeLyrics,
        LyricStyleParams.landscapeDefaults,
        (fn) => _updateParams(
          (c) => c.copyWith(landscapeLyrics: fn(c.landscapeLyrics)),
        ),
      ),
    };
    return SliderTheme(
      data: SliderTheme.of(context).copyWith(
        trackHeight: 2.5,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
        overlayShape: const RoundSliderOverlayShape(overlayRadius: 11),
      ),
      child: SingleChildScrollView(
        key: ValueKey<String>('${_scope.name}-$activeIndex'),
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }

  List<Widget> _buildTypographyControls({
    required LyricRenderParams params,
    required LyricStyleParams style,
    required LyricStyleParams styleDefaults,
    required bool isLandscapeLyrics,
    required PlayerColors colors,
    required void Function(LyricStyleParams Function(LyricStyleParams))
    onUpdateStyle,
  }) {
    final d = styleDefaults;
    final accent = Theme.of(context).colorScheme.primary;
    return [
      if (isLandscapeLyrics)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  '独立于竖屏歌词',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 10.5,
                    color: colors.foregroundSubtle,
                  ),
                ),
              ),
              GestureDetector(
                key: const Key('landscape-lyrics-copy-portrait'),
                onTap: () => _updateParams(
                  (c) => c.copyWith(landscapeLyrics: c.portraitLyrics),
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: accent.withValues(alpha: 0.45),
                      width: 0.8,
                    ),
                  ),
                  child: Text(
                    '复制竖屏歌词参数',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w600,
                      color: accent,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      _sliderRow(
        id: 'activeFontSize',
        label: '当前句字号',
        value: style.activeFontSize,
        min: 14.0,
        max: 28.0,
        step: 0.5,
        valueText: '${style.activeFontSize.toStringAsFixed(1)} sp',
        modified: style.activeFontSize != d.activeFontSize,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(activeFontSize: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(activeFontSize: d.activeFontSize)),
      ),
      _weightRow(
        id: 'activeFontWeight',
        label: '当前句字重',
        selected: style.activeFontWeightValue,
        options: const [400, 500, 600, 700, 800],
        modified: style.activeFontWeightValue != d.activeFontWeightValue,
        colors: colors,
        onSelected: (v) =>
            onUpdateStyle((c) => c.copyWith(activeFontWeightValue: v)),
      ),
      _sliderRow(
        id: 'inactiveFontSize',
        label: '非当前句字号',
        value: style.inactiveFontSize,
        min: 12.0,
        max: 26.0,
        step: 0.5,
        valueText: '${style.inactiveFontSize.toStringAsFixed(1)} sp',
        modified: style.inactiveFontSize != d.inactiveFontSize,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(inactiveFontSize: v)),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(inactiveFontSize: d.inactiveFontSize),
        ),
      ),
      _sliderRow(
        id: 'inactiveScale',
        label: '非当前句缩放比',
        value: style.inactiveScale,
        min: 0.75,
        max: 1.00,
        step: 0.005,
        valueText: style.inactiveScale.toStringAsFixed(3),
        modified: style.inactiveScale != d.inactiveScale,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(inactiveScale: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(inactiveScale: d.inactiveScale)),
      ),
      _weightRow(
        id: 'inactiveFontWeight',
        label: '非当前句字重',
        selected: style.inactiveFontWeightValue,
        options: const [400, 500, 600, 700],
        modified: style.inactiveFontWeightValue != d.inactiveFontWeightValue,
        colors: colors,
        onSelected: (v) =>
            onUpdateStyle((c) => c.copyWith(inactiveFontWeightValue: v)),
      ),
      _sliderRow(
        id: 'lineHeight',
        label: '行高倍数',
        value: style.lineHeight,
        min: 1.05,
        max: 1.90,
        step: 0.05,
        valueText: '${style.lineHeight.toStringAsFixed(2)}x',
        modified: style.lineHeight != d.lineHeight,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(lineHeight: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(lineHeight: d.lineHeight)),
      ),
      _sliderRow(
        id: 'letterSpacing',
        label: '字间距',
        value: style.letterSpacing,
        min: -0.5,
        max: 2.0,
        step: 0.1,
        valueText: '${style.letterSpacing.toStringAsFixed(1)} dp',
        modified: style.letterSpacing != d.letterSpacing,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(letterSpacing: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(letterSpacing: d.letterSpacing)),
      ),
      _switchRow(
        id: 'useClauseWrapping',
        label: '标点小句整体换行',
        value: style.useClauseWrapping,
        modified: style.useClauseWrapping != d.useClauseWrapping,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(useClauseWrapping: v)),
      ),
    ];
  }

  List<Widget> _buildSpacingAndEdgeControls({
    required LyricStyleParams style,
    required LyricStyleParams styleDefaults,
    required bool isLandscapeLyrics,
    required PlayerColors colors,
    required void Function(LyricStyleParams Function(LyricStyleParams))
    onUpdateStyle,
  }) {
    final d = styleDefaults;
    final defaultHeadingGap = isLandscapeLyrics ? 8.0 : 6.0;
    return [
      _sliderRow(
        id: 'cueVerticalPadding',
        label: '句间上下边距 (×2为句距)',
        value: style.cueVerticalPadding,
        min: 2.0,
        max: 24.0,
        step: 0.5,
        valueText: '${style.cueVerticalPadding.toStringAsFixed(1)} dp',
        modified: style.cueVerticalPadding != d.cueVerticalPadding,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(cueVerticalPadding: v)),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(cueVerticalPadding: d.cueVerticalPadding),
        ),
      ),
      _sliderRow(
        id: 'headingGapOverride',
        label: '标题与歌词间距',
        value: style.headingGapOverride ?? defaultHeadingGap,
        min: 0.0,
        max: 28.0,
        step: 1.0,
        valueText: style.headingGapOverride == null
            ? '自动 (${defaultHeadingGap.round()})'
            : '${style.headingGapOverride!.toStringAsFixed(0)} dp',
        modified: style.headingGapOverride != null,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(headingGapOverride: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(headingGapOverride: null)),
      ),
      _sliderRow(
        id: 'listTopPadding',
        label: '列表顶部留白',
        value: style.listTopPadding,
        min: 0.0,
        max: 48.0,
        step: 2.0,
        valueText: '${style.listTopPadding.toStringAsFixed(0)} dp',
        modified: style.listTopPadding != d.listTopPadding,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(listTopPadding: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(listTopPadding: d.listTopPadding)),
      ),
      _sliderRow(
        id: 'listBottomPadding',
        label: '列表底部留白',
        value: style.listBottomPadding,
        min: 8.0,
        max: 120.0,
        step: 4.0,
        valueText: '${style.listBottomPadding.toStringAsFixed(0)} dp',
        modified: style.listBottomPadding != d.listBottomPadding,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(listBottomPadding: v)),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(listBottomPadding: d.listBottomPadding),
        ),
      ),
      _sliderRow(
        id: 'horizontalInset',
        label: '歌词左右内边距',
        value: style.horizontalInset,
        min: 0.0,
        max: 16.0,
        step: 1.0,
        valueText: '${style.horizontalInset.toStringAsFixed(0)} dp',
        modified: style.horizontalInset != d.horizontalInset,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(horizontalInset: v)),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(horizontalInset: d.horizontalInset),
        ),
      ),
      _sliderRow(
        id: 'followAlignment',
        label: '当前句垂直锚点',
        value: style.followAlignment,
        min: 0.15,
        max: 0.70,
        step: 0.01,
        valueText: style.followAlignment.toStringAsFixed(2),
        modified: style.followAlignment != d.followAlignment,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(followAlignment: v)),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(followAlignment: d.followAlignment),
        ),
      ),
      _sliderRow(
        id: 'edgeZoneRatio',
        label: '边界淡化区高度比例',
        value: style.edgeZoneRatio,
        min: 0.00,
        max: 0.38,
        step: 0.01,
        valueText: style.edgeZoneRatio.toStringAsFixed(2),
        modified: style.edgeZoneRatio != d.edgeZoneRatio,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(edgeZoneRatio: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(edgeZoneRatio: d.edgeZoneRatio)),
      ),
      _sliderRow(
        id: 'edgeZoneMaxHeight',
        label: '边界淡化最大高度',
        value: style.edgeZoneMaxHeight,
        min: 8.0,
        max: 140.0,
        step: 2.0,
        valueText: '${style.edgeZoneMaxHeight.toStringAsFixed(0)} dp',
        modified: style.edgeZoneMaxHeight != d.edgeZoneMaxHeight,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(edgeZoneMaxHeight: v)),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(edgeZoneMaxHeight: d.edgeZoneMaxHeight),
        ),
      ),
      _sliderRow(
        id: 'edgeMinScale',
        label: '边界最小缩放',
        value: style.edgeMinScale,
        min: 0.50,
        max: 1.00,
        step: 0.01,
        valueText: style.edgeMinScale.toStringAsFixed(2),
        modified: style.edgeMinScale != d.edgeMinScale,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(edgeMinScale: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(edgeMinScale: d.edgeMinScale)),
      ),
      _sliderRow(
        id: 'edgeMinOpacity',
        label: '边界最小透明度',
        value: style.edgeMinOpacity,
        min: 0.00,
        max: 1.00,
        step: 0.02,
        valueText: style.edgeMinOpacity.toStringAsFixed(2),
        modified: style.edgeMinOpacity != d.edgeMinOpacity,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(edgeMinOpacity: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(edgeMinOpacity: d.edgeMinOpacity)),
      ),
    ];
  }

  List<Widget> _buildOpacityAndTimeControls({
    required LyricDebugTuner tuner,
    required LyricStyleParams style,
    required LyricStyleParams styleDefaults,
    required PlayerColors colors,
    required void Function(LyricStyleParams Function(LyricStyleParams))
    onUpdateStyle,
  }) {
    final d = styleDefaults;
    final isDark = colors.isDark;
    final scrollingAlpha = style.resolvedInactiveOpacity(
      following: false,
      isDark: isDark,
    );
    final plainAlpha = style.resolvedPlainOpacity(isDark: isDark);
    final timeAlpha = style.resolvedCueTimeOpacity(isDark: isDark);
    return [
      _switchRow(
        id: 'previewTimestamps',
        label: '锁定显示滑动时间戳',
        value: tuner.previewTimestamps,
        modified: tuner.previewTimestamps,
        colors: colors,
        onChanged: tuner.setPreviewTimestamps,
      ),
      _sliderRow(
        id: 'activeOpacity',
        label: '当前句不透明度',
        value: style.activeOpacity,
        min: 0.60,
        max: 1.00,
        step: 0.02,
        valueText: style.activeOpacity.toStringAsFixed(2),
        modified: style.activeOpacity != d.activeOpacity,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(activeOpacity: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(activeOpacity: d.activeOpacity)),
      ),
      _sliderRow(
        id: 'inactiveOpacityFollowing',
        label: '跟随时非当前透明度',
        value: style.inactiveOpacityFollowing,
        min: 0.12,
        max: 0.88,
        step: 0.02,
        valueText: style.inactiveOpacityFollowing.toStringAsFixed(2),
        modified: style.inactiveOpacityFollowing != d.inactiveOpacityFollowing,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(inactiveOpacityFollowing: v)),
        onReset: () => onUpdateStyle(
          (c) =>
              c.copyWith(inactiveOpacityFollowing: d.inactiveOpacityFollowing),
        ),
      ),
      _sliderRow(
        id: 'inactiveOpacityScrolling',
        label: '滑动时非当前透明度',
        value: scrollingAlpha,
        min: 0.20,
        max: 0.92,
        step: 0.01,
        valueText: scrollingAlpha.toStringAsFixed(2),
        modified: style.inactiveOpacityScrollingOverride != null,
        colors: colors,
        onChanged: (v) => onUpdateStyle(
          (c) => c.copyWith(inactiveOpacityScrollingOverride: v),
        ),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(inactiveOpacityScrollingOverride: null),
        ),
      ),
      _sliderRow(
        id: 'plainOpacity',
        label: '纯文本歌词透明度',
        value: plainAlpha,
        min: 0.30,
        max: 1.00,
        step: 0.01,
        valueText: plainAlpha.toStringAsFixed(2),
        modified: style.plainOpacityOverride != null,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(plainOpacityOverride: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(plainOpacityOverride: null)),
      ),
      _sliderRow(
        id: 'cueTimeFontSize',
        label: '时间戳字号',
        value: style.cueTimeFontSizeOverride ?? 11.0,
        min: 9.0,
        max: 16.0,
        step: 0.5,
        valueText: style.cueTimeFontSizeOverride == null
            ? '默认 (11)'
            : '${style.cueTimeFontSizeOverride!.toStringAsFixed(1)} sp',
        modified: style.cueTimeFontSizeOverride != null,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(cueTimeFontSizeOverride: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(cueTimeFontSizeOverride: null)),
      ),
      _sliderRow(
        id: 'cueTimeOpacity',
        label: '时间戳不透明度',
        value: timeAlpha,
        min: 0.15,
        max: 0.90,
        step: 0.01,
        valueText: timeAlpha.toStringAsFixed(2),
        modified: style.cueTimeOpacityOverride != null,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(cueTimeOpacityOverride: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(cueTimeOpacityOverride: null)),
      ),
      _sliderRow(
        id: 'cueTimeBottomGap',
        label: '时间戳底部间距',
        value: style.cueTimeBottomGap,
        min: 0.0,
        max: 8.0,
        step: 0.5,
        valueText: '${style.cueTimeBottomGap.toStringAsFixed(1)} dp',
        modified: style.cueTimeBottomGap != d.cueTimeBottomGap,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(cueTimeBottomGap: v)),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(cueTimeBottomGap: d.cueTimeBottomGap),
        ),
      ),
    ];
  }

  List<Widget> _buildAnimationAndProgressControls({
    required LyricStyleParams style,
    required LyricStyleParams styleDefaults,
    required PlayerColors colors,
    required void Function(LyricStyleParams Function(LyricStyleParams))
    onUpdateStyle,
  }) {
    final d = styleDefaults;
    return [
      _switchRow(
        id: 'showCueProgress',
        label: '显示当前句细进度条',
        value: style.showCueProgress,
        modified: style.showCueProgress != d.showCueProgress,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(showCueProgress: v)),
      ),
      _sliderRow(
        id: 'progressWidth',
        label: '进度条宽度',
        value: style.progressWidth,
        min: 60.0,
        max: 300.0,
        step: 5.0,
        valueText: '${style.progressWidth.toStringAsFixed(0)} dp',
        modified: style.progressWidth != d.progressWidth,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(progressWidth: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(progressWidth: d.progressWidth)),
      ),
      _sliderRow(
        id: 'progressHeight',
        label: '进度条高度',
        value: style.progressHeight,
        min: 1.0,
        max: 5.0,
        step: 0.5,
        valueText: '${style.progressHeight.toStringAsFixed(1)} dp',
        modified: style.progressHeight != d.progressHeight,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(progressHeight: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(progressHeight: d.progressHeight)),
      ),
      _sliderRow(
        id: 'progressTopGap',
        label: '进度条与歌词间距',
        value: style.progressTopGap,
        min: 0.0,
        max: 14.0,
        step: 0.5,
        valueText: '${style.progressTopGap.toStringAsFixed(1)} dp',
        modified: style.progressTopGap != d.progressTopGap,
        colors: colors,
        onChanged: (v) => onUpdateStyle((c) => c.copyWith(progressTopGap: v)),
        onReset: () =>
            onUpdateStyle((c) => c.copyWith(progressTopGap: d.progressTopGap)),
      ),
      _sliderRow(
        id: 'progressBgOpacity',
        label: '进度条底轨透明度',
        value: style.progressBgOpacity,
        min: 0.04,
        max: 0.40,
        step: 0.02,
        valueText: style.progressBgOpacity.toStringAsFixed(2),
        modified: style.progressBgOpacity != d.progressBgOpacity,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(progressBgOpacity: v)),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(progressBgOpacity: d.progressBgOpacity),
        ),
      ),
      _sliderRow(
        id: 'switchStyleDurationMs',
        label: '切句字号色彩动画',
        value: style.switchStyleDurationMs.toDouble(),
        min: 0,
        max: 600,
        step: 20,
        valueText: '${style.switchStyleDurationMs} ms',
        modified: style.switchStyleDurationMs != d.switchStyleDurationMs,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(switchStyleDurationMs: v.round())),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(switchStyleDurationMs: d.switchStyleDurationMs),
        ),
      ),
      _sliderRow(
        id: 'switchScaleDurationMs',
        label: '切句缩放动画',
        value: style.switchScaleDurationMs.toDouble(),
        min: 0,
        max: 600,
        step: 20,
        valueText: '${style.switchScaleDurationMs} ms',
        modified: style.switchScaleDurationMs != d.switchScaleDurationMs,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(switchScaleDurationMs: v.round())),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(switchScaleDurationMs: d.switchScaleDurationMs),
        ),
      ),
      _sliderRow(
        id: 'followScrollDurationMs',
        label: '跟随滚动动画',
        value: style.followScrollDurationMs.toDouble(),
        min: 80,
        max: 700,
        step: 20,
        valueText: '${style.followScrollDurationMs} ms',
        modified: style.followScrollDurationMs != d.followScrollDurationMs,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(followScrollDurationMs: v.round())),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(followScrollDurationMs: d.followScrollDurationMs),
        ),
      ),
      _sliderRow(
        id: 'collapseDurationMs',
        label: '时间/进度条展开时长',
        value: style.collapseDurationMs.toDouble(),
        min: 80,
        max: 500,
        step: 20,
        valueText: '${style.collapseDurationMs} ms',
        modified: style.collapseDurationMs != d.collapseDurationMs,
        colors: colors,
        onChanged: (v) =>
            onUpdateStyle((c) => c.copyWith(collapseDurationMs: v.round())),
        onReset: () => onUpdateStyle(
          (c) => c.copyWith(collapseDurationMs: d.collapseDurationMs),
        ),
      ),
    ];
  }

  List<Widget> _buildLandscapeSplitAndMarginControls(
    LyricRenderParams params,
    PlayerColors colors,
  ) {
    const d = LyricRenderParams.defaults;
    return [
      _sliderRow(
        id: 'landscapeLeftRatio',
        label: '左栏宽度占比',
        value: params.landscapeLeftRatio,
        min: 0.28,
        max: 0.62,
        step: 0.01,
        valueText: '${(params.landscapeLeftRatio * 100).round()}%',
        modified: params.landscapeLeftRatio != d.landscapeLeftRatio,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(landscapeLeftRatio: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(landscapeLeftRatio: d.landscapeLeftRatio),
        ),
      ),
      _sliderRow(
        id: 'landscapeColumnGapOverride',
        label: '左右两栏中缝间距',
        value: params.landscapeColumnGapOverride ?? 28.0,
        min: 8,
        max: 64,
        step: 2,
        valueText: params.landscapeColumnGapOverride == null
            ? '自动'
            : '${params.landscapeColumnGapOverride!.toStringAsFixed(0)} dp',
        modified: params.landscapeColumnGapOverride != null,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(landscapeColumnGapOverride: v)),
        onReset: () =>
            _updateParams((c) => c.copyWith(landscapeColumnGapOverride: null)),
      ),
      _sliderRow(
        id: 'landscapeRightMaxWidth',
        label: '右栏最大内容宽度',
        value: params.landscapeRightMaxWidth,
        min: 360,
        max: 900,
        step: 20,
        valueText: '${params.landscapeRightMaxWidth.toStringAsFixed(0)} dp',
        modified: params.landscapeRightMaxWidth != d.landscapeRightMaxWidth,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(landscapeRightMaxWidth: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(landscapeRightMaxWidth: d.landscapeRightMaxWidth),
        ),
      ),
      _sliderRow(
        id: 'landscapeHorizontalMarginOverride',
        label: '左右安全外边距',
        value: params.landscapeHorizontalMarginOverride ?? 28.0,
        min: 0,
        max: 64,
        step: 2,
        valueText: params.landscapeHorizontalMarginOverride == null
            ? '自动'
            : '${params.landscapeHorizontalMarginOverride!.toStringAsFixed(0)} dp',
        modified: params.landscapeHorizontalMarginOverride != null,
        colors: colors,
        onChanged: (v) => _updateParams(
          (c) => c.copyWith(landscapeHorizontalMarginOverride: v),
        ),
        onReset: () => _updateParams(
          (c) => c.copyWith(landscapeHorizontalMarginOverride: null),
        ),
      ),
      _sliderRow(
        id: 'landscapeTopMarginOverride',
        label: '顶部安全外边距',
        value: params.landscapeTopMarginOverride ?? 12.0,
        min: 0,
        max: 48,
        step: 2,
        valueText: params.landscapeTopMarginOverride == null
            ? '自动'
            : '${params.landscapeTopMarginOverride!.toStringAsFixed(0)} dp',
        modified: params.landscapeTopMarginOverride != null,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(landscapeTopMarginOverride: v)),
        onReset: () =>
            _updateParams((c) => c.copyWith(landscapeTopMarginOverride: null)),
      ),
      _sliderRow(
        id: 'landscapeBottomMarginOverride',
        label: '底部安全外边距',
        value: params.landscapeBottomMarginOverride ?? 14.0,
        min: 0,
        max: 48,
        step: 2,
        valueText: params.landscapeBottomMarginOverride == null
            ? '自动'
            : '${params.landscapeBottomMarginOverride!.toStringAsFixed(0)} dp',
        modified: params.landscapeBottomMarginOverride != null,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(landscapeBottomMarginOverride: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(landscapeBottomMarginOverride: null),
        ),
      ),
    ];
  }

  List<Widget> _buildLandscapePanelsControls(
    LyricRenderParams params,
    PlayerColors colors,
  ) {
    const d = LyricRenderParams.defaults;
    return [
      _sliderRow(
        id: 'landscapeCoverPadding',
        label: '左栏封面内缩边距',
        value: params.landscapeCoverPadding,
        min: 0,
        max: 36,
        step: 2,
        valueText: '${params.landscapeCoverPadding.toStringAsFixed(0)} dp',
        modified: params.landscapeCoverPadding != d.landscapeCoverPadding,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(landscapeCoverPadding: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(landscapeCoverPadding: d.landscapeCoverPadding),
        ),
      ),
      _sliderRow(
        id: 'landscapeCoverControlsGapOverride',
        label: '左栏封面↔底栏间距',
        value: params.landscapeCoverControlsGapOverride ?? 12.0,
        min: 0,
        max: 36,
        step: 2,
        valueText: params.landscapeCoverControlsGapOverride == null
            ? '自动'
            : '${params.landscapeCoverControlsGapOverride!.toStringAsFixed(0)} dp',
        modified: params.landscapeCoverControlsGapOverride != null,
        colors: colors,
        onChanged: (v) => _updateParams(
          (c) => c.copyWith(landscapeCoverControlsGapOverride: v),
        ),
        onReset: () => _updateParams(
          (c) => c.copyWith(landscapeCoverControlsGapOverride: null),
        ),
      ),
      _sliderRow(
        id: 'landscapeHeadingMaxHeightOverride',
        label: '右栏标题最大高度',
        value: params.landscapeHeadingMaxHeightOverride ?? 144.0,
        min: 48,
        max: 220,
        step: 4,
        valueText: params.landscapeHeadingMaxHeightOverride == null
            ? '自动'
            : '${params.landscapeHeadingMaxHeightOverride!.toStringAsFixed(0)} dp',
        modified: params.landscapeHeadingMaxHeightOverride != null,
        colors: colors,
        onChanged: (v) => _updateParams(
          (c) => c.copyWith(landscapeHeadingMaxHeightOverride: v),
        ),
        onReset: () => _updateParams(
          (c) => c.copyWith(landscapeHeadingMaxHeightOverride: null),
        ),
      ),
      _sliderRow(
        id: 'landscapeTrackTitleFontSizeOverride',
        label: '横屏曲目名字号',
        value: params.landscapeTrackTitleFontSizeOverride ?? 19.0,
        min: 13.0,
        max: 26.0,
        step: 0.5,
        valueText: params.landscapeTrackTitleFontSizeOverride == null
            ? '自动'
            : '${params.landscapeTrackTitleFontSizeOverride!.toStringAsFixed(1)} sp',
        modified: params.landscapeTrackTitleFontSizeOverride != null,
        colors: colors,
        onChanged: (v) => _updateParams(
          (c) => c.copyWith(landscapeTrackTitleFontSizeOverride: v),
        ),
        onReset: () => _updateParams(
          (c) => c.copyWith(landscapeTrackTitleFontSizeOverride: null),
        ),
      ),
      _weightRow(
        id: 'landscapeTrackTitleFontWeight',
        label: '横屏曲目名字重',
        selected: params.landscapeTrackTitleFontWeightValue,
        options: const [400, 500, 600, 700, 800],
        modified:
            params.landscapeTrackTitleFontWeightValue !=
            d.landscapeTrackTitleFontWeightValue,
        colors: colors,
        onSelected: (v) => _updateParams(
          (c) => c.copyWith(landscapeTrackTitleFontWeightValue: v),
        ),
      ),
      _sliderRow(
        id: 'landscapeWorkTitleFontSizeOverride',
        label: '横屏作品名字号',
        value: params.landscapeWorkTitleFontSizeOverride ?? 11.5,
        min: 9.5,
        max: 18.0,
        step: 0.5,
        valueText: params.landscapeWorkTitleFontSizeOverride == null
            ? '自动'
            : '${params.landscapeWorkTitleFontSizeOverride!.toStringAsFixed(1)} sp',
        modified: params.landscapeWorkTitleFontSizeOverride != null,
        colors: colors,
        onChanged: (v) => _updateParams(
          (c) => c.copyWith(landscapeWorkTitleFontSizeOverride: v),
        ),
        onReset: () => _updateParams(
          (c) => c.copyWith(landscapeWorkTitleFontSizeOverride: null),
        ),
      ),
      _sliderRow(
        id: 'landscapeTitleInnerGap',
        label: '横屏曲目↔作品距',
        value: params.landscapeTitleInnerGap,
        min: 0.0,
        max: 10.0,
        step: 0.5,
        valueText: '${params.landscapeTitleInnerGap.toStringAsFixed(1)} dp',
        modified: params.landscapeTitleInnerGap != d.landscapeTitleInnerGap,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(landscapeTitleInnerGap: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(landscapeTitleInnerGap: d.landscapeTitleInnerGap),
        ),
      ),
      _sliderRow(
        id: 'landscapeRightToolGap',
        label: '歌词↔右工具列间距',
        value: params.landscapeRightToolGap,
        min: 0,
        max: 24,
        step: 1,
        valueText: '${params.landscapeRightToolGap.toStringAsFixed(0)} dp',
        modified: params.landscapeRightToolGap != d.landscapeRightToolGap,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(landscapeRightToolGap: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(landscapeRightToolGap: d.landscapeRightToolGap),
        ),
      ),
      _sliderRow(
        id: 'landscapeToolRailWidth',
        label: '右工具列宽度',
        value: params.landscapeToolRailWidth,
        min: 34,
        max: 56,
        step: 2,
        valueText: '${params.landscapeToolRailWidth.toStringAsFixed(0)} dp',
        modified: params.landscapeToolRailWidth != d.landscapeToolRailWidth,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(landscapeToolRailWidth: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(landscapeToolRailWidth: d.landscapeToolRailWidth),
        ),
      ),
    ];
  }

  List<Widget> _buildCoverLayoutControls(
    LyricRenderParams params,
    PlayerColors colors,
  ) {
    const d = LyricRenderParams.defaults;
    return [
      _sliderRow(
        id: 'coverHorizontalPadding',
        label: '封面页左右边距',
        value: params.coverHorizontalPadding,
        min: 6,
        max: 48,
        step: 1,
        valueText: '${params.coverHorizontalPadding.toStringAsFixed(0)} dp',
        modified: params.coverHorizontalPadding != d.coverHorizontalPadding,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverHorizontalPadding: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverHorizontalPadding: d.coverHorizontalPadding),
        ),
      ),
      _sliderRow(
        id: 'coverCornerRadius',
        label: '封面圆角',
        value: params.coverCornerRadius,
        min: 0,
        max: 32,
        step: 1,
        valueText: '${params.coverCornerRadius.toStringAsFixed(0)} dp',
        modified: params.coverCornerRadius != d.coverCornerRadius,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverCornerRadius: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverCornerRadius: d.coverCornerRadius),
        ),
      ),
      _sliderRow(
        id: 'coverShadowOpacityOverride',
        label: '封面阴影浓度',
        value: params.resolvedCoverShadowOpacity(isDark: colors.isDark),
        min: 0.00,
        max: 0.85,
        step: 0.02,
        valueText: params.coverShadowOpacityOverride == null
            ? '自动'
            : params.coverShadowOpacityOverride!.toStringAsFixed(2),
        modified: params.coverShadowOpacityOverride != null,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverShadowOpacityOverride: v)),
        onReset: () =>
            _updateParams((c) => c.copyWith(coverShadowOpacityOverride: null)),
      ),
      _sliderRow(
        id: 'coverHeadingGapOverride',
        label: '封面↔标题距(有词)',
        value: params.coverHeadingGapOverride ?? 12.0,
        min: 0,
        max: 36,
        step: 1,
        valueText: params.coverHeadingGapOverride == null
            ? '自动'
            : '${params.coverHeadingGapOverride!.toStringAsFixed(0)} dp',
        modified: params.coverHeadingGapOverride != null,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverHeadingGapOverride: v)),
        onReset: () =>
            _updateParams((c) => c.copyWith(coverHeadingGapOverride: null)),
      ),
      _sliderRow(
        id: 'coverPreviewGapOverride',
        label: '标题↔单句歌词距',
        value: params.coverPreviewGapOverride ?? 6.0,
        min: 0,
        max: 36,
        step: 1,
        valueText: params.coverPreviewGapOverride == null
            ? '自动'
            : '${params.coverPreviewGapOverride!.toStringAsFixed(0)} dp',
        modified: params.coverPreviewGapOverride != null,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverPreviewGapOverride: v)),
        onReset: () =>
            _updateParams((c) => c.copyWith(coverPreviewGapOverride: null)),
      ),
      _sliderRow(
        id: 'coverTargetPreviewHeightOverride',
        label: '单句歌词基准高度',
        value: params.coverTargetPreviewHeightOverride ?? 96.0,
        min: 44,
        max: 180,
        step: 2,
        valueText: params.coverTargetPreviewHeightOverride == null
            ? '自动'
            : '${params.coverTargetPreviewHeightOverride!.toStringAsFixed(0)} dp',
        modified: params.coverTargetPreviewHeightOverride != null,
        colors: colors,
        onChanged: (v) => _updateParams(
          (c) => c.copyWith(coverTargetPreviewHeightOverride: v),
        ),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverTargetPreviewHeightOverride: null),
        ),
      ),
      _sliderRow(
        id: 'coverTopShiftRatio',
        label: '有歌词顶距分配比',
        value: params.coverTopShiftRatio,
        min: 0.00,
        max: 0.90,
        step: 0.05,
        valueText: params.coverTopShiftRatio.toStringAsFixed(2),
        modified: params.coverTopShiftRatio != d.coverTopShiftRatio,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverTopShiftRatio: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverTopShiftRatio: d.coverTopShiftRatio),
        ),
      ),
    ];
  }

  List<Widget> _buildCoverTextControls(
    LyricRenderParams params,
    PlayerColors colors,
  ) {
    const d = LyricRenderParams.defaults;
    return [
      _sliderRow(
        id: 'coverTrackTitleFontSizeOverride',
        label: '曲目名字号',
        value: params.coverTrackTitleFontSizeOverride ?? 22.0,
        min: 14.0,
        max: 28.0,
        step: 0.5,
        valueText: params.coverTrackTitleFontSizeOverride == null
            ? '自动'
            : '${params.coverTrackTitleFontSizeOverride!.toStringAsFixed(1)} sp',
        modified: params.coverTrackTitleFontSizeOverride != null,
        colors: colors,
        onChanged: (v) => _updateParams(
          (c) => c.copyWith(coverTrackTitleFontSizeOverride: v),
        ),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverTrackTitleFontSizeOverride: null),
        ),
      ),
      _weightRow(
        id: 'coverTrackTitleFontWeight',
        label: '曲目名字重',
        selected: params.coverTrackTitleFontWeightValue,
        options: const [400, 500, 600, 700, 800],
        modified:
            params.coverTrackTitleFontWeightValue !=
            d.coverTrackTitleFontWeightValue,
        colors: colors,
        onSelected: (v) =>
            _updateParams((c) => c.copyWith(coverTrackTitleFontWeightValue: v)),
      ),
      _sliderRow(
        id: 'coverWorkTitleFontSizeOverride',
        label: '作品名字号',
        value: params.coverWorkTitleFontSizeOverride ?? 12.5,
        min: 9.5,
        max: 18.0,
        step: 0.5,
        valueText: params.coverWorkTitleFontSizeOverride == null
            ? '自动'
            : '${params.coverWorkTitleFontSizeOverride!.toStringAsFixed(1)} sp',
        modified: params.coverWorkTitleFontSizeOverride != null,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverWorkTitleFontSizeOverride: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverWorkTitleFontSizeOverride: null),
        ),
      ),
      _sliderRow(
        id: 'coverTitleInnerGap',
        label: '曲目↔作品名间距',
        value: params.coverTitleInnerGap,
        min: 0.0,
        max: 10.0,
        step: 0.5,
        valueText: '${params.coverTitleInnerGap.toStringAsFixed(1)} dp',
        modified: params.coverTitleInnerGap != d.coverTitleInnerGap,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverTitleInnerGap: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverTitleInnerGap: d.coverTitleInnerGap),
        ),
      ),
      _sliderRow(
        id: 'coverLyricFontSize',
        label: '封面歌词字号',
        value: params.coverLyricFontSize,
        min: 13.0,
        max: 28.0,
        step: 0.5,
        valueText: '${params.coverLyricFontSize.toStringAsFixed(1)} sp',
        modified: params.coverLyricFontSize != d.coverLyricFontSize,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverLyricFontSize: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverLyricFontSize: d.coverLyricFontSize),
        ),
      ),
      _weightRow(
        id: 'coverLyricFontWeight',
        label: '封面歌词字重',
        selected: params.coverLyricFontWeightValue,
        options: const [400, 500, 600, 700, 800],
        modified:
            params.coverLyricFontWeightValue != d.coverLyricFontWeightValue,
        colors: colors,
        onSelected: (v) =>
            _updateParams((c) => c.copyWith(coverLyricFontWeightValue: v)),
      ),
      _sliderRow(
        id: 'coverLyricLineHeight',
        label: '封面歌词行高',
        value: params.coverLyricLineHeight,
        min: 1.05,
        max: 1.90,
        step: 0.05,
        valueText: params.coverLyricLineHeight.toStringAsFixed(2),
        modified: params.coverLyricLineHeight != d.coverLyricLineHeight,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverLyricLineHeight: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverLyricLineHeight: d.coverLyricLineHeight),
        ),
      ),
      _sliderRow(
        id: 'coverLyricLetterSpacing',
        label: '封面歌词字距',
        value: params.coverLyricLetterSpacing,
        min: -0.5,
        max: 2.0,
        step: 0.1,
        valueText: '${params.coverLyricLetterSpacing.toStringAsFixed(1)} dp',
        modified: params.coverLyricLetterSpacing != d.coverLyricLetterSpacing,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverLyricLetterSpacing: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverLyricLetterSpacing: d.coverLyricLetterSpacing),
        ),
      ),
      _sliderRow(
        id: 'coverLyricOpacity',
        label: '封面歌词透明度',
        value: params.coverLyricOpacity,
        min: 0.50,
        max: 1.00,
        step: 0.02,
        valueText: params.coverLyricOpacity.toStringAsFixed(2),
        modified: params.coverLyricOpacity != d.coverLyricOpacity,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverLyricOpacity: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverLyricOpacity: d.coverLyricOpacity),
        ),
      ),
      _switchRow(
        id: 'coverLyricCenter',
        label: '封面歌词水平居中',
        value: params.coverLyricCenter,
        modified: params.coverLyricCenter != d.coverLyricCenter,
        colors: colors,
        onChanged: (v) => _updateParams((c) => c.copyWith(coverLyricCenter: v)),
      ),
      _switchRow(
        id: 'coverLyricUseClauseWrapping',
        label: '封面标点小句换行',
        value: params.coverLyricUseClauseWrapping,
        modified:
            params.coverLyricUseClauseWrapping != d.coverLyricUseClauseWrapping,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverLyricUseClauseWrapping: v)),
      ),
    ];
  }

  List<Widget> _buildCoverMotionControls(
    LyricRenderParams params,
    PlayerColors colors,
  ) {
    const d = LyricRenderParams.defaults;
    final settings = _settings;
    return [
      if (settings != null)
        _switchRow(
          id: 'coverLyricTransition',
          label: '切句过渡开关 (系统设置)',
          value: settings.coverLyricTransition,
          modified: false,
          colors: colors,
          onChanged: (v) => settings.coverLyricTransition = v,
        ),
      _sliderRow(
        id: 'coverTransitionDurationMs',
        label: '切句过渡总时长',
        value: params.coverTransitionDurationMs.toDouble(),
        min: 120,
        max: 800,
        step: 20,
        valueText: '${params.coverTransitionDurationMs} ms',
        modified:
            params.coverTransitionDurationMs != d.coverTransitionDurationMs,
        colors: colors,
        onChanged: (v) => _updateParams(
          (c) => c.copyWith(coverTransitionDurationMs: v.round()),
        ),
        onReset: () => _updateParams(
          (c) => c.copyWith(
            coverTransitionDurationMs: d.coverTransitionDurationMs,
          ),
        ),
      ),
      _sliderRow(
        id: 'coverOutgoingFadeFraction',
        label: '旧句淡出时长占比',
        value: params.coverOutgoingFadeFraction,
        min: 0.25,
        max: 1.00,
        step: 0.02,
        valueText: params.coverOutgoingFadeFraction.toStringAsFixed(2),
        modified:
            params.coverOutgoingFadeFraction != d.coverOutgoingFadeFraction,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverOutgoingFadeFraction: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(
            coverOutgoingFadeFraction: d.coverOutgoingFadeFraction,
          ),
        ),
      ),
      _sliderRow(
        id: 'coverOutgoingMoveFraction',
        label: '旧句位移/仰翻占比',
        value: params.coverOutgoingMoveFraction,
        min: 0.30,
        max: 1.00,
        step: 0.02,
        valueText: params.coverOutgoingMoveFraction.toStringAsFixed(2),
        modified:
            params.coverOutgoingMoveFraction != d.coverOutgoingMoveFraction,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverOutgoingMoveFraction: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(
            coverOutgoingMoveFraction: d.coverOutgoingMoveFraction,
          ),
        ),
      ),
      _sliderRow(
        id: 'coverIncomingDelayFraction',
        label: '新句入场延迟占比',
        value: params.coverIncomingDelayFraction,
        min: 0.00,
        max: 0.45,
        step: 0.02,
        valueText: params.coverIncomingDelayFraction.toStringAsFixed(2),
        modified:
            params.coverIncomingDelayFraction != d.coverIncomingDelayFraction,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverIncomingDelayFraction: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(
            coverIncomingDelayFraction: d.coverIncomingDelayFraction,
          ),
        ),
      ),
      _sliderRow(
        id: 'coverOutgoingTravel',
        label: '旧句离场上移',
        value: params.coverOutgoingTravel,
        min: 0,
        max: 32,
        step: 1,
        valueText: '${params.coverOutgoingTravel.toStringAsFixed(0)} dp',
        modified: params.coverOutgoingTravel != d.coverOutgoingTravel,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverOutgoingTravel: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverOutgoingTravel: d.coverOutgoingTravel),
        ),
      ),
      _sliderRow(
        id: 'coverIncomingTravel',
        label: '新句入场位移',
        value: params.coverIncomingTravel,
        min: 0,
        max: 32,
        step: 1,
        valueText: '${params.coverIncomingTravel.toStringAsFixed(0)} dp',
        modified: params.coverIncomingTravel != d.coverIncomingTravel,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverIncomingTravel: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverIncomingTravel: d.coverIncomingTravel),
        ),
      ),
      _sliderRow(
        id: 'coverOutgoingTiltRad',
        label: '旧句 3D 仰翻弧度',
        value: params.coverOutgoingTiltRad,
        min: 0.00,
        max: 1.40,
        step: 0.04,
        valueText: params.coverOutgoingTiltRad.toStringAsFixed(2),
        modified: params.coverOutgoingTiltRad != d.coverOutgoingTiltRad,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverOutgoingTiltRad: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverOutgoingTiltRad: d.coverOutgoingTiltRad),
        ),
      ),
      _sliderRow(
        id: 'coverOutgoingScaleDrop',
        label: '旧句收缩幅度',
        value: params.coverOutgoingScaleDrop,
        min: 0.00,
        max: 0.30,
        step: 0.01,
        valueText: params.coverOutgoingScaleDrop.toStringAsFixed(2),
        modified: params.coverOutgoingScaleDrop != d.coverOutgoingScaleDrop,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverOutgoingScaleDrop: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverOutgoingScaleDrop: d.coverOutgoingScaleDrop),
        ),
      ),
      _sliderRow(
        id: 'coverOutgoingBlurSigma',
        label: '旧句模糊半径(毛玻璃)',
        value: params.coverOutgoingBlurSigma,
        min: 0.0,
        max: 8.0,
        step: 0.2,
        valueText: params.coverOutgoingBlurSigma.toStringAsFixed(1),
        modified: params.coverOutgoingBlurSigma != d.coverOutgoingBlurSigma,
        colors: colors,
        onChanged: (v) =>
            _updateParams((c) => c.copyWith(coverOutgoingBlurSigma: v)),
        onReset: () => _updateParams(
          (c) => c.copyWith(coverOutgoingBlurSigma: d.coverOutgoingBlurSigma),
        ),
      ),
    ];
  }

  Widget _sliderRow({
    required String id,
    required String label,
    required double value,
    required double min,
    required double max,
    required double step,
    required String valueText,
    required bool modified,
    required PlayerColors colors,
    required ValueChanged<double> onChanged,
    required VoidCallback onReset,
  }) {
    final accent = Theme.of(context).colorScheme.primary;
    final clamped = value.clamp(min, max).toDouble();
    final divisions = math.max(1, ((max - min) / step).round());
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: modified ? FontWeight.w600 : FontWeight.w500,
                    color: colors.foreground,
                  ),
                ),
              ),
              GestureDetector(
                key: Key('lyrics-debug-reset-$id'),
                behavior: HitTestBehavior.opaque,
                onTap: modified ? onReset : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  child: Text(
                    modified ? '$valueText ↺' : valueText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: modified ? accent : colors.foregroundSecondary,
                    ),
                  ),
                ),
              ),
            ],
          ),
          SizedBox(
            height: 22,
            child: Slider(
              key: Key('lyrics-debug-ctrl-$id'),
              value: clamped,
              min: min,
              max: max,
              divisions: divisions,
              onChanged: (raw) => onChanged(_snap(raw, min, max, step)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _weightRow({
    required String id,
    required String label,
    required int selected,
    required List<int> options,
    required bool modified,
    required PlayerColors colors,
    required ValueChanged<int> onSelected,
  }) {
    final accent = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: modified ? FontWeight.w600 : FontWeight.w500,
                color: colors.foreground,
              ),
            ),
          ),
          Wrap(
            spacing: 4,
            children: [
              for (final weight in options)
                GestureDetector(
                  key: Key('lyrics-debug-ctrl-$id-$weight'),
                  onTap: () => onSelected(weight),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: selected == weight
                          ? accent.withValues(alpha: 0.22)
                          : colors.actionFill(false),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: selected == weight ? accent : Colors.transparent,
                        width: 0.8,
                      ),
                    ),
                    child: Text(
                      '$weight',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: selected == weight
                            ? accent
                            : colors.foregroundSecondary,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _switchRow({
    required String id,
    required String label,
    required bool value,
    required bool modified,
    required PlayerColors colors,
    required ValueChanged<bool> onChanged,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: modified ? FontWeight.w600 : FontWeight.w500,
                color: colors.foreground,
              ),
            ),
          ),
          Transform.scale(
            scale: 0.78,
            alignment: Alignment.centerRight,
            child: Switch(
              key: Key('lyrics-debug-ctrl-$id'),
              value: value,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }

  static double _snap(double raw, double min, double max, double step) {
    final steps = ((raw - min) / step).round();
    final snapped = min + steps * step;
    final rounded = double.parse(snapped.toStringAsFixed(4));
    return rounded.clamp(min, max).toDouble();
  }
}

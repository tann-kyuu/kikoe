import 'package:flutter/material.dart';

const Object _unset = Object();

double _readClampedDouble(
  Map<String, dynamic> json,
  String key,
  double fallback,
  double min,
  double max,
) {
  final raw = json[key];
  final parsed = raw is num ? raw.toDouble() : double.tryParse('${raw ?? ''}');
  if (parsed == null || !parsed.isFinite) return fallback;
  return parsed.clamp(min, max).toDouble();
}

double? _readOptClampedDouble(
  Map<String, dynamic> json,
  String key,
  double min,
  double max,
) {
  final raw = json[key];
  if (raw == null) return null;
  final parsed = raw is num ? raw.toDouble() : double.tryParse('$raw');
  if (parsed == null || !parsed.isFinite) return null;
  return parsed.clamp(min, max).toDouble();
}

int _readClampedInt(
  Map<String, dynamic> json,
  String key,
  int fallback,
  int min,
  int max,
) {
  final raw = json[key];
  final parsed = raw is num ? raw.round() : int.tryParse('${raw ?? ''}');
  if (parsed == null) return fallback;
  return parsed.clamp(min, max).toInt();
}

bool _readBool(Map<String, dynamic> json, String key, bool fallback) {
  final raw = json[key];
  if (raw is bool) return raw;
  return fallback;
}

/// 歌词视图渲染参数集合（由竖屏歌词与横屏歌词各自独立持有实例）。
@immutable
class LyricStyleParams {
  const LyricStyleParams({
    this.activeFontSize = 24.0,
    this.inactiveFontSize = 19.0,
    this.inactiveScale = 1.0,
    this.activeFontWeightValue = 600,
    this.inactiveFontWeightValue = 500,
    this.lineHeight = 1.25,
    this.letterSpacing = 0.0,
    this.useClauseWrapping = true,
    this.cueVerticalPadding = 11.0,
    this.headingGapOverride,
    this.listTopPadding = 8.0,
    this.listBottomPadding = 24.0,
    this.horizontalInset = 0.0,
    this.followAlignment = 0.44,
    this.edgeZoneRatio = 0.18,
    this.edgeZoneMaxHeight = 76.0,
    this.edgeMinScale = 0.92,
    this.edgeMinOpacity = 0.0,
    this.activeOpacity = 1.0,
    this.inactiveOpacityFollowing = 0.46,
    this.inactiveOpacityScrollingOverride,
    this.plainOpacityOverride,
    this.cueTimeFontSizeOverride,
    this.cueTimeOpacityOverride,
    this.cueTimeBottomGap = 2.0,
    this.showCueProgress = true,
    this.progressWidth = 150.0,
    this.progressHeight = 2.0,
    this.progressTopGap = 5.0,
    this.progressBgOpacity = 0.12,
    this.switchStyleDurationMs = 280,
    this.switchScaleDurationMs = 260,
    this.followScrollDurationMs = 320,
    this.collapseDurationMs = 220,
  });

  static const LyricStyleParams defaults = LyricStyleParams();

  /// 横屏窄高度场景下的默认歌词参数：边界过渡区更克制、最小透明度更宽容，
  /// 避免在横屏有限行高下过早淡出或过度缩小相邻/当前歌词。
  static const LyricStyleParams landscapeDefaults = LyricStyleParams(
    edgeZoneRatio: 0.10,
    edgeZoneMaxHeight: 36.0,
    edgeMinScale: 0.95,
    edgeMinOpacity: 0.25,
  );

  // 1. 字体与排版
  final double activeFontSize;
  final double inactiveFontSize;
  final double inactiveScale;
  final int activeFontWeightValue;
  final int inactiveFontWeightValue;
  final double lineHeight;
  final double letterSpacing;
  final bool useClauseWrapping;

  // 2. 间距与边界
  final double cueVerticalPadding;
  final double? headingGapOverride;
  final double listTopPadding;
  final double listBottomPadding;
  final double horizontalInset;
  final double followAlignment;
  final double edgeZoneRatio;
  final double edgeZoneMaxHeight;
  final double edgeMinScale;
  final double edgeMinOpacity;

  // 3. 透明度与时间戳
  final double activeOpacity;
  final double inactiveOpacityFollowing;
  final double? inactiveOpacityScrollingOverride;
  final double? plainOpacityOverride;
  final double? cueTimeFontSizeOverride;
  final double? cueTimeOpacityOverride;
  final double cueTimeBottomGap;

  // 4. 动画与进度条
  final bool showCueProgress;
  final double progressWidth;
  final double progressHeight;
  final double progressTopGap;
  final double progressBgOpacity;
  final int switchStyleDurationMs;
  final int switchScaleDurationMs;
  final int followScrollDurationMs;
  final int collapseDurationMs;

  FontWeight get activeFontWeight =>
      LyricRenderParams.weightFromValue(activeFontWeightValue);

  FontWeight get inactiveFontWeight =>
      LyricRenderParams.weightFromValue(inactiveFontWeightValue);

  double? get effectiveLetterSpacing =>
      letterSpacing == 0.0 ? null : letterSpacing;

  double resolvedInactiveOpacity({
    required bool following,
    required bool isDark,
  }) {
    if (following) return inactiveOpacityFollowing;
    return inactiveOpacityScrollingOverride ?? (isDark ? 0.58 : 0.60);
  }

  double resolvedPlainOpacity({required bool isDark}) =>
      plainOpacityOverride ?? (isDark ? 0.78 : 0.85);

  double resolvedCueTimeOpacity({required bool isDark}) =>
      cueTimeOpacityOverride ?? (isDark ? 0.32 : 0.46);

  LyricStyleParams copyWith({
    double? activeFontSize,
    double? inactiveFontSize,
    double? inactiveScale,
    int? activeFontWeightValue,
    int? inactiveFontWeightValue,
    double? lineHeight,
    double? letterSpacing,
    bool? useClauseWrapping,
    double? cueVerticalPadding,
    Object? headingGapOverride = _unset,
    double? listTopPadding,
    double? listBottomPadding,
    double? horizontalInset,
    double? followAlignment,
    double? edgeZoneRatio,
    double? edgeZoneMaxHeight,
    double? edgeMinScale,
    double? edgeMinOpacity,
    double? activeOpacity,
    double? inactiveOpacityFollowing,
    Object? inactiveOpacityScrollingOverride = _unset,
    Object? plainOpacityOverride = _unset,
    Object? cueTimeFontSizeOverride = _unset,
    Object? cueTimeOpacityOverride = _unset,
    double? cueTimeBottomGap,
    bool? showCueProgress,
    double? progressWidth,
    double? progressHeight,
    double? progressTopGap,
    double? progressBgOpacity,
    int? switchStyleDurationMs,
    int? switchScaleDurationMs,
    int? followScrollDurationMs,
    int? collapseDurationMs,
  }) {
    return LyricStyleParams(
      activeFontSize: activeFontSize ?? this.activeFontSize,
      inactiveFontSize: inactiveFontSize ?? this.inactiveFontSize,
      inactiveScale: inactiveScale ?? this.inactiveScale,
      activeFontWeightValue:
          activeFontWeightValue ?? this.activeFontWeightValue,
      inactiveFontWeightValue:
          inactiveFontWeightValue ?? this.inactiveFontWeightValue,
      lineHeight: lineHeight ?? this.lineHeight,
      letterSpacing: letterSpacing ?? this.letterSpacing,
      useClauseWrapping: useClauseWrapping ?? this.useClauseWrapping,
      cueVerticalPadding: cueVerticalPadding ?? this.cueVerticalPadding,
      headingGapOverride: identical(headingGapOverride, _unset)
          ? this.headingGapOverride
          : headingGapOverride as double?,
      listTopPadding: listTopPadding ?? this.listTopPadding,
      listBottomPadding: listBottomPadding ?? this.listBottomPadding,
      horizontalInset: horizontalInset ?? this.horizontalInset,
      followAlignment: followAlignment ?? this.followAlignment,
      edgeZoneRatio: edgeZoneRatio ?? this.edgeZoneRatio,
      edgeZoneMaxHeight: edgeZoneMaxHeight ?? this.edgeZoneMaxHeight,
      edgeMinScale: edgeMinScale ?? this.edgeMinScale,
      edgeMinOpacity: edgeMinOpacity ?? this.edgeMinOpacity,
      activeOpacity: activeOpacity ?? this.activeOpacity,
      inactiveOpacityFollowing:
          inactiveOpacityFollowing ?? this.inactiveOpacityFollowing,
      inactiveOpacityScrollingOverride:
          identical(inactiveOpacityScrollingOverride, _unset)
          ? this.inactiveOpacityScrollingOverride
          : inactiveOpacityScrollingOverride as double?,
      plainOpacityOverride: identical(plainOpacityOverride, _unset)
          ? this.plainOpacityOverride
          : plainOpacityOverride as double?,
      cueTimeFontSizeOverride: identical(cueTimeFontSizeOverride, _unset)
          ? this.cueTimeFontSizeOverride
          : cueTimeFontSizeOverride as double?,
      cueTimeOpacityOverride: identical(cueTimeOpacityOverride, _unset)
          ? this.cueTimeOpacityOverride
          : cueTimeOpacityOverride as double?,
      cueTimeBottomGap: cueTimeBottomGap ?? this.cueTimeBottomGap,
      showCueProgress: showCueProgress ?? this.showCueProgress,
      progressWidth: progressWidth ?? this.progressWidth,
      progressHeight: progressHeight ?? this.progressHeight,
      progressTopGap: progressTopGap ?? this.progressTopGap,
      progressBgOpacity: progressBgOpacity ?? this.progressBgOpacity,
      switchStyleDurationMs:
          switchStyleDurationMs ?? this.switchStyleDurationMs,
      switchScaleDurationMs:
          switchScaleDurationMs ?? this.switchScaleDurationMs,
      followScrollDurationMs:
          followScrollDurationMs ?? this.followScrollDurationMs,
      collapseDurationMs: collapseDurationMs ?? this.collapseDurationMs,
    );
  }

  factory LyricStyleParams.fromJson(
    Map<String, dynamic>? json, {
    LyricStyleParams defaults = defaults,
  }) {
    if (json == null || json.isEmpty) return defaults;
    return LyricStyleParams(
      activeFontSize: _readClampedDouble(
        json,
        'activeFontSize',
        defaults.activeFontSize,
        14.0,
        28.0,
      ),
      inactiveFontSize: _readClampedDouble(
        json,
        'inactiveFontSize',
        defaults.inactiveFontSize,
        12.0,
        26.0,
      ),
      inactiveScale: _readClampedDouble(
        json,
        'inactiveScale',
        defaults.inactiveScale,
        0.75,
        1.00,
      ),
      activeFontWeightValue: _readClampedInt(
        json,
        'activeFontWeightValue',
        defaults.activeFontWeightValue,
        400,
        800,
      ),
      inactiveFontWeightValue: _readClampedInt(
        json,
        'inactiveFontWeightValue',
        defaults.inactiveFontWeightValue,
        400,
        700,
      ),
      lineHeight: _readClampedDouble(
        json,
        'lineHeight',
        defaults.lineHeight,
        1.05,
        1.90,
      ),
      letterSpacing: _readClampedDouble(
        json,
        'letterSpacing',
        defaults.letterSpacing,
        -0.5,
        2.0,
      ),
      useClauseWrapping: _readBool(
        json,
        'useClauseWrapping',
        defaults.useClauseWrapping,
      ),
      cueVerticalPadding: _readClampedDouble(
        json,
        'cueVerticalPadding',
        defaults.cueVerticalPadding,
        2.0,
        24.0,
      ),
      headingGapOverride: _readOptClampedDouble(
        json,
        'headingGapOverride',
        0.0,
        28.0,
      ),
      listTopPadding: _readClampedDouble(
        json,
        'listTopPadding',
        defaults.listTopPadding,
        0.0,
        48.0,
      ),
      listBottomPadding: _readClampedDouble(
        json,
        'listBottomPadding',
        defaults.listBottomPadding,
        8.0,
        120.0,
      ),
      horizontalInset: _readClampedDouble(
        json,
        'horizontalInset',
        defaults.horizontalInset,
        0.0,
        16.0,
      ),
      followAlignment: _readClampedDouble(
        json,
        'followAlignment',
        defaults.followAlignment,
        0.15,
        0.70,
      ),
      edgeZoneRatio: _readClampedDouble(
        json,
        'edgeZoneRatio',
        defaults.edgeZoneRatio,
        0.00,
        0.38,
      ),
      edgeZoneMaxHeight: _readClampedDouble(
        json,
        'edgeZoneMaxHeight',
        defaults.edgeZoneMaxHeight,
        8.0,
        140.0,
      ),
      edgeMinScale: _readClampedDouble(
        json,
        'edgeMinScale',
        defaults.edgeMinScale,
        0.50,
        1.00,
      ),
      edgeMinOpacity: _readClampedDouble(
        json,
        'edgeMinOpacity',
        defaults.edgeMinOpacity,
        0.00,
        1.00,
      ),
      activeOpacity: _readClampedDouble(
        json,
        'activeOpacity',
        defaults.activeOpacity,
        0.60,
        1.00,
      ),
      inactiveOpacityFollowing: _readClampedDouble(
        json,
        'inactiveOpacityFollowing',
        defaults.inactiveOpacityFollowing,
        0.12,
        0.88,
      ),
      inactiveOpacityScrollingOverride: _readOptClampedDouble(
        json,
        'inactiveOpacityScrollingOverride',
        0.20,
        0.92,
      ),
      plainOpacityOverride: _readOptClampedDouble(
        json,
        'plainOpacityOverride',
        0.30,
        1.00,
      ),
      cueTimeFontSizeOverride: _readOptClampedDouble(
        json,
        'cueTimeFontSizeOverride',
        9.0,
        16.0,
      ),
      cueTimeOpacityOverride: _readOptClampedDouble(
        json,
        'cueTimeOpacityOverride',
        0.15,
        0.90,
      ),
      cueTimeBottomGap: _readClampedDouble(
        json,
        'cueTimeBottomGap',
        defaults.cueTimeBottomGap,
        0.0,
        8.0,
      ),
      showCueProgress: _readBool(
        json,
        'showCueProgress',
        defaults.showCueProgress,
      ),
      progressWidth: _readClampedDouble(
        json,
        'progressWidth',
        defaults.progressWidth,
        60.0,
        300.0,
      ),
      progressHeight: _readClampedDouble(
        json,
        'progressHeight',
        defaults.progressHeight,
        1.0,
        5.0,
      ),
      progressTopGap: _readClampedDouble(
        json,
        'progressTopGap',
        defaults.progressTopGap,
        0.0,
        14.0,
      ),
      progressBgOpacity: _readClampedDouble(
        json,
        'progressBgOpacity',
        defaults.progressBgOpacity,
        0.04,
        0.40,
      ),
      switchStyleDurationMs: _readClampedInt(
        json,
        'switchStyleDurationMs',
        defaults.switchStyleDurationMs,
        0,
        600,
      ),
      switchScaleDurationMs: _readClampedInt(
        json,
        'switchScaleDurationMs',
        defaults.switchScaleDurationMs,
        0,
        600,
      ),
      followScrollDurationMs: _readClampedInt(
        json,
        'followScrollDurationMs',
        defaults.followScrollDurationMs,
        80,
        700,
      ),
      collapseDurationMs: _readClampedInt(
        json,
        'collapseDurationMs',
        defaults.collapseDurationMs,
        80,
        500,
      ),
    );
  }

  Map<String, dynamic> toJsonDiff({LyricStyleParams defaults = defaults}) {
    final d = defaults;
    return <String, dynamic>{
      if (activeFontSize != d.activeFontSize) 'activeFontSize': activeFontSize,
      if (inactiveFontSize != d.inactiveFontSize)
        'inactiveFontSize': inactiveFontSize,
      if (inactiveScale != d.inactiveScale) 'inactiveScale': inactiveScale,
      if (activeFontWeightValue != d.activeFontWeightValue)
        'activeFontWeightValue': activeFontWeightValue,
      if (inactiveFontWeightValue != d.inactiveFontWeightValue)
        'inactiveFontWeightValue': inactiveFontWeightValue,
      if (lineHeight != d.lineHeight) 'lineHeight': lineHeight,
      if (letterSpacing != d.letterSpacing) 'letterSpacing': letterSpacing,
      if (useClauseWrapping != d.useClauseWrapping)
        'useClauseWrapping': useClauseWrapping,
      if (cueVerticalPadding != d.cueVerticalPadding)
        'cueVerticalPadding': cueVerticalPadding,
      if (headingGapOverride != null) 'headingGapOverride': headingGapOverride,
      if (listTopPadding != d.listTopPadding) 'listTopPadding': listTopPadding,
      if (listBottomPadding != d.listBottomPadding)
        'listBottomPadding': listBottomPadding,
      if (horizontalInset != d.horizontalInset)
        'horizontalInset': horizontalInset,
      if (followAlignment != d.followAlignment)
        'followAlignment': followAlignment,
      if (edgeZoneRatio != d.edgeZoneRatio) 'edgeZoneRatio': edgeZoneRatio,
      if (edgeZoneMaxHeight != d.edgeZoneMaxHeight)
        'edgeZoneMaxHeight': edgeZoneMaxHeight,
      if (edgeMinScale != d.edgeMinScale) 'edgeMinScale': edgeMinScale,
      if (edgeMinOpacity != d.edgeMinOpacity) 'edgeMinOpacity': edgeMinOpacity,
      if (activeOpacity != d.activeOpacity) 'activeOpacity': activeOpacity,
      if (inactiveOpacityFollowing != d.inactiveOpacityFollowing)
        'inactiveOpacityFollowing': inactiveOpacityFollowing,
      if (inactiveOpacityScrollingOverride != null)
        'inactiveOpacityScrollingOverride': inactiveOpacityScrollingOverride,
      if (plainOpacityOverride != null)
        'plainOpacityOverride': plainOpacityOverride,
      if (cueTimeFontSizeOverride != null)
        'cueTimeFontSizeOverride': cueTimeFontSizeOverride,
      if (cueTimeOpacityOverride != null)
        'cueTimeOpacityOverride': cueTimeOpacityOverride,
      if (cueTimeBottomGap != d.cueTimeBottomGap)
        'cueTimeBottomGap': cueTimeBottomGap,
      if (showCueProgress != d.showCueProgress)
        'showCueProgress': showCueProgress,
      if (progressWidth != d.progressWidth) 'progressWidth': progressWidth,
      if (progressHeight != d.progressHeight) 'progressHeight': progressHeight,
      if (progressTopGap != d.progressTopGap) 'progressTopGap': progressTopGap,
      if (progressBgOpacity != d.progressBgOpacity)
        'progressBgOpacity': progressBgOpacity,
      if (switchStyleDurationMs != d.switchStyleDurationMs)
        'switchStyleDurationMs': switchStyleDurationMs,
      if (switchScaleDurationMs != d.switchScaleDurationMs)
        'switchScaleDurationMs': switchScaleDurationMs,
      if (followScrollDurationMs != d.followScrollDurationMs)
        'followScrollDurationMs': followScrollDurationMs,
      if (collapseDurationMs != d.collapseDurationMs)
        'collapseDurationMs': collapseDurationMs,
    };
  }

  List<_ParamRecord> records({
    required bool isDark,
    required _ParamSection section,
    LyricStyleParams defaults = defaults,
  }) {
    final d = defaults;
    return [
      _ParamRecord(
        'activeFontSize',
        '当前句字号',
        '${activeFontSize.toStringAsFixed(1)} sp',
        '${d.activeFontSize.toStringAsFixed(1)} sp',
        activeFontSize != d.activeFontSize,
        section: section,
      ),
      _ParamRecord(
        'inactiveFontSize',
        '非当前句字号',
        '${inactiveFontSize.toStringAsFixed(1)} sp',
        '${d.inactiveFontSize.toStringAsFixed(1)} sp',
        inactiveFontSize != d.inactiveFontSize,
        section: section,
      ),
      _ParamRecord(
        'inactiveScale',
        '非当前句缩放',
        inactiveScale.toStringAsFixed(3),
        d.inactiveScale.toStringAsFixed(3),
        inactiveScale != d.inactiveScale,
        section: section,
      ),
      _ParamRecord(
        'activeFontWeight',
        '当前句字重',
        'w$activeFontWeightValue',
        'w${d.activeFontWeightValue}',
        activeFontWeightValue != d.activeFontWeightValue,
        section: section,
      ),
      _ParamRecord(
        'inactiveFontWeight',
        '非当前句字重',
        'w$inactiveFontWeightValue',
        'w${d.inactiveFontWeightValue}',
        inactiveFontWeightValue != d.inactiveFontWeightValue,
        section: section,
      ),
      _ParamRecord(
        'lineHeight',
        '行高',
        lineHeight.toStringAsFixed(2),
        d.lineHeight.toStringAsFixed(2),
        lineHeight != d.lineHeight,
        section: section,
      ),
      _ParamRecord(
        'letterSpacing',
        '字间距',
        '${letterSpacing.toStringAsFixed(1)} dp',
        '${d.letterSpacing.toStringAsFixed(1)} dp',
        letterSpacing != d.letterSpacing,
        section: section,
      ),
      _ParamRecord(
        'useClauseWrapping',
        '标点小句换行',
        useClauseWrapping ? '开' : '关',
        '开',
        useClauseWrapping != d.useClauseWrapping,
        section: section,
      ),
      _ParamRecord(
        'cueVerticalPadding',
        '句间垂直边距',
        '${cueVerticalPadding.toStringAsFixed(1)} dp',
        '${d.cueVerticalPadding.toStringAsFixed(1)} dp',
        cueVerticalPadding != d.cueVerticalPadding,
        section: section,
      ),
      _ParamRecord(
        'headingGapOverride',
        '标题与歌词间距',
        headingGapOverride == null
            ? '自动'
            : '${headingGapOverride!.toStringAsFixed(0)} dp',
        '自动',
        headingGapOverride != null,
        section: section,
      ),
      _ParamRecord(
        'listTopPadding',
        '列表顶部留白',
        '${listTopPadding.toStringAsFixed(0)} dp',
        '${d.listTopPadding.toStringAsFixed(0)} dp',
        listTopPadding != d.listTopPadding,
        section: section,
      ),
      _ParamRecord(
        'listBottomPadding',
        '列表底部留白',
        '${listBottomPadding.toStringAsFixed(0)} dp',
        '${d.listBottomPadding.toStringAsFixed(0)} dp',
        listBottomPadding != d.listBottomPadding,
        section: section,
      ),
      _ParamRecord(
        'horizontalInset',
        '歌词左右内边距',
        '${horizontalInset.toStringAsFixed(0)} dp',
        '${d.horizontalInset.toStringAsFixed(0)} dp',
        horizontalInset != d.horizontalInset,
        section: section,
      ),
      _ParamRecord(
        'followAlignment',
        '自动跟随锚点',
        followAlignment.toStringAsFixed(2),
        d.followAlignment.toStringAsFixed(2),
        followAlignment != d.followAlignment,
        section: section,
      ),
      _ParamRecord(
        'edgeZoneRatio',
        '边界过渡区比例',
        edgeZoneRatio.toStringAsFixed(2),
        d.edgeZoneRatio.toStringAsFixed(2),
        edgeZoneRatio != d.edgeZoneRatio,
        section: section,
      ),
      _ParamRecord(
        'edgeZoneMaxHeight',
        '边界过渡最大高度',
        '${edgeZoneMaxHeight.toStringAsFixed(0)} dp',
        '${d.edgeZoneMaxHeight.toStringAsFixed(0)} dp',
        edgeZoneMaxHeight != d.edgeZoneMaxHeight,
        section: section,
      ),
      _ParamRecord(
        'edgeMinScale',
        '边界最小缩放',
        edgeMinScale.toStringAsFixed(2),
        d.edgeMinScale.toStringAsFixed(2),
        edgeMinScale != d.edgeMinScale,
        section: section,
      ),
      _ParamRecord(
        'edgeMinOpacity',
        '边界最小透明度',
        edgeMinOpacity.toStringAsFixed(2),
        d.edgeMinOpacity.toStringAsFixed(2),
        edgeMinOpacity != d.edgeMinOpacity,
        section: section,
      ),
      _ParamRecord(
        'activeOpacity',
        '当前句不透明度',
        activeOpacity.toStringAsFixed(2),
        d.activeOpacity.toStringAsFixed(2),
        activeOpacity != d.activeOpacity,
        section: section,
      ),
      _ParamRecord(
        'inactiveOpacityFollowing',
        '跟随时非当前透明度',
        inactiveOpacityFollowing.toStringAsFixed(2),
        d.inactiveOpacityFollowing.toStringAsFixed(2),
        inactiveOpacityFollowing != d.inactiveOpacityFollowing,
        section: section,
      ),
      _ParamRecord(
        'inactiveOpacityScrolling',
        '滑动时非当前透明度',
        resolvedInactiveOpacity(
          following: false,
          isDark: isDark,
        ).toStringAsFixed(2),
        d
            .resolvedInactiveOpacity(following: false, isDark: isDark)
            .toStringAsFixed(2),
        inactiveOpacityScrollingOverride != null,
        section: section,
      ),
      _ParamRecord(
        'plainOpacity',
        '纯文本歌词透明度',
        resolvedPlainOpacity(isDark: isDark).toStringAsFixed(2),
        d.resolvedPlainOpacity(isDark: isDark).toStringAsFixed(2),
        plainOpacityOverride != null,
        section: section,
      ),
      _ParamRecord(
        'cueTimeFontSize',
        '时间戳字号',
        cueTimeFontSizeOverride == null
            ? '主题默认'
            : '${cueTimeFontSizeOverride!.toStringAsFixed(1)} sp',
        '主题默认',
        cueTimeFontSizeOverride != null,
        section: section,
      ),
      _ParamRecord(
        'cueTimeOpacity',
        '时间戳不透明度',
        resolvedCueTimeOpacity(isDark: isDark).toStringAsFixed(2),
        d.resolvedCueTimeOpacity(isDark: isDark).toStringAsFixed(2),
        cueTimeOpacityOverride != null,
        section: section,
      ),
      _ParamRecord(
        'cueTimeBottomGap',
        '时间戳底部间距',
        '${cueTimeBottomGap.toStringAsFixed(1)} dp',
        '${d.cueTimeBottomGap.toStringAsFixed(1)} dp',
        cueTimeBottomGap != d.cueTimeBottomGap,
        section: section,
      ),
      _ParamRecord(
        'showCueProgress',
        '当前句进度条',
        showCueProgress ? '开' : '关',
        '开',
        showCueProgress != d.showCueProgress,
        section: section,
      ),
      _ParamRecord(
        'progressWidth',
        '进度条宽度',
        '${progressWidth.toStringAsFixed(0)} dp',
        '${d.progressWidth.toStringAsFixed(0)} dp',
        progressWidth != d.progressWidth,
        section: section,
      ),
      _ParamRecord(
        'progressHeight',
        '进度条高度',
        '${progressHeight.toStringAsFixed(1)} dp',
        '${d.progressHeight.toStringAsFixed(1)} dp',
        progressHeight != d.progressHeight,
        section: section,
      ),
      _ParamRecord(
        'progressTopGap',
        '进度条上间距',
        '${progressTopGap.toStringAsFixed(1)} dp',
        '${d.progressTopGap.toStringAsFixed(1)} dp',
        progressTopGap != d.progressTopGap,
        section: section,
      ),
      _ParamRecord(
        'progressBgOpacity',
        '进度条底轨透明度',
        progressBgOpacity.toStringAsFixed(2),
        d.progressBgOpacity.toStringAsFixed(2),
        progressBgOpacity != d.progressBgOpacity,
        section: section,
      ),
      _ParamRecord(
        'switchStyleDurationMs',
        '切句字号色彩时长',
        '$switchStyleDurationMs ms',
        '${d.switchStyleDurationMs} ms',
        switchStyleDurationMs != d.switchStyleDurationMs,
        section: section,
      ),
      _ParamRecord(
        'switchScaleDurationMs',
        '切句缩放时长',
        '$switchScaleDurationMs ms',
        '${d.switchScaleDurationMs} ms',
        switchScaleDurationMs != d.switchScaleDurationMs,
        section: section,
      ),
      _ParamRecord(
        'followScrollDurationMs',
        '跟随滚动时长',
        '$followScrollDurationMs ms',
        '${d.followScrollDurationMs} ms',
        followScrollDurationMs != d.followScrollDurationMs,
        section: section,
      ),
      _ParamRecord(
        'collapseDurationMs',
        '时间进度折叠时长',
        '$collapseDurationMs ms',
        '${d.collapseDurationMs} ms',
        collapseDurationMs != d.collapseDurationMs,
        section: section,
      ),
    ];
  }

  int modifiedCountWith({LyricStyleParams defaults = defaults}) => records(
    isDark: true,
    section: _ParamSection.portraitLyrics,
    defaults: defaults,
  ).where((r) => r.changed).length;

  int get modifiedCount => modifiedCountWith();

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LyricStyleParams &&
        other.activeFontSize == activeFontSize &&
        other.inactiveFontSize == inactiveFontSize &&
        other.inactiveScale == inactiveScale &&
        other.activeFontWeightValue == activeFontWeightValue &&
        other.inactiveFontWeightValue == inactiveFontWeightValue &&
        other.lineHeight == lineHeight &&
        other.letterSpacing == letterSpacing &&
        other.useClauseWrapping == useClauseWrapping &&
        other.cueVerticalPadding == cueVerticalPadding &&
        other.headingGapOverride == headingGapOverride &&
        other.listTopPadding == listTopPadding &&
        other.listBottomPadding == listBottomPadding &&
        other.horizontalInset == horizontalInset &&
        other.followAlignment == followAlignment &&
        other.edgeZoneRatio == edgeZoneRatio &&
        other.edgeZoneMaxHeight == edgeZoneMaxHeight &&
        other.edgeMinScale == edgeMinScale &&
        other.edgeMinOpacity == edgeMinOpacity &&
        other.activeOpacity == activeOpacity &&
        other.inactiveOpacityFollowing == inactiveOpacityFollowing &&
        other.inactiveOpacityScrollingOverride ==
            inactiveOpacityScrollingOverride &&
        other.plainOpacityOverride == plainOpacityOverride &&
        other.cueTimeFontSizeOverride == cueTimeFontSizeOverride &&
        other.cueTimeOpacityOverride == cueTimeOpacityOverride &&
        other.cueTimeBottomGap == cueTimeBottomGap &&
        other.showCueProgress == showCueProgress &&
        other.progressWidth == progressWidth &&
        other.progressHeight == progressHeight &&
        other.progressTopGap == progressTopGap &&
        other.progressBgOpacity == progressBgOpacity &&
        other.switchStyleDurationMs == switchStyleDurationMs &&
        other.switchScaleDurationMs == switchScaleDurationMs &&
        other.followScrollDurationMs == followScrollDurationMs &&
        other.collapseDurationMs == collapseDurationMs;
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
    activeFontSize,
    inactiveFontSize,
    inactiveScale,
    activeFontWeightValue,
    inactiveFontWeightValue,
    lineHeight,
    letterSpacing,
    useClauseWrapping,
    cueVerticalPadding,
    headingGapOverride,
    listTopPadding,
    listBottomPadding,
    horizontalInset,
    followAlignment,
    edgeZoneRatio,
    edgeZoneMaxHeight,
    edgeMinScale,
    edgeMinOpacity,
    activeOpacity,
    inactiveOpacityFollowing,
    inactiveOpacityScrollingOverride,
    plainOpacityOverride,
    cueTimeFontSizeOverride,
    cueTimeOpacityOverride,
    cueTimeBottomGap,
    showCueProgress,
    progressWidth,
    progressHeight,
    progressTopGap,
    progressBgOpacity,
    switchStyleDurationMs,
    switchScaleDurationMs,
    followScrollDurationMs,
    collapseDurationMs,
  ]);
}

/// 播放页（竖屏歌词、封面页、横屏布局、横屏歌词）全套渲染参数集合。
///
/// 支持差分 JSON 持久化、竖/横屏独立歌词配置与对比报告输出。
@immutable
class LyricRenderParams {
  const LyricRenderParams({
    this.portraitLyrics = LyricStyleParams.defaults,
    this.landscapeLyrics = LyricStyleParams.landscapeDefaults,
    this.coverHorizontalPadding = 18.0,
    this.coverCornerRadius = 8.0,
    this.coverShadowOpacityOverride,
    this.coverHeadingGapOverride,
    this.coverPreviewGapOverride,
    this.coverTargetPreviewHeightOverride,
    this.coverTopShiftRatio = 0.45,
    this.coverTrackTitleFontSizeOverride,
    this.coverTrackTitleFontWeightValue = 700,
    this.coverWorkTitleFontSizeOverride,
    this.coverTitleInnerGap = 2.0,
    this.coverLyricFontSize = 19.0,
    this.coverLyricFontWeightValue = 700,
    this.coverLyricLineHeight = 1.40,
    this.coverLyricLetterSpacing = 0.0,
    this.coverLyricOpacity = 1.0,
    this.coverLyricCenter = false,
    this.coverLyricUseClauseWrapping = true,
    this.coverTransitionDurationMs = 380,
    this.coverOutgoingFadeFraction = 0.68,
    this.coverOutgoingMoveFraction = 0.75,
    this.coverIncomingDelayFraction = 0.10,
    this.coverOutgoingTravel = 11.0,
    this.coverIncomingTravel = 9.0,
    this.coverOutgoingTiltRad = 0.72,
    this.coverOutgoingScaleDrop = 0.06,
    this.coverOutgoingBlurSigma = 2.8,
    this.landscapeLeftRatio = 0.45,
    this.landscapeColumnGapOverride,
    this.landscapeRightMaxWidth = 560.0,
    this.landscapeHorizontalMarginOverride,
    this.landscapeTopMarginOverride,
    this.landscapeBottomMarginOverride,
    this.landscapeCoverPadding = 0.0,
    this.landscapeCoverControlsGapOverride,
    this.landscapeHeadingMaxHeightOverride,
    this.landscapeTrackTitleFontSizeOverride,
    this.landscapeTrackTitleFontWeightValue = 700,
    this.landscapeWorkTitleFontSizeOverride,
    this.landscapeTitleInnerGap = 2.0,
    this.landscapeRightToolGap = 8.0,
    this.landscapeToolRailWidth = 40.0,
  });

  static const LyricRenderParams defaults = LyricRenderParams();

  /// 竖屏全屏歌词样式参数。
  final LyricStyleParams portraitLyrics;

  /// 横屏右栏全屏歌词样式参数（独立调整，互不影响）。
  final LyricStyleParams landscapeLyrics;

  // 5. 封面与布局（竖屏封面页）
  final double coverHorizontalPadding;
  final double coverCornerRadius;
  final double? coverShadowOpacityOverride;
  final double? coverHeadingGapOverride;
  final double? coverPreviewGapOverride;
  final double? coverTargetPreviewHeightOverride;
  final double coverTopShiftRatio;

  // 6. 封面标题与单句歌词（竖屏封面页）
  final double? coverTrackTitleFontSizeOverride;
  final int coverTrackTitleFontWeightValue;
  final double? coverWorkTitleFontSizeOverride;
  final double coverTitleInnerGap;
  final double coverLyricFontSize;
  final int coverLyricFontWeightValue;
  final double coverLyricLineHeight;
  final double coverLyricLetterSpacing;
  final double coverLyricOpacity;
  final bool coverLyricCenter;
  final bool coverLyricUseClauseWrapping;

  // 7. 封面单句歌词切句动效（竖屏封面页）
  final int coverTransitionDurationMs;
  final double coverOutgoingFadeFraction;
  final double coverOutgoingMoveFraction;
  final double coverIncomingDelayFraction;
  final double coverOutgoingTravel;
  final double coverIncomingTravel;
  final double coverOutgoingTiltRad;
  final double coverOutgoingScaleDrop;
  final double coverOutgoingBlurSigma;

  // 8. 横屏双栏布局参数
  final double landscapeLeftRatio;
  final double? landscapeColumnGapOverride;
  final double landscapeRightMaxWidth;
  final double? landscapeHorizontalMarginOverride;
  final double? landscapeTopMarginOverride;
  final double? landscapeBottomMarginOverride;
  final double landscapeCoverPadding;
  final double? landscapeCoverControlsGapOverride;
  final double? landscapeHeadingMaxHeightOverride;
  final double? landscapeTrackTitleFontSizeOverride;
  final int landscapeTrackTitleFontWeightValue;
  final double? landscapeWorkTitleFontSizeOverride;
  final double landscapeTitleInnerGap;
  final double landscapeRightToolGap;
  final double landscapeToolRailWidth;

  LyricStyleParams forLyrics({required bool isLandscape}) =>
      isLandscape ? landscapeLyrics : portraitLyrics;

  // 竖屏歌词便捷只读属性（兼容既有调用点）。
  double get activeFontSize => portraitLyrics.activeFontSize;
  double get inactiveFontSize => portraitLyrics.inactiveFontSize;
  double get inactiveScale => portraitLyrics.inactiveScale;
  int get activeFontWeightValue => portraitLyrics.activeFontWeightValue;
  int get inactiveFontWeightValue => portraitLyrics.inactiveFontWeightValue;
  double get lineHeight => portraitLyrics.lineHeight;
  double get letterSpacing => portraitLyrics.letterSpacing;
  bool get useClauseWrapping => portraitLyrics.useClauseWrapping;
  double get cueVerticalPadding => portraitLyrics.cueVerticalPadding;
  double? get headingGapOverride => portraitLyrics.headingGapOverride;
  double get listTopPadding => portraitLyrics.listTopPadding;
  double get listBottomPadding => portraitLyrics.listBottomPadding;
  double get horizontalInset => portraitLyrics.horizontalInset;
  double get followAlignment => portraitLyrics.followAlignment;
  double get edgeZoneRatio => portraitLyrics.edgeZoneRatio;
  double get edgeZoneMaxHeight => portraitLyrics.edgeZoneMaxHeight;
  double get edgeMinScale => portraitLyrics.edgeMinScale;
  double get edgeMinOpacity => portraitLyrics.edgeMinOpacity;
  double get activeOpacity => portraitLyrics.activeOpacity;
  double get inactiveOpacityFollowing =>
      portraitLyrics.inactiveOpacityFollowing;
  double? get inactiveOpacityScrollingOverride =>
      portraitLyrics.inactiveOpacityScrollingOverride;
  double? get plainOpacityOverride => portraitLyrics.plainOpacityOverride;
  double? get cueTimeFontSizeOverride => portraitLyrics.cueTimeFontSizeOverride;
  double? get cueTimeOpacityOverride => portraitLyrics.cueTimeOpacityOverride;
  double get cueTimeBottomGap => portraitLyrics.cueTimeBottomGap;
  bool get showCueProgress => portraitLyrics.showCueProgress;
  double get progressWidth => portraitLyrics.progressWidth;
  double get progressHeight => portraitLyrics.progressHeight;
  double get progressTopGap => portraitLyrics.progressTopGap;
  double get progressBgOpacity => portraitLyrics.progressBgOpacity;
  int get switchStyleDurationMs => portraitLyrics.switchStyleDurationMs;
  int get switchScaleDurationMs => portraitLyrics.switchScaleDurationMs;
  int get followScrollDurationMs => portraitLyrics.followScrollDurationMs;
  int get collapseDurationMs => portraitLyrics.collapseDurationMs;

  static FontWeight weightFromValue(int value) => switch (value) {
    300 => FontWeight.w300,
    400 => FontWeight.w400,
    500 => FontWeight.w500,
    600 => FontWeight.w600,
    700 => FontWeight.w700,
    800 => FontWeight.w800,
    900 => FontWeight.w900,
    _ => FontWeight.w600,
  };

  FontWeight get activeFontWeight => portraitLyrics.activeFontWeight;
  FontWeight get inactiveFontWeight => portraitLyrics.inactiveFontWeight;
  FontWeight get coverTrackTitleFontWeight =>
      weightFromValue(coverTrackTitleFontWeightValue);
  FontWeight get coverLyricFontWeight =>
      weightFromValue(coverLyricFontWeightValue);
  FontWeight get landscapeTrackTitleFontWeight =>
      weightFromValue(landscapeTrackTitleFontWeightValue);

  double? get effectiveLetterSpacing => portraitLyrics.effectiveLetterSpacing;

  double? get effectiveCoverLyricLetterSpacing =>
      coverLyricLetterSpacing == 0.0 ? null : coverLyricLetterSpacing;

  double resolvedCoverShadowOpacity({required bool isDark}) =>
      coverShadowOpacityOverride ?? (isDark ? 0.50 : 0.16);

  double resolvedInactiveOpacity({
    required bool following,
    required bool isDark,
  }) => portraitLyrics.resolvedInactiveOpacity(
    following: following,
    isDark: isDark,
  );

  double resolvedPlainOpacity({required bool isDark}) =>
      portraitLyrics.resolvedPlainOpacity(isDark: isDark);

  double resolvedCueTimeOpacity({required bool isDark}) =>
      portraitLyrics.resolvedCueTimeOpacity(isDark: isDark);

  LyricRenderParams copyWith({
    LyricStyleParams? portraitLyrics,
    LyricStyleParams? landscapeLyrics,
    double? activeFontSize,
    double? inactiveFontSize,
    double? inactiveScale,
    int? activeFontWeightValue,
    int? inactiveFontWeightValue,
    double? lineHeight,
    double? letterSpacing,
    bool? useClauseWrapping,
    double? cueVerticalPadding,
    Object? headingGapOverride = _unset,
    double? listTopPadding,
    double? listBottomPadding,
    double? horizontalInset,
    double? followAlignment,
    double? edgeZoneRatio,
    double? edgeZoneMaxHeight,
    double? edgeMinScale,
    double? edgeMinOpacity,
    double? activeOpacity,
    double? inactiveOpacityFollowing,
    Object? inactiveOpacityScrollingOverride = _unset,
    Object? plainOpacityOverride = _unset,
    Object? cueTimeFontSizeOverride = _unset,
    Object? cueTimeOpacityOverride = _unset,
    double? cueTimeBottomGap,
    bool? showCueProgress,
    double? progressWidth,
    double? progressHeight,
    double? progressTopGap,
    double? progressBgOpacity,
    int? switchStyleDurationMs,
    int? switchScaleDurationMs,
    int? followScrollDurationMs,
    int? collapseDurationMs,
    double? coverHorizontalPadding,
    double? coverCornerRadius,
    Object? coverShadowOpacityOverride = _unset,
    Object? coverHeadingGapOverride = _unset,
    Object? coverPreviewGapOverride = _unset,
    Object? coverTargetPreviewHeightOverride = _unset,
    double? coverTopShiftRatio,
    Object? coverTrackTitleFontSizeOverride = _unset,
    int? coverTrackTitleFontWeightValue,
    Object? coverWorkTitleFontSizeOverride = _unset,
    double? coverTitleInnerGap,
    double? coverLyricFontSize,
    int? coverLyricFontWeightValue,
    double? coverLyricLineHeight,
    double? coverLyricLetterSpacing,
    double? coverLyricOpacity,
    bool? coverLyricCenter,
    bool? coverLyricUseClauseWrapping,
    int? coverTransitionDurationMs,
    double? coverOutgoingFadeFraction,
    double? coverOutgoingMoveFraction,
    double? coverIncomingDelayFraction,
    double? coverOutgoingTravel,
    double? coverIncomingTravel,
    double? coverOutgoingTiltRad,
    double? coverOutgoingScaleDrop,
    double? coverOutgoingBlurSigma,
    double? landscapeLeftRatio,
    Object? landscapeColumnGapOverride = _unset,
    double? landscapeRightMaxWidth,
    Object? landscapeHorizontalMarginOverride = _unset,
    Object? landscapeTopMarginOverride = _unset,
    Object? landscapeBottomMarginOverride = _unset,
    double? landscapeCoverPadding,
    Object? landscapeCoverControlsGapOverride = _unset,
    Object? landscapeHeadingMaxHeightOverride = _unset,
    Object? landscapeTrackTitleFontSizeOverride = _unset,
    int? landscapeTrackTitleFontWeightValue,
    Object? landscapeWorkTitleFontSizeOverride = _unset,
    double? landscapeTitleInnerGap,
    double? landscapeRightToolGap,
    double? landscapeToolRailWidth,
  }) {
    final nextPortrait = (portraitLyrics ?? this.portraitLyrics).copyWith(
      activeFontSize: activeFontSize,
      inactiveFontSize: inactiveFontSize,
      inactiveScale: inactiveScale,
      activeFontWeightValue: activeFontWeightValue,
      inactiveFontWeightValue: inactiveFontWeightValue,
      lineHeight: lineHeight,
      letterSpacing: letterSpacing,
      useClauseWrapping: useClauseWrapping,
      cueVerticalPadding: cueVerticalPadding,
      headingGapOverride: headingGapOverride,
      listTopPadding: listTopPadding,
      listBottomPadding: listBottomPadding,
      horizontalInset: horizontalInset,
      followAlignment: followAlignment,
      edgeZoneRatio: edgeZoneRatio,
      edgeZoneMaxHeight: edgeZoneMaxHeight,
      edgeMinScale: edgeMinScale,
      edgeMinOpacity: edgeMinOpacity,
      activeOpacity: activeOpacity,
      inactiveOpacityFollowing: inactiveOpacityFollowing,
      inactiveOpacityScrollingOverride: inactiveOpacityScrollingOverride,
      plainOpacityOverride: plainOpacityOverride,
      cueTimeFontSizeOverride: cueTimeFontSizeOverride,
      cueTimeOpacityOverride: cueTimeOpacityOverride,
      cueTimeBottomGap: cueTimeBottomGap,
      showCueProgress: showCueProgress,
      progressWidth: progressWidth,
      progressHeight: progressHeight,
      progressTopGap: progressTopGap,
      progressBgOpacity: progressBgOpacity,
      switchStyleDurationMs: switchStyleDurationMs,
      switchScaleDurationMs: switchScaleDurationMs,
      followScrollDurationMs: followScrollDurationMs,
      collapseDurationMs: collapseDurationMs,
    );
    return LyricRenderParams(
      portraitLyrics: nextPortrait,
      landscapeLyrics: landscapeLyrics ?? this.landscapeLyrics,
      coverHorizontalPadding:
          coverHorizontalPadding ?? this.coverHorizontalPadding,
      coverCornerRadius: coverCornerRadius ?? this.coverCornerRadius,
      coverShadowOpacityOverride: identical(coverShadowOpacityOverride, _unset)
          ? this.coverShadowOpacityOverride
          : coverShadowOpacityOverride as double?,
      coverHeadingGapOverride: identical(coverHeadingGapOverride, _unset)
          ? this.coverHeadingGapOverride
          : coverHeadingGapOverride as double?,
      coverPreviewGapOverride: identical(coverPreviewGapOverride, _unset)
          ? this.coverPreviewGapOverride
          : coverPreviewGapOverride as double?,
      coverTargetPreviewHeightOverride:
          identical(coverTargetPreviewHeightOverride, _unset)
          ? this.coverTargetPreviewHeightOverride
          : coverTargetPreviewHeightOverride as double?,
      coverTopShiftRatio: coverTopShiftRatio ?? this.coverTopShiftRatio,
      coverTrackTitleFontSizeOverride:
          identical(coverTrackTitleFontSizeOverride, _unset)
          ? this.coverTrackTitleFontSizeOverride
          : coverTrackTitleFontSizeOverride as double?,
      coverTrackTitleFontWeightValue:
          coverTrackTitleFontWeightValue ?? this.coverTrackTitleFontWeightValue,
      coverWorkTitleFontSizeOverride:
          identical(coverWorkTitleFontSizeOverride, _unset)
          ? this.coverWorkTitleFontSizeOverride
          : coverWorkTitleFontSizeOverride as double?,
      coverTitleInnerGap: coverTitleInnerGap ?? this.coverTitleInnerGap,
      coverLyricFontSize: coverLyricFontSize ?? this.coverLyricFontSize,
      coverLyricFontWeightValue:
          coverLyricFontWeightValue ?? this.coverLyricFontWeightValue,
      coverLyricLineHeight: coverLyricLineHeight ?? this.coverLyricLineHeight,
      coverLyricLetterSpacing:
          coverLyricLetterSpacing ?? this.coverLyricLetterSpacing,
      coverLyricOpacity: coverLyricOpacity ?? this.coverLyricOpacity,
      coverLyricCenter: coverLyricCenter ?? this.coverLyricCenter,
      coverLyricUseClauseWrapping:
          coverLyricUseClauseWrapping ?? this.coverLyricUseClauseWrapping,
      coverTransitionDurationMs:
          coverTransitionDurationMs ?? this.coverTransitionDurationMs,
      coverOutgoingFadeFraction:
          coverOutgoingFadeFraction ?? this.coverOutgoingFadeFraction,
      coverOutgoingMoveFraction:
          coverOutgoingMoveFraction ?? this.coverOutgoingMoveFraction,
      coverIncomingDelayFraction:
          coverIncomingDelayFraction ?? this.coverIncomingDelayFraction,
      coverOutgoingTravel: coverOutgoingTravel ?? this.coverOutgoingTravel,
      coverIncomingTravel: coverIncomingTravel ?? this.coverIncomingTravel,
      coverOutgoingTiltRad: coverOutgoingTiltRad ?? this.coverOutgoingTiltRad,
      coverOutgoingScaleDrop:
          coverOutgoingScaleDrop ?? this.coverOutgoingScaleDrop,
      coverOutgoingBlurSigma:
          coverOutgoingBlurSigma ?? this.coverOutgoingBlurSigma,
      landscapeLeftRatio: landscapeLeftRatio ?? this.landscapeLeftRatio,
      landscapeColumnGapOverride: identical(landscapeColumnGapOverride, _unset)
          ? this.landscapeColumnGapOverride
          : landscapeColumnGapOverride as double?,
      landscapeRightMaxWidth:
          landscapeRightMaxWidth ?? this.landscapeRightMaxWidth,
      landscapeHorizontalMarginOverride:
          identical(landscapeHorizontalMarginOverride, _unset)
          ? this.landscapeHorizontalMarginOverride
          : landscapeHorizontalMarginOverride as double?,
      landscapeTopMarginOverride: identical(landscapeTopMarginOverride, _unset)
          ? this.landscapeTopMarginOverride
          : landscapeTopMarginOverride as double?,
      landscapeBottomMarginOverride:
          identical(landscapeBottomMarginOverride, _unset)
          ? this.landscapeBottomMarginOverride
          : landscapeBottomMarginOverride as double?,
      landscapeCoverPadding:
          landscapeCoverPadding ?? this.landscapeCoverPadding,
      landscapeCoverControlsGapOverride:
          identical(landscapeCoverControlsGapOverride, _unset)
          ? this.landscapeCoverControlsGapOverride
          : landscapeCoverControlsGapOverride as double?,
      landscapeHeadingMaxHeightOverride:
          identical(landscapeHeadingMaxHeightOverride, _unset)
          ? this.landscapeHeadingMaxHeightOverride
          : landscapeHeadingMaxHeightOverride as double?,
      landscapeTrackTitleFontSizeOverride:
          identical(landscapeTrackTitleFontSizeOverride, _unset)
          ? this.landscapeTrackTitleFontSizeOverride
          : landscapeTrackTitleFontSizeOverride as double?,
      landscapeTrackTitleFontWeightValue:
          landscapeTrackTitleFontWeightValue ??
          this.landscapeTrackTitleFontWeightValue,
      landscapeWorkTitleFontSizeOverride:
          identical(landscapeWorkTitleFontSizeOverride, _unset)
          ? this.landscapeWorkTitleFontSizeOverride
          : landscapeWorkTitleFontSizeOverride as double?,
      landscapeTitleInnerGap:
          landscapeTitleInnerGap ?? this.landscapeTitleInnerGap,
      landscapeRightToolGap:
          landscapeRightToolGap ?? this.landscapeRightToolGap,
      landscapeToolRailWidth:
          landscapeToolRailWidth ?? this.landscapeToolRailWidth,
    );
  }

  /// 反序列化持久化的参数配置；任意缺失或越界字段回落并夹紧到安全范围。
  factory LyricRenderParams.fromJson(Map<String, dynamic>? json) {
    if (json == null || json.isEmpty) return defaults;
    final rawLandscape = json['landscapeLyrics'];
    final landscapeMap = rawLandscape is Map
        ? Map<String, dynamic>.from(rawLandscape)
        : null;
    return LyricRenderParams(
      portraitLyrics: LyricStyleParams.fromJson(json),
      landscapeLyrics: LyricStyleParams.fromJson(
        landscapeMap,
        defaults: LyricStyleParams.landscapeDefaults,
      ),
      coverHorizontalPadding: _readClampedDouble(
        json,
        'coverHorizontalPadding',
        defaults.coverHorizontalPadding,
        6.0,
        48.0,
      ),
      coverCornerRadius: _readClampedDouble(
        json,
        'coverCornerRadius',
        defaults.coverCornerRadius,
        0.0,
        32.0,
      ),
      coverShadowOpacityOverride: _readOptClampedDouble(
        json,
        'coverShadowOpacityOverride',
        0.0,
        0.85,
      ),
      coverHeadingGapOverride: _readOptClampedDouble(
        json,
        'coverHeadingGapOverride',
        0.0,
        36.0,
      ),
      coverPreviewGapOverride: _readOptClampedDouble(
        json,
        'coverPreviewGapOverride',
        0.0,
        36.0,
      ),
      coverTargetPreviewHeightOverride: _readOptClampedDouble(
        json,
        'coverTargetPreviewHeightOverride',
        44.0,
        180.0,
      ),
      coverTopShiftRatio: _readClampedDouble(
        json,
        'coverTopShiftRatio',
        defaults.coverTopShiftRatio,
        0.0,
        0.90,
      ),
      coverTrackTitleFontSizeOverride: _readOptClampedDouble(
        json,
        'coverTrackTitleFontSizeOverride',
        14.0,
        28.0,
      ),
      coverTrackTitleFontWeightValue: _readClampedInt(
        json,
        'coverTrackTitleFontWeightValue',
        defaults.coverTrackTitleFontWeightValue,
        400,
        800,
      ),
      coverWorkTitleFontSizeOverride: _readOptClampedDouble(
        json,
        'coverWorkTitleFontSizeOverride',
        9.5,
        18.0,
      ),
      coverTitleInnerGap: _readClampedDouble(
        json,
        'coverTitleInnerGap',
        defaults.coverTitleInnerGap,
        0.0,
        10.0,
      ),
      coverLyricFontSize: _readClampedDouble(
        json,
        'coverLyricFontSize',
        defaults.coverLyricFontSize,
        13.0,
        28.0,
      ),
      coverLyricFontWeightValue: _readClampedInt(
        json,
        'coverLyricFontWeightValue',
        defaults.coverLyricFontWeightValue,
        400,
        800,
      ),
      coverLyricLineHeight: _readClampedDouble(
        json,
        'coverLyricLineHeight',
        defaults.coverLyricLineHeight,
        1.05,
        1.90,
      ),
      coverLyricLetterSpacing: _readClampedDouble(
        json,
        'coverLyricLetterSpacing',
        defaults.coverLyricLetterSpacing,
        -0.5,
        2.0,
      ),
      coverLyricOpacity: _readClampedDouble(
        json,
        'coverLyricOpacity',
        defaults.coverLyricOpacity,
        0.50,
        1.00,
      ),
      coverLyricCenter: _readBool(
        json,
        'coverLyricCenter',
        defaults.coverLyricCenter,
      ),
      coverLyricUseClauseWrapping: _readBool(
        json,
        'coverLyricUseClauseWrapping',
        defaults.coverLyricUseClauseWrapping,
      ),
      coverTransitionDurationMs: _readClampedInt(
        json,
        'coverTransitionDurationMs',
        defaults.coverTransitionDurationMs,
        120,
        800,
      ),
      coverOutgoingFadeFraction: _readClampedDouble(
        json,
        'coverOutgoingFadeFraction',
        defaults.coverOutgoingFadeFraction,
        0.25,
        1.00,
      ),
      coverOutgoingMoveFraction: _readClampedDouble(
        json,
        'coverOutgoingMoveFraction',
        defaults.coverOutgoingMoveFraction,
        0.30,
        1.00,
      ),
      coverIncomingDelayFraction: _readClampedDouble(
        json,
        'coverIncomingDelayFraction',
        defaults.coverIncomingDelayFraction,
        0.00,
        0.45,
      ),
      coverOutgoingTravel: _readClampedDouble(
        json,
        'coverOutgoingTravel',
        defaults.coverOutgoingTravel,
        0.0,
        32.0,
      ),
      coverIncomingTravel: _readClampedDouble(
        json,
        'coverIncomingTravel',
        defaults.coverIncomingTravel,
        0.0,
        32.0,
      ),
      coverOutgoingTiltRad: _readClampedDouble(
        json,
        'coverOutgoingTiltRad',
        defaults.coverOutgoingTiltRad,
        0.00,
        1.40,
      ),
      coverOutgoingScaleDrop: _readClampedDouble(
        json,
        'coverOutgoingScaleDrop',
        defaults.coverOutgoingScaleDrop,
        0.00,
        0.30,
      ),
      coverOutgoingBlurSigma: _readClampedDouble(
        json,
        'coverOutgoingBlurSigma',
        defaults.coverOutgoingBlurSigma,
        0.0,
        8.0,
      ),
      landscapeLeftRatio: _readClampedDouble(
        json,
        'landscapeLeftRatio',
        defaults.landscapeLeftRatio,
        0.28,
        0.62,
      ),
      landscapeColumnGapOverride: _readOptClampedDouble(
        json,
        'landscapeColumnGapOverride',
        8.0,
        64.0,
      ),
      landscapeRightMaxWidth: _readClampedDouble(
        json,
        'landscapeRightMaxWidth',
        defaults.landscapeRightMaxWidth,
        360.0,
        900.0,
      ),
      landscapeHorizontalMarginOverride: _readOptClampedDouble(
        json,
        'landscapeHorizontalMarginOverride',
        0.0,
        64.0,
      ),
      landscapeTopMarginOverride: _readOptClampedDouble(
        json,
        'landscapeTopMarginOverride',
        0.0,
        48.0,
      ),
      landscapeBottomMarginOverride: _readOptClampedDouble(
        json,
        'landscapeBottomMarginOverride',
        0.0,
        48.0,
      ),
      landscapeCoverPadding: _readClampedDouble(
        json,
        'landscapeCoverPadding',
        defaults.landscapeCoverPadding,
        0.0,
        36.0,
      ),
      landscapeCoverControlsGapOverride: _readOptClampedDouble(
        json,
        'landscapeCoverControlsGapOverride',
        0.0,
        36.0,
      ),
      landscapeHeadingMaxHeightOverride: _readOptClampedDouble(
        json,
        'landscapeHeadingMaxHeightOverride',
        48.0,
        220.0,
      ),
      landscapeTrackTitleFontSizeOverride: _readOptClampedDouble(
        json,
        'landscapeTrackTitleFontSizeOverride',
        13.0,
        26.0,
      ),
      landscapeTrackTitleFontWeightValue: _readClampedInt(
        json,
        'landscapeTrackTitleFontWeightValue',
        defaults.landscapeTrackTitleFontWeightValue,
        400,
        800,
      ),
      landscapeWorkTitleFontSizeOverride: _readOptClampedDouble(
        json,
        'landscapeWorkTitleFontSizeOverride',
        9.5,
        18.0,
      ),
      landscapeTitleInnerGap: _readClampedDouble(
        json,
        'landscapeTitleInnerGap',
        defaults.landscapeTitleInnerGap,
        0.0,
        10.0,
      ),
      landscapeRightToolGap: _readClampedDouble(
        json,
        'landscapeRightToolGap',
        defaults.landscapeRightToolGap,
        0.0,
        24.0,
      ),
      landscapeToolRailWidth: _readClampedDouble(
        json,
        'landscapeToolRailWidth',
        defaults.landscapeToolRailWidth,
        34.0,
        56.0,
      ),
    );
  }

  /// 仅编码相对默认值发生变化的参数项，保持存储精简。
  Map<String, dynamic> toJsonDiff() {
    const d = defaults;
    final landscapeLyricDiff = landscapeLyrics.toJsonDiff(
      defaults: LyricStyleParams.landscapeDefaults,
    );
    return <String, dynamic>{
      ...portraitLyrics.toJsonDiff(),
      if (coverHorizontalPadding != d.coverHorizontalPadding)
        'coverHorizontalPadding': coverHorizontalPadding,
      if (coverCornerRadius != d.coverCornerRadius)
        'coverCornerRadius': coverCornerRadius,
      if (coverShadowOpacityOverride != null)
        'coverShadowOpacityOverride': coverShadowOpacityOverride,
      if (coverHeadingGapOverride != null)
        'coverHeadingGapOverride': coverHeadingGapOverride,
      if (coverPreviewGapOverride != null)
        'coverPreviewGapOverride': coverPreviewGapOverride,
      if (coverTargetPreviewHeightOverride != null)
        'coverTargetPreviewHeightOverride': coverTargetPreviewHeightOverride,
      if (coverTopShiftRatio != d.coverTopShiftRatio)
        'coverTopShiftRatio': coverTopShiftRatio,
      if (coverTrackTitleFontSizeOverride != null)
        'coverTrackTitleFontSizeOverride': coverTrackTitleFontSizeOverride,
      if (coverTrackTitleFontWeightValue != d.coverTrackTitleFontWeightValue)
        'coverTrackTitleFontWeightValue': coverTrackTitleFontWeightValue,
      if (coverWorkTitleFontSizeOverride != null)
        'coverWorkTitleFontSizeOverride': coverWorkTitleFontSizeOverride,
      if (coverTitleInnerGap != d.coverTitleInnerGap)
        'coverTitleInnerGap': coverTitleInnerGap,
      if (coverLyricFontSize != d.coverLyricFontSize)
        'coverLyricFontSize': coverLyricFontSize,
      if (coverLyricFontWeightValue != d.coverLyricFontWeightValue)
        'coverLyricFontWeightValue': coverLyricFontWeightValue,
      if (coverLyricLineHeight != d.coverLyricLineHeight)
        'coverLyricLineHeight': coverLyricLineHeight,
      if (coverLyricLetterSpacing != d.coverLyricLetterSpacing)
        'coverLyricLetterSpacing': coverLyricLetterSpacing,
      if (coverLyricOpacity != d.coverLyricOpacity)
        'coverLyricOpacity': coverLyricOpacity,
      if (coverLyricCenter != d.coverLyricCenter)
        'coverLyricCenter': coverLyricCenter,
      if (coverLyricUseClauseWrapping != d.coverLyricUseClauseWrapping)
        'coverLyricUseClauseWrapping': coverLyricUseClauseWrapping,
      if (coverTransitionDurationMs != d.coverTransitionDurationMs)
        'coverTransitionDurationMs': coverTransitionDurationMs,
      if (coverOutgoingFadeFraction != d.coverOutgoingFadeFraction)
        'coverOutgoingFadeFraction': coverOutgoingFadeFraction,
      if (coverOutgoingMoveFraction != d.coverOutgoingMoveFraction)
        'coverOutgoingMoveFraction': coverOutgoingMoveFraction,
      if (coverIncomingDelayFraction != d.coverIncomingDelayFraction)
        'coverIncomingDelayFraction': coverIncomingDelayFraction,
      if (coverOutgoingTravel != d.coverOutgoingTravel)
        'coverOutgoingTravel': coverOutgoingTravel,
      if (coverIncomingTravel != d.coverIncomingTravel)
        'coverIncomingTravel': coverIncomingTravel,
      if (coverOutgoingTiltRad != d.coverOutgoingTiltRad)
        'coverOutgoingTiltRad': coverOutgoingTiltRad,
      if (coverOutgoingScaleDrop != d.coverOutgoingScaleDrop)
        'coverOutgoingScaleDrop': coverOutgoingScaleDrop,
      if (coverOutgoingBlurSigma != d.coverOutgoingBlurSigma)
        'coverOutgoingBlurSigma': coverOutgoingBlurSigma,
      if (landscapeLeftRatio != d.landscapeLeftRatio)
        'landscapeLeftRatio': landscapeLeftRatio,
      if (landscapeColumnGapOverride != null)
        'landscapeColumnGapOverride': landscapeColumnGapOverride,
      if (landscapeRightMaxWidth != d.landscapeRightMaxWidth)
        'landscapeRightMaxWidth': landscapeRightMaxWidth,
      if (landscapeHorizontalMarginOverride != null)
        'landscapeHorizontalMarginOverride': landscapeHorizontalMarginOverride,
      if (landscapeTopMarginOverride != null)
        'landscapeTopMarginOverride': landscapeTopMarginOverride,
      if (landscapeBottomMarginOverride != null)
        'landscapeBottomMarginOverride': landscapeBottomMarginOverride,
      if (landscapeCoverPadding != d.landscapeCoverPadding)
        'landscapeCoverPadding': landscapeCoverPadding,
      if (landscapeCoverControlsGapOverride != null)
        'landscapeCoverControlsGapOverride': landscapeCoverControlsGapOverride,
      if (landscapeHeadingMaxHeightOverride != null)
        'landscapeHeadingMaxHeightOverride': landscapeHeadingMaxHeightOverride,
      if (landscapeTrackTitleFontSizeOverride != null)
        'landscapeTrackTitleFontSizeOverride':
            landscapeTrackTitleFontSizeOverride,
      if (landscapeTrackTitleFontWeightValue !=
          d.landscapeTrackTitleFontWeightValue)
        'landscapeTrackTitleFontWeightValue':
            landscapeTrackTitleFontWeightValue,
      if (landscapeWorkTitleFontSizeOverride != null)
        'landscapeWorkTitleFontSizeOverride':
            landscapeWorkTitleFontSizeOverride,
      if (landscapeTitleInnerGap != d.landscapeTitleInnerGap)
        'landscapeTitleInnerGap': landscapeTitleInnerGap,
      if (landscapeRightToolGap != d.landscapeRightToolGap)
        'landscapeRightToolGap': landscapeRightToolGap,
      if (landscapeToolRailWidth != d.landscapeToolRailWidth)
        'landscapeToolRailWidth': landscapeToolRailWidth,
      if (landscapeLyricDiff.isNotEmpty) 'landscapeLyrics': landscapeLyricDiff,
    };
  }

  List<_ParamRecord> _coverRecords({required bool isDark}) {
    const d = defaults;
    return [
      _ParamRecord(
        'coverHorizontalPadding',
        '封面左右边距',
        '${coverHorizontalPadding.toStringAsFixed(0)} dp',
        '${d.coverHorizontalPadding.toStringAsFixed(0)} dp',
        coverHorizontalPadding != d.coverHorizontalPadding,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverCornerRadius',
        '封面圆角',
        '${coverCornerRadius.toStringAsFixed(0)} dp',
        '${d.coverCornerRadius.toStringAsFixed(0)} dp',
        coverCornerRadius != d.coverCornerRadius,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverShadowOpacity',
        '封面阴影浓度',
        resolvedCoverShadowOpacity(isDark: isDark).toStringAsFixed(2),
        d.resolvedCoverShadowOpacity(isDark: isDark).toStringAsFixed(2),
        coverShadowOpacityOverride != null,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverHeadingGapOverride',
        '封面与标题间距(有词)',
        coverHeadingGapOverride == null
            ? '自动'
            : '${coverHeadingGapOverride!.toStringAsFixed(0)} dp',
        '自动',
        coverHeadingGapOverride != null,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverPreviewGapOverride',
        '标题与歌词间距',
        coverPreviewGapOverride == null
            ? '自动'
            : '${coverPreviewGapOverride!.toStringAsFixed(0)} dp',
        '自动',
        coverPreviewGapOverride != null,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverTargetPreviewHeightOverride',
        '单句歌词目标高度',
        coverTargetPreviewHeightOverride == null
            ? '自动'
            : '${coverTargetPreviewHeightOverride!.toStringAsFixed(0)} dp',
        '自动',
        coverTargetPreviewHeightOverride != null,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverTopShiftRatio',
        '有歌词顶距分配比',
        coverTopShiftRatio.toStringAsFixed(2),
        d.coverTopShiftRatio.toStringAsFixed(2),
        coverTopShiftRatio != d.coverTopShiftRatio,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverTrackTitleFontSizeOverride',
        '曲目名字号',
        coverTrackTitleFontSizeOverride == null
            ? '自动'
            : '${coverTrackTitleFontSizeOverride!.toStringAsFixed(1)} sp',
        '自动',
        coverTrackTitleFontSizeOverride != null,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverTrackTitleFontWeight',
        '曲目名字重',
        'w$coverTrackTitleFontWeightValue',
        'w${d.coverTrackTitleFontWeightValue}',
        coverTrackTitleFontWeightValue != d.coverTrackTitleFontWeightValue,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverWorkTitleFontSizeOverride',
        '作品名字号',
        coverWorkTitleFontSizeOverride == null
            ? '自动'
            : '${coverWorkTitleFontSizeOverride!.toStringAsFixed(1)} sp',
        '自动',
        coverWorkTitleFontSizeOverride != null,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverTitleInnerGap',
        '曲目与作品名间距',
        '${coverTitleInnerGap.toStringAsFixed(1)} dp',
        '${d.coverTitleInnerGap.toStringAsFixed(1)} dp',
        coverTitleInnerGap != d.coverTitleInnerGap,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverLyricFontSize',
        '封面歌词字号',
        '${coverLyricFontSize.toStringAsFixed(1)} sp',
        '${d.coverLyricFontSize.toStringAsFixed(1)} sp',
        coverLyricFontSize != d.coverLyricFontSize,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverLyricFontWeight',
        '封面歌词字重',
        'w$coverLyricFontWeightValue',
        'w${d.coverLyricFontWeightValue}',
        coverLyricFontWeightValue != d.coverLyricFontWeightValue,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverLyricLineHeight',
        '封面歌词行高',
        coverLyricLineHeight.toStringAsFixed(2),
        d.coverLyricLineHeight.toStringAsFixed(2),
        coverLyricLineHeight != d.coverLyricLineHeight,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverLyricLetterSpacing',
        '封面歌词字距',
        '${coverLyricLetterSpacing.toStringAsFixed(1)} dp',
        '${d.coverLyricLetterSpacing.toStringAsFixed(1)} dp',
        coverLyricLetterSpacing != d.coverLyricLetterSpacing,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverLyricOpacity',
        '封面歌词透明度',
        coverLyricOpacity.toStringAsFixed(2),
        d.coverLyricOpacity.toStringAsFixed(2),
        coverLyricOpacity != d.coverLyricOpacity,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverLyricCenter',
        '封面歌词居中',
        coverLyricCenter ? '开' : '关',
        '关',
        coverLyricCenter != d.coverLyricCenter,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverLyricUseClauseWrapping',
        '封面歌词小句换行',
        coverLyricUseClauseWrapping ? '开' : '关',
        '开',
        coverLyricUseClauseWrapping != d.coverLyricUseClauseWrapping,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverTransitionDurationMs',
        '封面切句时长',
        '$coverTransitionDurationMs ms',
        '${d.coverTransitionDurationMs} ms',
        coverTransitionDurationMs != d.coverTransitionDurationMs,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverOutgoingFadeFraction',
        '封面旧句淡出占比',
        coverOutgoingFadeFraction.toStringAsFixed(2),
        d.coverOutgoingFadeFraction.toStringAsFixed(2),
        coverOutgoingFadeFraction != d.coverOutgoingFadeFraction,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverOutgoingMoveFraction',
        '封面旧句位移占比',
        coverOutgoingMoveFraction.toStringAsFixed(2),
        d.coverOutgoingMoveFraction.toStringAsFixed(2),
        coverOutgoingMoveFraction != d.coverOutgoingMoveFraction,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverIncomingDelayFraction',
        '封面新句延迟占比',
        coverIncomingDelayFraction.toStringAsFixed(2),
        d.coverIncomingDelayFraction.toStringAsFixed(2),
        coverIncomingDelayFraction != d.coverIncomingDelayFraction,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverOutgoingTravel',
        '封面旧句位移',
        '${coverOutgoingTravel.toStringAsFixed(0)} dp',
        '${d.coverOutgoingTravel.toStringAsFixed(0)} dp',
        coverOutgoingTravel != d.coverOutgoingTravel,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverIncomingTravel',
        '封面新句位移',
        '${coverIncomingTravel.toStringAsFixed(0)} dp',
        '${d.coverIncomingTravel.toStringAsFixed(0)} dp',
        coverIncomingTravel != d.coverIncomingTravel,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverOutgoingTiltRad',
        '封面旧句仰翻弧度',
        coverOutgoingTiltRad.toStringAsFixed(2),
        d.coverOutgoingTiltRad.toStringAsFixed(2),
        coverOutgoingTiltRad != d.coverOutgoingTiltRad,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverOutgoingScaleDrop',
        '封面旧句收缩幅度',
        coverOutgoingScaleDrop.toStringAsFixed(2),
        d.coverOutgoingScaleDrop.toStringAsFixed(2),
        coverOutgoingScaleDrop != d.coverOutgoingScaleDrop,
        section: _ParamSection.cover,
      ),
      _ParamRecord(
        'coverOutgoingBlurSigma',
        '封面旧句模糊半径',
        coverOutgoingBlurSigma.toStringAsFixed(1),
        d.coverOutgoingBlurSigma.toStringAsFixed(1),
        coverOutgoingBlurSigma != d.coverOutgoingBlurSigma,
        section: _ParamSection.cover,
      ),
    ];
  }

  List<_ParamRecord> _landscapeLayoutRecords() {
    const d = defaults;
    return [
      _ParamRecord(
        'landscapeLeftRatio',
        '横屏左栏宽度比',
        '${(landscapeLeftRatio * 100).round()}%',
        '${(d.landscapeLeftRatio * 100).round()}%',
        landscapeLeftRatio != d.landscapeLeftRatio,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeColumnGapOverride',
        '横屏左右栏中缝',
        landscapeColumnGapOverride == null
            ? '自动'
            : '${landscapeColumnGapOverride!.toStringAsFixed(0)} dp',
        '自动',
        landscapeColumnGapOverride != null,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeRightMaxWidth',
        '横屏右栏最大宽度',
        '${landscapeRightMaxWidth.toStringAsFixed(0)} dp',
        '${d.landscapeRightMaxWidth.toStringAsFixed(0)} dp',
        landscapeRightMaxWidth != d.landscapeRightMaxWidth,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeHorizontalMarginOverride',
        '横屏左右安全边距',
        landscapeHorizontalMarginOverride == null
            ? '自动'
            : '${landscapeHorizontalMarginOverride!.toStringAsFixed(0)} dp',
        '自动',
        landscapeHorizontalMarginOverride != null,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeTopMarginOverride',
        '横屏顶部安全边距',
        landscapeTopMarginOverride == null
            ? '自动'
            : '${landscapeTopMarginOverride!.toStringAsFixed(0)} dp',
        '自动',
        landscapeTopMarginOverride != null,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeBottomMarginOverride',
        '横屏底部安全边距',
        landscapeBottomMarginOverride == null
            ? '自动'
            : '${landscapeBottomMarginOverride!.toStringAsFixed(0)} dp',
        '自动',
        landscapeBottomMarginOverride != null,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeCoverPadding',
        '横屏封面内边距',
        '${landscapeCoverPadding.toStringAsFixed(0)} dp',
        '${d.landscapeCoverPadding.toStringAsFixed(0)} dp',
        landscapeCoverPadding != d.landscapeCoverPadding,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeCoverControlsGapOverride',
        '横屏封面↔底栏间距',
        landscapeCoverControlsGapOverride == null
            ? '自动'
            : '${landscapeCoverControlsGapOverride!.toStringAsFixed(0)} dp',
        '自动',
        landscapeCoverControlsGapOverride != null,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeHeadingMaxHeightOverride',
        '横屏标题最大高度',
        landscapeHeadingMaxHeightOverride == null
            ? '自动'
            : '${landscapeHeadingMaxHeightOverride!.toStringAsFixed(0)} dp',
        '自动',
        landscapeHeadingMaxHeightOverride != null,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeTrackTitleFontSizeOverride',
        '横屏曲目名字号',
        landscapeTrackTitleFontSizeOverride == null
            ? '自动'
            : '${landscapeTrackTitleFontSizeOverride!.toStringAsFixed(1)} sp',
        '自动',
        landscapeTrackTitleFontSizeOverride != null,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeTrackTitleFontWeight',
        '横屏曲目名字重',
        'w$landscapeTrackTitleFontWeightValue',
        'w${d.landscapeTrackTitleFontWeightValue}',
        landscapeTrackTitleFontWeightValue !=
            d.landscapeTrackTitleFontWeightValue,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeWorkTitleFontSizeOverride',
        '横屏作品名字号',
        landscapeWorkTitleFontSizeOverride == null
            ? '自动'
            : '${landscapeWorkTitleFontSizeOverride!.toStringAsFixed(1)} sp',
        '自动',
        landscapeWorkTitleFontSizeOverride != null,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeTitleInnerGap',
        '横屏曲目↔作品距',
        '${landscapeTitleInnerGap.toStringAsFixed(1)} dp',
        '${d.landscapeTitleInnerGap.toStringAsFixed(1)} dp',
        landscapeTitleInnerGap != d.landscapeTitleInnerGap,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeRightToolGap',
        '横屏歌词↔工具列距',
        '${landscapeRightToolGap.toStringAsFixed(0)} dp',
        '${d.landscapeRightToolGap.toStringAsFixed(0)} dp',
        landscapeRightToolGap != d.landscapeRightToolGap,
        section: _ParamSection.landscapeLayout,
      ),
      _ParamRecord(
        'landscapeToolRailWidth',
        '横屏右工具列宽度',
        '${landscapeToolRailWidth.toStringAsFixed(0)} dp',
        '${d.landscapeToolRailWidth.toStringAsFixed(0)} dp',
        landscapeToolRailWidth != d.landscapeToolRailWidth,
        section: _ParamSection.landscapeLayout,
      ),
    ];
  }

  int get lyricsModifiedCount => portraitLyrics.modifiedCount;

  int get coverModifiedCount =>
      _coverRecords(isDark: true).where((r) => r.changed).length;

  int get landscapeLayoutModifiedCount =>
      _landscapeLayoutRecords().where((r) => r.changed).length;

  int get landscapeLyricsModifiedCount => landscapeLyrics.modifiedCountWith(
    defaults: LyricStyleParams.landscapeDefaults,
  );

  int get modifiedCount =>
      lyricsModifiedCount +
      coverModifiedCount +
      landscapeLayoutModifiedCount +
      landscapeLyricsModifiedCount;

  /// 输出易读的参数摘要，方便记录或分享当前配置。
  String formatReport({required bool isDark}) {
    final portraitRecords = portraitLyrics.records(
      isDark: isDark,
      section: _ParamSection.portraitLyrics,
    );
    final coverList = _coverRecords(isDark: isDark);
    final layoutList = _landscapeLayoutRecords();
    final landscapeList = landscapeLyrics.records(
      isDark: isDark,
      section: _ParamSection.landscapeLyrics,
      defaults: LyricStyleParams.landscapeDefaults,
    );
    final modified = <_ParamRecord>[
      ...portraitRecords,
      ...coverList,
      ...layoutList,
      ...landscapeList,
    ].where((r) => r.changed).toList();

    final buf = StringBuffer()..writeln('=== Kikoe 歌词渲染参数 ===');
    if (modified.isNotEmpty) {
      buf.writeln('[已修改 (${modified.length})]');
      for (final item in modified) {
        final prefix = switch (item.section) {
          _ParamSection.portraitLyrics => '',
          _ParamSection.cover => '[封面] ',
          _ParamSection.landscapeLayout => '[横屏布局] ',
          _ParamSection.landscapeLyrics => '[横屏歌词] ',
        };
        buf.writeln(
          '- $prefix${item.label} (${item.key}): ${item.valueText} (默认 ${item.defaultText})',
        );
      }
      buf.writeln();
    }
    buf.writeln('[全部当前值]');
    for (final item in portraitRecords) {
      buf.writeln('${item.key}: ${item.valueText}');
    }
    buf.writeln();
    buf.writeln('[封面页参数]');
    for (final item in coverList) {
      buf.writeln('${item.key}: ${item.valueText}');
    }
    buf.writeln();
    buf.writeln('[横屏布局参数]');
    for (final item in layoutList) {
      buf.writeln('${item.key}: ${item.valueText}');
    }
    buf.writeln();
    buf.writeln('[横屏歌词参数]');
    for (final item in landscapeList) {
      buf.writeln('${item.key}: ${item.valueText}');
    }
    return buf.toString().trimRight();
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LyricRenderParams &&
        other.portraitLyrics == portraitLyrics &&
        other.landscapeLyrics == landscapeLyrics &&
        other.coverHorizontalPadding == coverHorizontalPadding &&
        other.coverCornerRadius == coverCornerRadius &&
        other.coverShadowOpacityOverride == coverShadowOpacityOverride &&
        other.coverHeadingGapOverride == coverHeadingGapOverride &&
        other.coverPreviewGapOverride == coverPreviewGapOverride &&
        other.coverTargetPreviewHeightOverride ==
            coverTargetPreviewHeightOverride &&
        other.coverTopShiftRatio == coverTopShiftRatio &&
        other.coverTrackTitleFontSizeOverride ==
            coverTrackTitleFontSizeOverride &&
        other.coverTrackTitleFontWeightValue ==
            coverTrackTitleFontWeightValue &&
        other.coverWorkTitleFontSizeOverride ==
            coverWorkTitleFontSizeOverride &&
        other.coverTitleInnerGap == coverTitleInnerGap &&
        other.coverLyricFontSize == coverLyricFontSize &&
        other.coverLyricFontWeightValue == coverLyricFontWeightValue &&
        other.coverLyricLineHeight == coverLyricLineHeight &&
        other.coverLyricLetterSpacing == coverLyricLetterSpacing &&
        other.coverLyricOpacity == coverLyricOpacity &&
        other.coverLyricCenter == coverLyricCenter &&
        other.coverLyricUseClauseWrapping == coverLyricUseClauseWrapping &&
        other.coverTransitionDurationMs == coverTransitionDurationMs &&
        other.coverOutgoingFadeFraction == coverOutgoingFadeFraction &&
        other.coverOutgoingMoveFraction == coverOutgoingMoveFraction &&
        other.coverIncomingDelayFraction == coverIncomingDelayFraction &&
        other.coverOutgoingTravel == coverOutgoingTravel &&
        other.coverIncomingTravel == coverIncomingTravel &&
        other.coverOutgoingTiltRad == coverOutgoingTiltRad &&
        other.coverOutgoingScaleDrop == coverOutgoingScaleDrop &&
        other.coverOutgoingBlurSigma == coverOutgoingBlurSigma &&
        other.landscapeLeftRatio == landscapeLeftRatio &&
        other.landscapeColumnGapOverride == landscapeColumnGapOverride &&
        other.landscapeRightMaxWidth == landscapeRightMaxWidth &&
        other.landscapeHorizontalMarginOverride ==
            landscapeHorizontalMarginOverride &&
        other.landscapeTopMarginOverride == landscapeTopMarginOverride &&
        other.landscapeBottomMarginOverride == landscapeBottomMarginOverride &&
        other.landscapeCoverPadding == landscapeCoverPadding &&
        other.landscapeCoverControlsGapOverride ==
            landscapeCoverControlsGapOverride &&
        other.landscapeHeadingMaxHeightOverride ==
            landscapeHeadingMaxHeightOverride &&
        other.landscapeTrackTitleFontSizeOverride ==
            landscapeTrackTitleFontSizeOverride &&
        other.landscapeTrackTitleFontWeightValue ==
            landscapeTrackTitleFontWeightValue &&
        other.landscapeWorkTitleFontSizeOverride ==
            landscapeWorkTitleFontSizeOverride &&
        other.landscapeTitleInnerGap == landscapeTitleInnerGap &&
        other.landscapeRightToolGap == landscapeRightToolGap &&
        other.landscapeToolRailWidth == landscapeToolRailWidth;
  }

  @override
  int get hashCode => Object.hashAll(<Object?>[
    portraitLyrics,
    landscapeLyrics,
    coverHorizontalPadding,
    coverCornerRadius,
    coverShadowOpacityOverride,
    coverHeadingGapOverride,
    coverPreviewGapOverride,
    coverTargetPreviewHeightOverride,
    coverTopShiftRatio,
    coverTrackTitleFontSizeOverride,
    coverTrackTitleFontWeightValue,
    coverWorkTitleFontSizeOverride,
    coverTitleInnerGap,
    coverLyricFontSize,
    coverLyricFontWeightValue,
    coverLyricLineHeight,
    coverLyricLetterSpacing,
    coverLyricOpacity,
    coverLyricCenter,
    coverLyricUseClauseWrapping,
    coverTransitionDurationMs,
    coverOutgoingFadeFraction,
    coverOutgoingMoveFraction,
    coverIncomingDelayFraction,
    coverOutgoingTravel,
    coverIncomingTravel,
    coverOutgoingTiltRad,
    coverOutgoingScaleDrop,
    coverOutgoingBlurSigma,
    landscapeLeftRatio,
    landscapeColumnGapOverride,
    landscapeRightMaxWidth,
    landscapeHorizontalMarginOverride,
    landscapeTopMarginOverride,
    landscapeBottomMarginOverride,
    landscapeCoverPadding,
    landscapeCoverControlsGapOverride,
    landscapeHeadingMaxHeightOverride,
    landscapeTrackTitleFontSizeOverride,
    landscapeTrackTitleFontWeightValue,
    landscapeWorkTitleFontSizeOverride,
    landscapeTitleInnerGap,
    landscapeRightToolGap,
    landscapeToolRailWidth,
  ]);
}

enum _ParamSection { portraitLyrics, cover, landscapeLayout, landscapeLyrics }

class _ParamRecord {
  const _ParamRecord(
    this.key,
    this.label,
    this.valueText,
    this.defaultText,
    this.changed, {
    required this.section,
  });

  final String key;
  final String label;
  final String valueText;
  final String defaultText;
  final bool changed;
  final _ParamSection section;
}

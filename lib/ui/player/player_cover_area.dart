import 'dart:ui' show ImageFilter;

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../app_services.dart';
import '../../data/models/playback_track.dart';
import '../../state/app_settings.dart';
import '../../state/playback/playback_controller.dart';
import 'player_colors.dart';
import 'player_common.dart';

/// 播放页背景：当前封面高斯模糊 + 明暗渐变遮罩。
///
/// 外层使用 [RepaintBoundary] 隔离 `sigma=42` 重模糊图层，避免进度条、
/// 歌词或手势动画期间每帧重新模糊背景。
class PlayerBackground extends StatelessWidget {
  const PlayerBackground({super.key, required this.track});

  final PlaybackTrack track;

  @override
  Widget build(BuildContext context) {
    final cover = trackCoverUrl(context, track);
    final colors = PlayerColors.of(context);
    final placeholder = ColoredBox(color: colors.backgroundPlaceholder);
    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (cover != null && cover.isNotEmpty)
            ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: 42, sigmaY: 42),
              child: CachedNetworkImage(
                imageUrl: cover,
                httpHeaders: context.read<AppServices>().api.authHeadersFor(
                  cover,
                ),
                fit: BoxFit.cover,
                placeholder: (_, __) => placeholder,
                errorWidget: (_, __, ___) => placeholder,
              ),
            )
          else
            placeholder,
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: colors.backgroundGradientColors,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 封面区（真实比例完整显示，无角标 / 无 CV 叠层）。
class PlayerCoverArea extends StatelessWidget {
  const PlayerCoverArea({super.key, required this.controller});

  final PlaybackController controller;

  @override
  Widget build(BuildContext context) {
    final track = controller.current;
    final url = track == null ? null : trackCoverUrl(context, track);
    final colors = PlayerColors.of(context);
    final coverStyle = context
        .select<AppSettings, ({double radius, double? shadowOpacity})>(
          (s) => (
            radius: s.lyricRenderParams.coverCornerRadius,
            shadowOpacity: s.lyricRenderParams.coverShadowOpacityOverride,
          ),
        );
    final borderRadius = BorderRadius.circular(coverStyle.radius);
    final resolvedShadow = coverStyle.shadowOpacity == null
        ? colors.coverShadow
        : Colors.black.withValues(alpha: coverStyle.shadowOpacity!);

    // 按封面真实宽高比在可用区域内最大化（Center + AspectRatio 不会产生白边）。
    return Semantics(
      image: true,
      label: '播放封面',
      child: PlayerAspectCover(
        key: const Key('player-cover'),
        url: url,
        builder: (context, ratio) => Center(
          child: AspectRatio(
            key: const Key('player-cover-box'),
            aspectRatio: ratio,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: borderRadius,
                boxShadow: resolvedShadow.a <= 0
                    ? null
                    : [
                        BoxShadow(
                          color: resolvedShadow,
                          blurRadius: 30,
                          offset: const Offset(0, 12),
                        ),
                      ],
              ),
              child: ClipRRect(
                borderRadius: borderRadius,
                child: _CoverImage(url: url),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 封面图片（使用外层 AspectRatio 的尺寸，BoxFit.cover 精确铺满）。
class _CoverImage extends StatelessWidget {
  const _CoverImage({this.url});

  final String? url;

  @override
  Widget build(BuildContext context) {
    final colors = PlayerColors.of(context);
    final placeholder = Container(
      color: colors.coverPlaceholderBg,
      alignment: Alignment.center,
      child: Icon(
        Icons.music_note_rounded,
        size: 40,
        color: colors.coverPlaceholderIcon,
      ),
    );
    final imageUrl = url;
    if (imageUrl == null || imageUrl.isEmpty) return placeholder;
    return CachedNetworkImage(
      imageUrl: imageUrl,
      httpHeaders: context.read<AppServices>().api.authHeadersFor(imageUrl),
      fit: BoxFit.cover,
      fadeInDuration: const Duration(milliseconds: 180),
      placeholder: (_, __) => placeholder,
      errorWidget: (_, __, ___) => placeholder,
    );
  }
}

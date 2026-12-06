import 'package:flutter/material.dart';

import '../../core/utils/format_utils.dart';
import '../../data/models/playback_track.dart';
import '../common/marquee_text.dart';
import 'player_colors.dart';
import 'player_common.dart';

/// 播放队列中的单行曲目：点击播放、更多菜单，并可选开启左滑移除。
///
/// [showWorkTitle] 为 false 时不显示作品名副标题（整条队列都来自同一作品时，
/// 逐行重复的作品名没有信息量）。
/// [enableSwipeRemove] 在竖屏横向 `PageView` 内关闭，避免左滑切回封面页时
/// 被 [Dismissible] 抢占手势。
class PlayerQueueItem extends StatelessWidget {
  const PlayerQueueItem({
    super.key,
    required this.track,
    required this.index,
    required this.active,
    required this.onPlay,
    required this.onRemove,
    required this.onMenu,
    this.showWorkTitle = true,
    this.enableSwipeRemove = true,
  });

  final PlaybackTrack track;
  final int index;
  final bool active;
  final VoidCallback onPlay;
  final VoidCallback onRemove;
  final VoidCallback onMenu;
  final bool showWorkTitle;
  final bool enableSwipeRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    final tile = ListTile(
      key: Key('player-queue-item-$index'),
      onTap: onPlay,
      splashColor: Colors.transparent,
      hoverColor: Colors.transparent,
      focusColor: Colors.transparent,
      contentPadding: const EdgeInsets.only(left: 6, right: 0),
      visualDensity: VisualDensity.compact,
      titleAlignment: showWorkTitle
          ? ListTileTitleAlignment.top
          : ListTileTitleAlignment.center,
      leading: SizedBox(
        width: 24,
        child: Center(
          child: active
              ? Icon(
                  Icons.equalizer_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                )
              : Text(
                  '${index + 1}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.foregroundSubtle,
                  ),
                ),
        ),
      ),
      title: Text(
        track.trackTitle,
        softWrap: true,
        style: theme.textTheme.bodyMedium?.copyWith(
          color: active ? theme.colorScheme.primary : colors.foreground,
          fontWeight: active ? FontWeight.w600 : FontWeight.w400,
          fontSize: 14.5,
          height: 1.3,
        ),
      ),
      subtitle: showWorkTitle
          ? MarqueeText(
              key: Key('player-queue-work-title-$index'),
              text: track.workTitle,
              velocity: 20,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.foregroundSubtle,
                height: 1.3,
              ),
            )
          : null,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            FormatUtils.duration(track.duration),
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.foregroundSubtle,
            ),
          ),
          PlayerNoRippleButton(
            key: Key('player-queue-item-more-$index'),
            tooltip: '更多操作',
            width: 40,
            height: 40,
            onTap: onMenu,
            child: Icon(
              Icons.more_vert_rounded,
              size: 18,
              color: colors.foregroundSoft,
            ),
          ),
        ],
      ),
    );
    if (!enableSwipeRemove) return tile;
    return Dismissible(
      key: ValueKey<String>('queue-dismiss-$index-${track.trackKey}'),
      direction: DismissDirection.endToStart,
      onDismissed: (_) => onRemove(),
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 18),
        decoration: BoxDecoration(
          color: colors.queueDismissBg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          Icons.delete_outline_rounded,
          color: colors.queueDismissIcon,
        ),
      ),
      child: tile,
    );
  }
}

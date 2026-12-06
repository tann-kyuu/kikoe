import 'package:flutter/material.dart';

import '../../data/models/playback_track.dart';
import 'player_colors.dart';
import 'player_queue_item.dart';

/// 播放队列列表（空态 / 标题 / 曲目行）。
///
/// 队列顺序即播放顺序：长按任意曲目行即可上下拖动（提示文案已移除，
/// 功能保留），松手后通过 [onReorder] 把新的索引交给播放控制器。
class PlayerQueueList extends StatelessWidget {
  const PlayerQueueList({
    super.key,
    required this.queue,
    required this.currentIndex,
    required this.onPlay,
    required this.onRemove,
    required this.onMenu,
    required this.onReorder,
    this.showHeader = true,
    this.enableSwipeRemove = true,
  });

  final List<PlaybackTrack> queue;
  final int currentIndex;
  final ValueChanged<int> onPlay;
  final ValueChanged<int> onRemove;
  final ValueChanged<int> onMenu;
  final bool showHeader;
  final bool enableSwipeRemove;

  /// 拖动排序回调，参数语义与 [ReorderableListView.onReorder] 完全一致：
  /// 向下移动时 [newIndex] 是「移除该项之前」的插入位置，调用方
  /// （`PlaybackController.move`）会自行减 1，这里不能提前修正。
  final void Function(int oldIndex, int newIndex) onReorder;

  @override
  Widget build(BuildContext context) {
    final colors = PlayerColors.of(context);
    if (queue.isEmpty) {
      final theme = Theme.of(context);
      return Center(
        child: Text(
          '队列是空的\n从作品详情页添加曲目后会显示在这里',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.foregroundSubtle,
            height: 1.6,
          ),
        ),
      );
    }
    // 整条队列都来自同一作品时，逐行重复作品名没有信息量，直接隐藏副标题。
    final sameWork = queue.every((track) => track.workId == queue.first.workId);
    return ReorderableListView.builder(
      key: const Key('player-queue-list'),
      padding: EdgeInsets.zero,
      // 关闭桌面端默认拖动手柄：统一由整行长按触发拖动，避免手柄与行尾
      // 「更多」按钮重叠，移动端 / 桌面端行为也保持一致。
      buildDefaultDragHandles: false,
      header: showHeader
          ? _QueueSectionLabel(label: '当前播放队列 · ${queue.length} 首')
          : null,
      footer: const SizedBox(height: 8),
      itemCount: queue.length,
      onReorder: onReorder,
      proxyDecorator: _buildDragProxy,
      itemBuilder: (context, index) {
        final track = queue[index];
        // 用实例身份作为 key：拖动 / move 只搬移同一批实例，顺序变化时 key
        // 保持稳定；同一曲目在队列里重复出现时也是不同实例，不会撞 key。
        return ReorderableDelayedDragStartListener(
          key: ObjectKey(track),
          index: index,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PlayerQueueItem(
                track: track,
                index: index,
                active: index == currentIndex,
                showWorkTitle: !sameWork,
                enableSwipeRemove: enableSwipeRemove,
                onPlay: () => onPlay(index),
                onRemove: () => onRemove(index),
                onMenu: () => onMenu(index),
              ),
              if (index != queue.length - 1)
                Divider(height: 1, thickness: 1, color: colors.queueDivider),
            ],
          ),
        );
      },
    );
  }

  /// 拖动中的悬浮行：半透明高亮 + 圆角，随播放页明暗主题自适应。
  static Widget _buildDragProxy(
    Widget child,
    int index,
    Animation<double> animation,
  ) {
    return AnimatedBuilder(
      animation: animation,
      builder: (context, _) {
        final colors = PlayerColors.of(context);
        final t = Curves.easeInOut.transform(animation.value);
        return Material(
          key: const Key('player-queue-drag-proxy'),
          color: Color.lerp(colors.queueDragStart, colors.queueDragEnd, t),
          elevation: 0,
          borderRadius: BorderRadius.circular(12),
          clipBehavior: Clip.antiAlias,
          child: child,
        );
      },
      child: child,
    );
  }
}

class _QueueSectionLabel extends StatelessWidget {
  const _QueueSectionLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = PlayerColors.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(6, 10, 6, 2),
      child: Text(
        label,
        style: theme.textTheme.labelSmall?.copyWith(
          color: colors.foregroundSubtle,
          letterSpacing: 0.3,
        ),
      ),
    );
  }
}

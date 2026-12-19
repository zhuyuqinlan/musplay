import 'playback_item.dart';
import 'player_state.dart';

/// 上次播放队列快照。
class PlaybackQueueSnapshot {
  const PlaybackQueueSnapshot({
    required this.items,
    required this.currentIndex,
    required this.shuffle,
    required this.repeatMode,
  });

  final List<PlaybackItem> items;
  final int currentIndex;
  final bool shuffle;
  final PlaybackRepeatMode repeatMode;
}

/// 播放队列持久化接口（跨平台恢复上次播放列表）。
abstract interface class PlaybackQueueStore {
  /// 同步读取上次保存的队列，首次启动或数据损坏时返回 null。
  PlaybackQueueSnapshot? load();

  /// 保存当前播放队列。
  Future<void> save(PlaybackQueueSnapshot snapshot);

  /// 清空播放队列记录。
  Future<void> clear();
}

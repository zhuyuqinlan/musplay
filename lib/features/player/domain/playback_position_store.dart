/// 播放进度记忆接口（用于断点恢复）。
abstract interface class PlaybackPositionStore {
  Future<Duration?> load(String itemId);

  Future<void> save(String itemId, Duration position);

  Future<void> clear(String itemId);
}

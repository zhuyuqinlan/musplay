import 'playback_item.dart';

/// 循环模式。
enum PlaybackRepeatMode { off, all, one }

/// 播放器对外状态。
enum PlayerStatus {
  idle,
  loading,
  buffering,
  playing,
  paused,
  completed,
  error,
}

/// 播放器 UI 状态快照。
class PlayerState {
  const PlayerState({
    this.queue = const [],
    this.currentIndex = -1,
    this.currentItem,
    this.status = PlayerStatus.idle,
    this.isPlaying = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffered = Duration.zero,
    this.volume = 1.0,
    this.speed = 1.0,
    this.shuffle = false,
    this.repeatMode = PlaybackRepeatMode.off,
    this.errorMessage,
  });

  final List<PlaybackItem> queue;
  final int currentIndex;
  final PlaybackItem? currentItem;
  final PlayerStatus status;
  final bool isPlaying;
  final Duration position;
  final Duration duration;
  final Duration buffered;
  final double volume;
  final double speed;
  final bool shuffle;
  final PlaybackRepeatMode repeatMode;
  final String? errorMessage;

  bool get hasItem => currentItem != null;
  bool get canSkip => queue.length > 1;
  bool get isBuffering =>
      status == PlayerStatus.buffering || status == PlayerStatus.loading;
  bool get hasError => status == PlayerStatus.error;
}

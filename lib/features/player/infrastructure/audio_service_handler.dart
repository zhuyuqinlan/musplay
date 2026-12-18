import 'dart:async';

import 'package:audio_service/audio_service.dart';

import '../application/playback_coordinator.dart';
import '../domain/playback_item.dart';
import '../domain/player_state.dart';

/// audio_service 处理器：把系统媒体控制（Android 通知栏 / 锁屏、Linux MPRIS、
/// Windows SMTC）与 [PlaybackCoordinator] 连接起来。
class MusplayAudioHandler extends BaseAudioHandler {
  MusplayAudioHandler(this._coordinator) {
    _subscription = _coordinator.stateStream.listen(_publish);
    _publish(_coordinator.state);
  }

  final PlaybackCoordinator _coordinator;
  StreamSubscription<PlayerState>? _subscription;

  @override
  Future<void> play() => _coordinator.play();

  @override
  Future<void> pause() => _coordinator.pause();

  @override
  Future<void> stop() => _coordinator.stop();

  @override
  Future<void> seek(Duration position) => _coordinator.seek(position);

  @override
  Future<void> skipToNext() => _coordinator.next();

  @override
  Future<void> skipToPrevious() => _coordinator.previous();

  @override
  Future<void> skipToQueueItem(int index) => _coordinator.playAt(index);

  @override
  Future<void> removeQueueItemAt(int index) => _coordinator.removeAt(index);

  @override
  Future<void> setSpeed(double speed) => _coordinator.setSpeed(speed);

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    _coordinator.setRepeatMode(switch (repeatMode) {
      AudioServiceRepeatMode.none => PlaybackRepeatMode.off,
      AudioServiceRepeatMode.one => PlaybackRepeatMode.one,
      AudioServiceRepeatMode.all => PlaybackRepeatMode.all,
      AudioServiceRepeatMode.group => PlaybackRepeatMode.all,
    });
  }

  @override
  Future<void> setShuffleMode(AudioServiceShuffleMode shuffleMode) async {
    _coordinator.setShuffle(shuffleMode != AudioServiceShuffleMode.none);
  }

  void _publish(PlayerState state) {
    final items = [for (final item in state.queue) _toMediaItem(item)];
    queue.add(items);
    final current = state.currentItem;
    mediaItem.add(current == null ? null : _toMediaItem(current));

    final controls = <MediaControl>[
      if (state.canSkip) MediaControl.skipToPrevious,
      state.isPlaying ? MediaControl.pause : MediaControl.play,
      if (state.canSkip) MediaControl.skipToNext,
      MediaControl.stop,
    ];
    final compactIndices = <int>[
      0,
      if (controls.length > 1) 1,
      if (controls.length > 2) 2,
    ];

    playbackState.add(
      PlaybackState(
        controls: controls,
        systemActions: const {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
        },
        androidCompactActionIndices: compactIndices,
        processingState: switch (state.status) {
          PlayerStatus.idle => AudioProcessingState.idle,
          PlayerStatus.loading => AudioProcessingState.loading,
          PlayerStatus.buffering => AudioProcessingState.buffering,
          PlayerStatus.playing ||
          PlayerStatus.paused => AudioProcessingState.ready,
          PlayerStatus.completed => AudioProcessingState.completed,
          PlayerStatus.error => AudioProcessingState.error,
        },
        playing: state.isPlaying,
        updatePosition: state.position,
        bufferedPosition: state.buffered,
        speed: state.speed,
        queueIndex: state.currentIndex >= 0 ? state.currentIndex : null,
        repeatMode: switch (state.repeatMode) {
          PlaybackRepeatMode.off => AudioServiceRepeatMode.none,
          PlaybackRepeatMode.one => AudioServiceRepeatMode.one,
          PlaybackRepeatMode.all => AudioServiceRepeatMode.all,
        },
        shuffleMode: state.shuffle
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
        errorMessage: state.errorMessage,
      ),
    );
  }

  MediaItem _toMediaItem(PlaybackItem item) {
    return MediaItem(
      id: item.id,
      title: item.title,
      artist: item.author.isEmpty ? '未知 UP 主' : item.author,
      album: item.qualityLabel,
      duration: item.duration,
      artUri: item.coverUrl.isEmpty ? null : Uri.tryParse(item.coverUrl),
      extras: {'bvid': item.bvid, 'aid': item.aid, 'cid': item.cid},
    );
  }

  Future<void> dispose() async {
    await _subscription?.cancel();
  }
}

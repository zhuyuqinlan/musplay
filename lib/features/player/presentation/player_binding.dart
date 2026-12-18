import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../data/models/audio_stream.dart';
import '../application/playback_coordinator.dart';
import '../application/player_providers.dart';
import '../domain/player_state.dart';
import 'widgets/player_controls.dart';

/// 播放器界面与 [PlaybackCoordinator] 之间的绑定。
///
/// Widget 只读取这里的快照并调用回调，不直接接触控制器；
/// 循环枚举的映射（[PlaybackRepeatMode] ↔ [PlayerRepeatMode]）也只在这里出现一次。
class PlayerBinding {
  const PlayerBinding({required this.state, required this.coordinator});

  final PlayerState state;
  final PlaybackCoordinator coordinator;

  bool get hasTrack => state.currentItem != null;
  bool get hasError => state.hasError;

  PlayerRepeatMode get repeatMode => switch (state.repeatMode) {
    PlaybackRepeatMode.off => PlayerRepeatMode.off,
    PlaybackRepeatMode.all => PlayerRepeatMode.all,
    PlaybackRepeatMode.one => PlayerRepeatMode.one,
  };

  PlaybackRepeatMode get _nextRepeatMode => switch (state.repeatMode) {
    PlaybackRepeatMode.off => PlaybackRepeatMode.all,
    PlaybackRepeatMode.all => PlaybackRepeatMode.one,
    PlaybackRepeatMode.one => PlaybackRepeatMode.off,
  };

  VoidCallback? get onTogglePlay =>
      hasTrack ? coordinator.togglePlayPause : null;
  VoidCallback? get onPrevious => hasTrack ? coordinator.previous : null;
  VoidCallback? get onNext => hasTrack ? coordinator.next : null;
  VoidCallback? get onRetry => hasError ? coordinator.retry : null;
  VoidCallback? get onToggleShuffle => hasTrack ? toggleShuffle : null;
  VoidCallback? get onCycleRepeat => hasTrack ? cycleRepeat : null;
  ValueChanged<PlayerPlaybackMode>? get onPlaybackModeChanged =>
      hasTrack ? setPlaybackMode : null;

  void seek(Duration position) => coordinator.seek(position);
  void setVolume(double volume) => coordinator.setVolume(volume);
  void setSpeed(double speed) => coordinator.setSpeed(speed);
  void toggleShuffle() => coordinator.setShuffle(!state.shuffle);
  void cycleRepeat() => coordinator.setRepeatMode(_nextRepeatMode);

  /// 设置三态播放顺序（随机 / 列表循环 / 单曲循环 / 顺序播放）。
  void setPlaybackMode(PlayerPlaybackMode mode) {
    switch (mode) {
      case PlayerPlaybackMode.sequential:
        coordinator.setShuffle(false);
        coordinator.setRepeatMode(PlaybackRepeatMode.off);
      case PlayerPlaybackMode.shuffle:
        coordinator.setShuffle(true);
        coordinator.setRepeatMode(PlaybackRepeatMode.off);
      case PlayerPlaybackMode.repeatAll:
        coordinator.setShuffle(false);
        coordinator.setRepeatMode(PlaybackRepeatMode.all);
      case PlayerPlaybackMode.repeatOne:
        coordinator.setShuffle(false);
        coordinator.setRepeatMode(PlaybackRepeatMode.one);
    }
  }
  void playAt(int index) => coordinator.playAt(index);
  void removeAt(int index) => coordinator.removeAt(index);
  void clearQueue() => coordinator.clearQueue();
  void setPreferredStream(AudioStream stream) =>
      coordinator.setPreferredStream(stream);

  /// 没有独立静音状态：音量为 0 时视为静音，点击恢复为 1。
  void toggleMute() => coordinator.setVolume(state.volume <= 0 ? 1 : 0);
}

/// 从 [WidgetRef] 读取当前播放状态与控制器的绑定。
///
/// 流尚未发出首帧时回退到控制器的同步快照，避免首帧闪烁为空闲态。
PlayerBinding watchPlayerBinding(WidgetRef ref) {
  final asyncState = ref.watch(playerStateProvider);
  final coordinator = ref.read(playbackCoordinatorProvider);
  final state = asyncState.value ?? coordinator.state;
  return PlayerBinding(state: state, coordinator: coordinator);
}

/// 音频引擎处理状态。
enum AudioEngineStatus { idle, loading, buffering, ready, completed, error }

/// 音频引擎对外暴露的统一状态快照。
class AudioEngineState {
  const AudioEngineState({
    this.status = AudioEngineStatus.idle,
    this.playing = false,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.buffered = Duration.zero,
    this.volume = 1.0,
    this.speed = 1.0,
    this.errorMessage,
  });

  final AudioEngineStatus status;
  final bool playing;
  final Duration position;
  final Duration duration;
  final Duration buffered;
  final double volume;
  final double speed;
  final String? errorMessage;

  bool get isPlaying =>
      playing &&
      (status == AudioEngineStatus.ready ||
          status == AudioEngineStatus.buffering ||
          status == AudioEngineStatus.loading);

  AudioEngineState copyWith({
    AudioEngineStatus? status,
    bool? playing,
    Duration? position,
    Duration? duration,
    Duration? buffered,
    double? volume,
    double? speed,
    String? errorMessage,
  }) {
    return AudioEngineState(
      status: status ?? this.status,
      playing: playing ?? this.playing,
      position: position ?? this.position,
      duration: duration ?? this.duration,
      buffered: buffered ?? this.buffered,
      volume: volume ?? this.volume,
      speed: speed ?? this.speed,
      errorMessage: errorMessage ?? this.errorMessage,
    );
  }
}

/// 播放引擎统一接口：Android 使用 just_audio（ExoPlayer），桌面端经
/// just_audio_media_kit 使用 media_kit / libmpv。
abstract interface class AudioEngine {
  AudioEngineState get state;

  Stream<AudioEngineState> get stateStream;

  Future<void> load(String url, {Map<String, String> headers = const {}});

  Future<void> play();

  Future<void> pause();

  Future<void> seek(Duration position);

  Future<void> setVolume(double volume);

  Future<void> setSpeed(double speed);

  Future<void> stop();

  Future<void> dispose();
}

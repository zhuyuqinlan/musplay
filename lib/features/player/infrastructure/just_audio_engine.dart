import 'dart:async';

import 'package:just_audio/just_audio.dart';

import '../domain/audio_engine.dart';

/// 基于 just_audio 的播放引擎实现。
///
/// Android 使用 ExoPlayer；Linux / Windows 通过 just_audio_media_kit 使用
/// media_kit（libmpv）。队列、循环与随机由 [PlaybackCoordinator] 控制。
class JustAudioEngine implements AudioEngine {
  JustAudioEngine({AudioPlayer? player}) : _player = player ?? AudioPlayer() {
    _subscriptions.addAll([
      _player.playbackEventStream.listen(_onPlaybackEvent, onError: _onError),
      _player.positionStream.listen((position) {
        _position = position;
        _publish();
      }),
      _player.durationStream.listen((duration) {
        if (duration != null) _duration = duration;
        _publish();
      }),
      _player.bufferedPositionStream.listen((buffered) {
        _buffered = buffered;
        _publish();
      }),
      _player.volumeStream.listen((volume) {
        _volume = volume;
        _publish();
      }),
      _player.speedStream.listen((speed) {
        _speed = speed;
        _publish();
      }),
      _player.errorStream.listen(_onError),
    ]);
  }

  final AudioPlayer _player;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final StreamController<AudioEngineState> _stateController =
      StreamController<AudioEngineState>.broadcast();

  AudioEngineState _state = const AudioEngineState();
  AudioEngineStatus _status = AudioEngineStatus.idle;
  bool _playing = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  Duration _buffered = Duration.zero;
  double _volume = 1.0;
  double _speed = 1.0;
  String? _errorMessage;
  bool _hasError = false;
  bool _disposed = false;

  @override
  AudioEngineState get state => _state;

  @override
  Stream<AudioEngineState> get stateStream => _stateController.stream;

  AudioEngineState _snapshot() => AudioEngineState(
    status: _status,
    playing: _playing,
    position: _position,
    duration: _duration,
    buffered: _buffered,
    volume: _volume,
    speed: _speed,
    errorMessage: _errorMessage,
  );

  void _publish() {
    _state = _snapshot();
    if (!_disposed && !_stateController.isClosed) {
      _stateController.add(_state);
    }
  }

  void _onPlaybackEvent(PlaybackEvent event) {
    if (_disposed) return;
    if (_hasError && event.processingState == ProcessingState.idle) {
      return;
    }
    _status = switch (event.processingState) {
      ProcessingState.idle => AudioEngineStatus.idle,
      ProcessingState.loading => AudioEngineStatus.loading,
      ProcessingState.buffering => AudioEngineStatus.buffering,
      ProcessingState.ready => AudioEngineStatus.ready,
      ProcessingState.completed => AudioEngineStatus.completed,
    };
    _playing = _player.playing;
    _position = event.updatePosition;
    _buffered = event.bufferedPosition;
    if (event.duration != null) _duration = event.duration!;
    _publish();
  }

  void _onError(Object error, [StackTrace? stackTrace]) {
    if (_disposed) return;
    _hasError = true;
    _status = AudioEngineStatus.error;
    _playing = false;
    _errorMessage = error is PlayerException
        ? (error.message ?? '播放失败')
        : '播放失败';
    _publish();
  }

  @override
  Future<void> load(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    _hasError = false;
    _errorMessage = null;
    _status = AudioEngineStatus.loading;
    _playing = false;
    _position = Duration.zero;
    _buffered = Duration.zero;
    _duration = Duration.zero;
    _publish();
    try {
      final duration = await _player.setUrl(
        url,
        headers: headers.isEmpty ? null : headers,
      );
      _duration = duration ?? Duration.zero;
      _publish();
    } catch (error) {
      _onError(error);
      rethrow;
    }
  }

  @override
  Future<void> play() async {
    if (_disposed) return;
    _playing = true;
    _publish();
    try {
      final future = _player.play();
      unawaited(
        future.catchError((Object error, StackTrace stackTrace) {
          _onError(error);
        }),
      );
    } catch (error) {
      _onError(error);
      rethrow;
    }
  }

  @override
  Future<void> pause() async {
    await _player.pause();
    _playing = false;
    _publish();
  }

  @override
  Future<void> seek(Duration position) async {
    await _player.seek(position);
    _position = position;
    _publish();
  }

  @override
  Future<void> setVolume(double volume) async {
    await _player.setVolume(volume);
    _volume = volume;
    _publish();
  }

  @override
  Future<void> setSpeed(double speed) async {
    await _player.setSpeed(speed);
    _speed = speed;
    _publish();
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    _hasError = false;
    _errorMessage = null;
    _status = AudioEngineStatus.idle;
    _playing = false;
    _position = Duration.zero;
    _buffered = Duration.zero;
    _publish();
  }

  @override
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    for (final subscription in _subscriptions) {
      await subscription.cancel();
    }
    await _player.dispose();
    await _stateController.close();
  }
}

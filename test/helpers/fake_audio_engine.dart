import 'dart:async';

import 'package:musplay/features/player/domain/audio_engine.dart';

/// 测试用音频引擎：记录调用并通过 [emit] 模拟引擎状态变化。
class FakeAudioEngine implements AudioEngine {
  FakeAudioEngine({
    Set<String>? failingUrls,
    this.loadedDuration = const Duration(seconds: 200),
  }) : failingUrls = failingUrls ?? {};

  final Set<String> failingUrls;
  final Duration loadedDuration;

  final List<String> loadedUrls = [];
  final List<Map<String, String>> loadedHeaders = [];
  final List<Duration> seeks = [];
  final List<double> volumes = [];
  final List<double> speeds = [];
  int playCalls = 0;
  int pauseCalls = 0;
  int stopCalls = 0;

  final StreamController<AudioEngineState> _controller =
      StreamController<AudioEngineState>.broadcast();
  AudioEngineState _state = const AudioEngineState();

  @override
  AudioEngineState get state => _state;

  @override
  Stream<AudioEngineState> get stateStream => _controller.stream;

  void emit(AudioEngineState state) {
    _state = state;
    _controller.add(state);
  }

  @override
  Future<void> load(
    String url, {
    Map<String, String> headers = const {},
  }) async {
    loadedUrls.add(url);
    loadedHeaders.add(Map<String, String>.from(headers));
    if (failingUrls.contains(url)) {
      final errorState = AudioEngineState(
        status: AudioEngineStatus.error,
        playing: false,
        volume: _state.volume,
        speed: _state.speed,
        errorMessage: 'load failed',
      );
      emit(errorState);
      throw StateError('load failed: $url');
    }
    emit(
      AudioEngineState(
        status: AudioEngineStatus.ready,
        playing: false,
        duration: loadedDuration,
        volume: _state.volume,
        speed: _state.speed,
      ),
    );
  }

  @override
  Future<void> play() async {
    playCalls++;
    emit(
      _state.copyWith(
        status: AudioEngineStatus.ready,
        playing: true,
        errorMessage: null,
      ),
    );
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
    emit(_state.copyWith(playing: false));
  }

  @override
  Future<void> seek(Duration position) async {
    seeks.add(position);
    emit(_state.copyWith(position: position));
  }

  @override
  Future<void> setVolume(double volume) async {
    volumes.add(volume);
    emit(_state.copyWith(volume: volume));
  }

  @override
  Future<void> setSpeed(double speed) async {
    speeds.add(speed);
    emit(_state.copyWith(speed: speed));
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    emit(AudioEngineState(volume: _state.volume, speed: _state.speed));
  }

  @override
  Future<void> dispose() async {
    await _controller.close();
  }
}

import 'package:musplay/data/models/audio_stream.dart';
import 'package:musplay/features/player/application/playback_coordinator.dart';

import 'fake_audio_engine.dart';

AudioStream testAudioStream({String baseUrl = 'https://cdn.example/test.m4s'}) {
  return AudioStream(
    id: 30280,
    qualityLabel: '192K',
    codecs: 'mp4a.40.2',
    mimeType: 'audio/mp4',
    bandwidth: 190000,
    baseUrl: baseUrl,
    backupUrls: const [],
    source: AudioSource.dash,
    headers: const {
      'Referer': 'https://www.bilibili.com/',
      'User-Agent': 'test',
    },
  );
}

PlaybackCoordinator createTestPlaybackCoordinator({FakeAudioEngine? engine}) {
  final fakeEngine = engine ?? FakeAudioEngine();
  return PlaybackCoordinator(
    engine: fakeEngine,
    resolveStream: (item, {forceRefresh = false}) async => testAudioStream(),
    retryDelay: Duration.zero,
  );
}

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/data/models/audio_stream.dart';
import 'package:musplay/features/player/application/playback_coordinator.dart';
import 'package:musplay/features/player/domain/playback_item.dart';
import 'package:musplay/features/player/domain/player_state.dart';
import 'package:musplay/features/player/infrastructure/audio_service_handler.dart';

import '../../helpers/fake_audio_engine.dart';

AudioStream _stream() => const AudioStream(
  id: 30280,
  qualityLabel: '192K',
  codecs: 'mp4a.40.2',
  mimeType: 'audio/mp4',
  bandwidth: 190000,
  baseUrl: 'https://cdn.example/a.m4s',
  backupUrls: [],
  source: AudioSource.dash,
  headers: {'Referer': 'https://www.bilibili.com/', 'User-Agent': 'test'},
);

PlaybackItem _item(String id, String title) => PlaybackItem(
  id: id,
  title: title,
  author: 'UP 主',
  coverUrl: 'https://i0.hdslb.com/cover.jpg',
  bvid: 'BV$id',
  aid: 1,
  cid: 100,
  duration: const Duration(seconds: 200),
);

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  test('AudioHandler 同步媒体信息、队列与系统控制回调', () async {
    final engine = FakeAudioEngine();
    final coordinator = PlaybackCoordinator(
      engine: engine,
      resolveStream: (item, {forceRefresh = false}) async => _stream(),
    );
    final handler = MusplayAudioHandler(coordinator);
    addTearDown(() async {
      await handler.dispose();
      await coordinator.dispose();
    });

    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );

    await coordinator.playQueue([_item('1', '第一首'), _item('2', '第二首')]);
    await _flush();

    expect(handler.mediaItem.value?.title, '第一首');
    expect(handler.mediaItem.value?.artist, 'UP 主');
    expect(
      handler.mediaItem.value?.artUri,
      Uri.parse('https://i0.hdslb.com/cover.jpg'),
    );
    expect(handler.queue.value.map((e) => e.title).toList(), ['第一首', '第二首']);
    expect(handler.playbackState.value.playing, isTrue);
    expect(handler.playbackState.value.controls, contains(MediaControl.pause));
    expect(handler.playbackState.value.queueIndex, 0);

    await handler.pause();
    await _flush();
    expect(engine.pauseCalls, 1);
    expect(handler.playbackState.value.playing, isFalse);

    await handler.play();
    await _flush();
    expect(engine.playCalls, greaterThanOrEqualTo(2));

    await handler.seek(const Duration(seconds: 12));
    expect(engine.seeks.last, const Duration(seconds: 12));

    await handler.skipToNext();
    await _flush();
    expect(handler.mediaItem.value?.title, '第二首');

    await handler.setRepeatMode(AudioServiceRepeatMode.all);
    await handler.setShuffleMode(AudioServiceShuffleMode.all);
    expect(coordinator.state.repeatMode, PlaybackRepeatMode.all);
    expect(coordinator.state.shuffle, isTrue);

    await handler.setSpeed(1.25);
    expect(engine.speeds.last, 1.25);

    await coordinator.clearQueue();
    await _flush();
    expect(handler.mediaItem.value, isNull);
    expect(handler.queue.value, isEmpty);
  });
}

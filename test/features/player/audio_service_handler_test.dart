import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/data/models/audio_stream.dart';
import 'package:musplay/features/player/application/playback_coordinator.dart';
import 'package:musplay/features/player/domain/audio_engine.dart';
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

PlaybackItem _item(String id, String title, {int? favoriteFolderId}) =>
    PlaybackItem(
      id: id,
      title: title,
      author: 'UP 主',
      coverUrl: 'https://i0.hdslb.com/cover.jpg',
      bvid: 'BV$id',
      aid: 1,
      cid: 100,
      duration: const Duration(seconds: 200),
      favoriteFolderId: favoriteFolderId,
    );

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

MusplayAudioHandler _handler(
  PlaybackCoordinator coordinator, {
  ArtworkFetcher? fetchArtwork,
  TempDirectoryProvider? tempDirectoryProvider,
}) => MusplayAudioHandler(
  coordinator,
  fetchArtwork: fetchArtwork ?? (_, _) async => null,
  tempDirectoryProvider:
      tempDirectoryProvider ?? () async => Directory.systemTemp,
);

void main() {
  test('AudioHandler 同步媒体信息、队列与系统控制回调', () async {
    final engine = FakeAudioEngine();
    final coordinator = PlaybackCoordinator(
      engine: engine,
      resolveStream: (item, {forceRefresh = false}) async => _stream(),
    );
    final handler = _handler(coordinator);
    addTearDown(() async {
      await handler.dispose();
      await coordinator.dispose();
    });

    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );

    await coordinator.playQueue([
      _item('1', '第一首', favoriteFolderId: 100),
      _item('2', '第二首', favoriteFolderId: 100),
    ]);
    await _flush();

    expect(handler.mediaItem.value?.title, '第一首');
    expect(handler.mediaItem.value?.artist, 'UP 主');
    expect(handler.mediaItem.value?.displayTitle, '第一首');
    expect(handler.mediaItem.value?.displaySubtitle, 'UP 主');
    expect(
      handler.mediaItem.value?.artUri,
      Uri.parse('https://i0.hdslb.com/cover.jpg'),
    );
    expect(
      handler.mediaItem.value?.artHeaders?['Referer'],
      'https://www.bilibili.com/',
    );
    expect(handler.queue.value.map((e) => e.title).toList(), ['第一首', '第二首']);
    expect(handler.playbackState.value.playing, isTrue);
    expect(handler.playbackState.value.controls, [
      MediaControl.skipToPrevious,
      MediaControl.pause,
      MediaControl.skipToNext,
    ]);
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

  test('非收藏夹曲目使用临时缩略图并在结束后清理', () async {
    final directory = Directory.systemTemp.createTempSync('musplay-art-');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final engine = FakeAudioEngine();
    final coordinator = PlaybackCoordinator(
      engine: engine,
      resolveStream: (item, {forceRefresh = false}) async => _stream(),
    );
    Uri? requestedUri;
    Map<String, String>? requestedHeaders;
    final handler = _handler(
      coordinator,
      fetchArtwork: (uri, headers) async {
        requestedUri = uri;
        requestedHeaders = headers;
        return [1, 2, 3];
      },
      tempDirectoryProvider: () async => directory,
    );

    await coordinator.playQueue([_item('search', '搜索结果')]);
    await _flush();
    expect(handler.queue.value.single.artUri, isNull);
    expect(handler.queue.value.single.artHeaders, isNull);
    for (var i = 0; i < 100; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
      if (handler.mediaItem.value?.artUri?.scheme == 'file') break;
    }

    expect(requestedUri, Uri.parse('https://i0.hdslb.com/cover.jpg'));
    expect(requestedHeaders?['Referer'], 'https://www.bilibili.com/');
    final artUri = handler.mediaItem.value?.artUri;
    expect(artUri?.scheme, 'file');
    expect(handler.mediaItem.value?.artHeaders, isNull);
    final artFile = File(artUri!.toFilePath());
    expect(artFile.existsSync(), isTrue);
    expect(artFile.readAsBytesSync(), [1, 2, 3]);

    await handler.dispose();
    await coordinator.dispose();
    expect(artFile.existsSync(), isFalse);
  });

  test('播放位置更新由系统外推，不重复发布通知状态', () async {
    final engine = FakeAudioEngine();
    final coordinator = PlaybackCoordinator(
      engine: engine,
      resolveStream: (item, {forceRefresh = false}) async => _stream(),
    );
    final handler = _handler(coordinator);
    addTearDown(() async {
      await handler.dispose();
      await coordinator.dispose();
    });

    await coordinator.playQueue([
      _item('1', '第一首'),
      _item('2', '第二首'),
    ]);
    await _flush();

    final mediaEvents = <MediaItem?>[];
    final queueEvents = <List<MediaItem>>[];
    final stateEvents = <PlaybackState>[];
    final mediaSub = handler.mediaItem.listen(mediaEvents.add);
    final queueSub = handler.queue.listen(queueEvents.add);
    final stateSub = handler.playbackState.listen(stateEvents.add);
    addTearDown(() async {
      await mediaSub.cancel();
      await queueSub.cancel();
      await stateSub.cancel();
    });
    await _flush();
    mediaEvents.clear();
    queueEvents.clear();
    stateEvents.clear();

    // 正常进度回调：系统可按 updateTime 外推，不应重新发布媒体项 / 队列 / 状态。
    engine.emit(
      const AudioEngineState(
        status: AudioEngineStatus.ready,
        playing: true,
        position: Duration(milliseconds: 100),
        duration: Duration(seconds: 200),
      ),
    );
    await _flush();
    expect(mediaEvents, isEmpty);
    expect(queueEvents, isEmpty);
    expect(stateEvents, isEmpty);

    // seek 属于明显跳变，需要同步给系统媒体控制。
    await coordinator.seek(const Duration(seconds: 42));
    await _flush();
    expect(mediaEvents, isEmpty);
    expect(queueEvents, isEmpty);
    expect(stateEvents, hasLength(1));
    expect(stateEvents.single.updatePosition, const Duration(seconds: 42));
  });

  test('本地缓存封面优先作为通知封面且不需要网络请求头', () async {
    final directory = Directory.systemTemp.createTempSync('musplay-art-');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final cover = File('${directory.path}/cover.png')..writeAsBytesSync([1, 2]);
    final engine = FakeAudioEngine();
    final coordinator = PlaybackCoordinator(
      engine: engine,
      resolveStream: (item, {forceRefresh = false}) async => _stream(),
    );
    final handler = _handler(coordinator);
    addTearDown(() async {
      await handler.dispose();
      await coordinator.dispose();
    });

    final item = PlaybackItem(
      id: 'local-cover',
      title: '本地封面曲目',
      author: '',
      coverUrl: 'https://i0.hdslb.com/remote.jpg',
      coverPath: cover.path,
      bvid: 'BV1',
      aid: 1,
      cid: 100,
      duration: const Duration(seconds: 200),
    );
    await coordinator.playQueue([item]);
    await _flush();

    expect(handler.mediaItem.value?.artUri, Uri.file(cover.path));
    expect(handler.mediaItem.value?.artHeaders, isNull);
    expect(handler.mediaItem.value?.displaySubtitle, '未知 UP 主');
  });
}

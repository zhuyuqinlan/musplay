import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/data/models/audio_stream.dart';
import 'package:musplay/features/player/application/playback_coordinator.dart';
import 'package:musplay/features/player/domain/playback_item.dart';
import 'package:musplay/features/player/domain/playback_position_store.dart';
import 'package:musplay/features/player/domain/playback_queue_store.dart';
import 'package:musplay/features/player/domain/player_state.dart';
import 'package:musplay/features/player/infrastructure/shared_preferences_queue_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_audio_engine.dart';
import '../../helpers/test_playback.dart';

PlaybackItem _item(String id) {
  return PlaybackItem(
    id: id,
    title: '歌曲 $id',
    author: 'UP 主',
    coverUrl: 'https://i0.hdslb.com/cover-$id.jpg',
    coverPath: '/tmp/cover-$id.jpg',
    bvid: 'BV$id',
    aid: 100 + id.hashCode,
    cid: 200,
    duration: const Duration(seconds: 200),
    preferredStreamId: 30280,
    preferredSource: AudioSource.dash,
    preferredQualityLabel: '192K',
    favoriteFolderId: 42,
  );
}

class _MemoryPositionStore implements PlaybackPositionStore {
  final Map<String, Duration> values = {};

  @override
  Future<Duration?> load(String itemId) async => values[itemId];

  @override
  Future<void> save(String itemId, Duration position) async {
    values[itemId] = position;
  }

  @override
  Future<void> clear(String itemId) async {
    values.remove(itemId);
  }
}

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SharedPreferences 队列存储完整往返并支持清空', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final store = SharedPreferencesPlaybackQueueStore(preferences);

    expect(store.load(), isNull);

    final snapshot = PlaybackQueueSnapshot(
      items: [_item('1'), _item('2')],
      currentIndex: 1,
      shuffle: true,
      repeatMode: PlaybackRepeatMode.all,
    );
    await store.save(snapshot);

    final loaded = store.load();
    expect(loaded, isNotNull);
    expect(loaded!.items.map((item) => item.id).toList(), ['1', '2']);
    expect(loaded.currentIndex, 1);
    expect(loaded.shuffle, isTrue);
    expect(loaded.repeatMode, PlaybackRepeatMode.all);
    final second = loaded.items[1];
    expect(second.title, '歌曲 2');
    expect(second.coverPath, '/tmp/cover-2.jpg');
    expect(second.preferredSource, AudioSource.dash);
    expect(second.preferredQualityLabel, '192K');
    expect(second.favoriteFolderId, 42);

    await store.clear();
    expect(store.load(), isNull);
  });

  test('重启后恢复上次播放列表且不自动播放', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final queueStore = SharedPreferencesPlaybackQueueStore(preferences);
    final positionStore = _MemoryPositionStore();
    final firstEngine = FakeAudioEngine();
    final first = PlaybackCoordinator(
      engine: firstEngine,
      queueStore: queueStore,
      positionStore: positionStore,
      resolveStream: (item, {forceRefresh = false}) async => testAudioStream(),
      retryDelay: Duration.zero,
    );

    await first.playQueue([_item('1'), _item('3'), _item('2')]);
    await _flush();
    await first.next();
    await _flush();
    first.setRepeatMode(PlaybackRepeatMode.all);
    first.setShuffle(true);
    positionStore.values['3'] = const Duration(seconds: 55);
    await first.dispose();

    final secondEngine = FakeAudioEngine();
    final second = PlaybackCoordinator(
      engine: secondEngine,
      queueStore: queueStore,
      positionStore: positionStore,
      resolveStream: (item, {forceRefresh = false}) async => testAudioStream(),
      retryDelay: Duration.zero,
    );
    addTearDown(second.dispose);

    expect(second.state.queue.map((item) => item.id).toList(), ['1', '3', '2']);
    expect(second.state.currentIndex, 1);
    expect(second.state.currentItem?.id, '3');
    expect(second.state.repeatMode, PlaybackRepeatMode.all);
    expect(second.state.shuffle, isTrue);
    expect(second.state.status, PlayerStatus.idle);
    expect(secondEngine.loadedUrls, isEmpty);
    expect(secondEngine.playCalls, 0);

    await second.play();
    await _flush();
    expect(secondEngine.loadedUrls, hasLength(1));
    expect(secondEngine.seeks.last, const Duration(seconds: 55));
    expect(second.state.status, PlayerStatus.playing);

    await second.clearQueue();
    expect(queueStore.load(), isNull);
  });
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/data/models/audio_stream.dart';
import 'package:musplay/data/models/local_library.dart';
import 'package:musplay/features/playlist/application/local_library_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

StoredTrack _track(String id, {String title = '曲目', String? localPath}) {
  return StoredTrack(
    id: id,
    title: title,
    author: 'UP 主',
    coverUrl: '',
    bvid: 'BV1xx411c7mD',
    aid: 1,
    cid: 2,
    durationMs: 200000,
    preferredStreamId: 30280,
    preferredSource: AudioSource.dash,
    preferredQualityLabel: '192K',
    localPath: localPath,
  );
}

void main() {
  test('本地歌单、收藏、最近播放与本地音乐持久化', () async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
    );
    addTearDown(container.dispose);

    final controller = container.read(localLibraryControllerProvider.notifier);
    final first = await controller.createPlaylist('通勤路上');
    final second = await controller.createPlaylist('  ');
    expect(second.name, '新建歌单');
    expect(container.read(localLibraryControllerProvider).playlists, hasLength(2));

    expect(await controller.addToPlaylist(first.id, _track('a')), isTrue);
    expect(await controller.addToPlaylist(first.id, _track('a')), isFalse);
    expect(await controller.addToPlaylist(first.id, _track('b')), isTrue);
    await controller.renamePlaylist(first.id, '夜间通勤');
    await controller.removeFromPlaylist(first.id, 'b');

    expect(await controller.toggleFavorite(_track('a')), isTrue);
    expect(await controller.toggleFavorite(_track('b')), isTrue);
    expect(await controller.toggleFavorite(_track('a')), isFalse);

    await controller.recordRecent(_track('x'));
    await controller.recordRecent(_track('y'));
    await controller.recordRecent(_track('x'));
    final recent = container.read(localLibraryControllerProvider).recent;
    expect(recent.map((e) => e.track.id), ['x', 'y']);

    await controller.addLocalTrack(_track('local-1', localPath: '/tmp/a.mp3'));
    await controller.removeLocalTrack('local-1');
    expect(container.read(localLibraryControllerProvider).localTracks, isEmpty);
    await controller.addLocalTrack(_track('local-2', localPath: '/tmp/b.mp3'));

    // 新建容器从同一 SharedPreferences 恢复，验证持久化。
    final reloaded = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(preferences)],
    );
    addTearDown(reloaded.dispose);
    final state = reloaded.read(localLibraryControllerProvider);
    final playlist = state.playlists.firstWhere((p) => p.name == '夜间通勤');
    expect(playlist.tracks.map((e) => e.id), ['a']);
    expect(state.favorites.map((e) => e.id), ['b']);
    expect(state.recent.map((e) => e.track.id), ['x', 'y']);
    expect(state.localTracks.single.localPath, '/tmp/b.mp3');
    expect(state.isFavorite('b'), isTrue);
  });
}

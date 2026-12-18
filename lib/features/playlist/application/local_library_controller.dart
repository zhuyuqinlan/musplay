import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/preferences.dart';
import '../../../data/models/local_library.dart';
import '../../../data/repositories/local_library_repository.dart';

/// 本地曲库仓库 Provider。
final localLibraryRepositoryProvider = Provider<LocalLibraryRepository>(
  (ref) => LocalLibraryRepository(ref.watch(libraryStoreProvider)),
);

/// 本地曲库状态：歌单、本地收藏、最近播放、本地音乐。
class LocalLibraryState {
  const LocalLibraryState({
    this.playlists = const [],
    this.favorites = const [],
    this.recent = const [],
    this.localTracks = const [],
  });

  final List<LocalPlaylist> playlists;
  final List<StoredTrack> favorites;
  final List<RecentPlay> recent;
  final List<StoredTrack> localTracks;

  bool isFavorite(String trackId) =>
      favorites.any((track) => track.id == trackId);

  LocalLibraryState copyWith({
    List<LocalPlaylist>? playlists,
    List<StoredTrack>? favorites,
    List<RecentPlay>? recent,
    List<StoredTrack>? localTracks,
  }) {
    return LocalLibraryState(
      playlists: playlists ?? this.playlists,
      favorites: favorites ?? this.favorites,
      recent: recent ?? this.recent,
      localTracks: localTracks ?? this.localTracks,
    );
  }
}

/// 本地曲库控制器：同步读取，异步持久化，状态变更立即反映到 UI。
class LocalLibraryController extends Notifier<LocalLibraryState> {
  LocalLibraryRepository get _repository =>
      ref.read(localLibraryRepositoryProvider);

  @override
  LocalLibraryState build() {
    final repository = ref.watch(localLibraryRepositoryProvider);
    return LocalLibraryState(
      playlists: repository.loadPlaylists(),
      favorites: repository.loadFavorites(),
      recent: repository.loadRecent(),
      localTracks: repository.loadLocalTracks(),
    );
  }

  Future<LocalPlaylist> createPlaylist(String name) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final playlist = LocalPlaylist(
      id: 'playlist-$now-${state.playlists.length}',
      name: name.trim().isEmpty ? '新建歌单' : name.trim(),
      createdAtMs: now,
      updatedAtMs: now,
      tracks: const [],
    );
    final next = [playlist, ...state.playlists];
    state = state.copyWith(playlists: next);
    await _repository.savePlaylists(next);
    return playlist;
  }

  Future<void> renamePlaylist(String id, String name) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;
    final next = [
      for (final playlist in state.playlists)
        playlist.id == id
            ? playlist.copyWith(
                name: trimmed,
                updatedAtMs: DateTime.now().millisecondsSinceEpoch,
              )
            : playlist,
    ];
    state = state.copyWith(playlists: next);
    await _repository.savePlaylists(next);
  }

  Future<void> deletePlaylist(String id) async {
    final next = state.playlists
        .where((playlist) => playlist.id != id)
        .toList(growable: false);
    state = state.copyWith(playlists: next);
    await _repository.savePlaylists(next);
  }

  /// 向歌单添加曲目；返回 false 表示已存在。
  Future<bool> addToPlaylist(String playlistId, StoredTrack track) async {
    var added = false;
    final next = [
      for (final playlist in state.playlists)
        if (playlist.id == playlistId)
          () {
            if (playlist.tracks.any((item) => item.id == track.id)) {
              return playlist;
            }
            added = true;
            return playlist.copyWith(
              updatedAtMs: DateTime.now().millisecondsSinceEpoch,
              tracks: List.unmodifiable([...playlist.tracks, track]),
            );
          }()
        else
          playlist,
    ];
    if (!added) return false;
    state = state.copyWith(playlists: next);
    await _repository.savePlaylists(next);
    return true;
  }

  Future<void> removeFromPlaylist(String playlistId, String trackId) async {
    final next = [
      for (final playlist in state.playlists)
        if (playlist.id == playlistId)
          playlist.copyWith(
            updatedAtMs: DateTime.now().millisecondsSinceEpoch,
            tracks: List.unmodifiable(
              playlist.tracks.where((item) => item.id != trackId),
            ),
          )
        else
          playlist,
    ];
    state = state.copyWith(playlists: next);
    await _repository.savePlaylists(next);
  }

  /// 切换本地收藏；返回 true 表示已收藏。
  Future<bool> toggleFavorite(StoredTrack track) async {
    final exists = state.favorites.any((item) => item.id == track.id);
    final next = exists
        ? state.favorites.where((item) => item.id != track.id).toList()
        : <StoredTrack>[track, ...state.favorites];
    state = state.copyWith(favorites: List.unmodifiable(next));
    await _repository.saveFavorites(state.favorites);
    return !exists;
  }

  /// 记录最近播放，按曲目去重并置顶，最多保留 100 条。
  Future<void> recordRecent(StoredTrack track) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    final next = <RecentPlay>[
      RecentPlay(track: track, playedAtMs: now),
      ...state.recent.where((item) => item.track.id != track.id),
    ];
    final capped = next.length > 100 ? next.sublist(0, 100) : next;
    state = state.copyWith(recent: List.unmodifiable(capped));
    await _repository.saveRecent(state.recent);
  }

  Future<void> clearRecent() async {
    state = state.copyWith(recent: const []);
    await _repository.saveRecent(const []);
  }

  /// 添加本地音频（下载完成或手动导入），按本地路径去重。
  Future<void> addLocalTrack(StoredTrack track) async {
    final path = track.localPath;
    if (path == null || path.isEmpty) return;
    final existingIndex = state.localTracks.indexWhere(
      (item) => item.localPath == path || item.id == track.id,
    );
    final next = [...state.localTracks];
    if (existingIndex >= 0) {
      next[existingIndex] = track;
    } else {
      next.insert(0, track);
    }
    state = state.copyWith(localTracks: List.unmodifiable(next));
    await _repository.saveLocalTracks(state.localTracks);
  }

  Future<void> addLocalTracks(Iterable<StoredTrack> tracks) async {
    for (final track in tracks) {
      await addLocalTrack(track);
    }
  }

  Future<void> removeLocalTrack(String id) async {
    final next = state.localTracks
        .where((track) => track.id != id)
        .toList(growable: false);
    state = state.copyWith(localTracks: next);
    await _repository.saveLocalTracks(next);
  }
}

final localLibraryControllerProvider =
    NotifierProvider<LocalLibraryController, LocalLibraryState>(
      LocalLibraryController.new,
    );

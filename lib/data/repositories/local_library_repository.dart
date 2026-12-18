import '../../core/storage/library_store.dart';
import '../models/download_task.dart';
import '../models/local_library.dart';

/// 本地曲库与下载任务仓库：负责 JSON 读写与数据编解码。
class LocalLibraryRepository {
  LocalLibraryRepository(this._store);

  final LibraryStore _store;

  List<LocalPlaylist> loadPlaylists() {
    return [
      for (final item in _store.readList(LibraryStore.playlistsKey))
        ?LocalPlaylist.fromJson(item),
    ];
  }

  Future<void> savePlaylists(List<LocalPlaylist> playlists) => _store
      .writeList(LibraryStore.playlistsKey, [for (final p in playlists) p.toJson()]);

  List<StoredTrack> loadFavorites() {
    return [
      for (final item in _store.readList(LibraryStore.favoritesKey))
        ?StoredTrack.fromJson(item),
    ];
  }

  Future<void> saveFavorites(List<StoredTrack> favorites) => _store.writeList(
    LibraryStore.favoritesKey,
    [for (final track in favorites) track.toJson()],
  );

  List<RecentPlay> loadRecent() {
    return [
      for (final item in _store.readList(LibraryStore.recentKey))
        ?RecentPlay.fromJson(item),
    ];
  }

  Future<void> saveRecent(List<RecentPlay> recent) => _store.writeList(
    LibraryStore.recentKey,
    [for (final item in recent) item.toJson()],
  );

  List<StoredTrack> loadLocalTracks() {
    return [
      for (final item in _store.readList(LibraryStore.localTracksKey))
        ?StoredTrack.fromJson(item),
    ];
  }

  Future<void> saveLocalTracks(List<StoredTrack> tracks) => _store.writeList(
    LibraryStore.localTracksKey,
    [for (final track in tracks) track.toJson()],
  );

  List<DownloadTask> loadDownloads() {
    return [
      for (final item in _store.readList(LibraryStore.downloadsKey))
        ?DownloadTask.fromJson(item),
    ];
  }

  Future<void> saveDownloads(List<DownloadTask> tasks) => _store.writeList(
    LibraryStore.downloadsKey,
    [for (final task in tasks) task.toJson()],
  );
}

import '../../core/storage/library_store.dart';
import '../models/download_task.dart';
import '../models/local_library.dart';

/// 最近播放、本地音乐与下载任务仓库：负责 JSON 读写与数据编解码。
class LocalLibraryRepository {
  LocalLibraryRepository(this._store);

  final LibraryStore _store;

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

import '../../core/storage/library_store.dart';
import '../models/cache_task.dart';
import '../models/local_library.dart';

/// 最近播放与缓存任务仓库：负责 JSON 读写与数据编解码。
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

  List<CacheTask> loadCacheTasks() {
    return [
      for (final item in _store.readList(LibraryStore.cacheTasksKey))
        ?CacheTask.fromJson(item),
    ];
  }

  Future<void> saveCacheTasks(List<CacheTask> tasks) => _store.writeList(
    LibraryStore.cacheTasksKey,
    [for (final task in tasks) task.toJson()],
  );
}

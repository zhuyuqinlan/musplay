import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/library_store.dart';
import '../../core/storage/preferences.dart';
import '../models/cache_task.dart';

/// 缓存任务仓库 Provider。
final localLibraryRepositoryProvider = Provider<LocalLibraryRepository>(
  (ref) => LocalLibraryRepository(ref.watch(libraryStoreProvider)),
);

/// 缓存任务元数据仓库：负责 JSON 读写与数据编解码。
class LocalLibraryRepository {
  LocalLibraryRepository(this._store);

  final LibraryStore _store;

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

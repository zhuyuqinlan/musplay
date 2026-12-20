import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/bilibili_exception.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/auth_state.dart';
import '../../../data/models/user_content.dart';
import '../../../data/repositories/favorites_cache_repository.dart';
import '../../auth/application/auth_controller.dart';
import '../../cache/application/cache_controller.dart';
import 'favorite_visibility_controller.dart';

/// 收藏夹列表（设置页与主界面共用，仅需登录）。
final favoriteFoldersProvider =
    FutureProvider.autoDispose<List<FavoriteFolder>>((ref) async {
      final auth = await ref.watch(authControllerProvider.future);
      if (auth is! AuthLoggedIn) return const [];
      return ref
          .read(userContentRepositoryProvider)
          .getFavoriteFolders(auth.user.mid);
    });

/// 指定视频的收藏夹归属（含各收藏夹的 `containsVideo` 状态）。
final videoFavoriteFoldersProvider = FutureProvider.autoDispose
    .family<List<FavoriteFolder>, int>((ref, aid) async {
      final auth = await ref.watch(authControllerProvider.future);
      if (auth is! AuthLoggedIn || aid <= 0) return const [];
      return ref
          .read(userContentRepositoryProvider)
          .getFavoriteFolders(auth.user.mid, aid: aid);
    });

/// 收藏夹页面状态。
class FavoritesState {
  const FavoritesState({
    this.folders = const [],
    this.hasAnyFolder = false,
    this.selectedFolderId,
    this.items = const [],
    this.hasMore = false,
    this.page = 1,
    this.loadingMore = false,
    this.loadMoreError,
    this.usingCache = false,
  });

  /// 设置中已开启展示的收藏夹。
  final List<FavoriteFolder> folders;

  /// Bilibili 账号下是否存在收藏夹（用于区分「没有收藏夹」与「全部被隐藏」）。
  final bool hasAnyFolder;

  final int? selectedFolderId;
  final List<FavoriteVideo> items;
  final bool hasMore;
  final int page;
  final bool loadingMore;
  final String? loadMoreError;

  /// 当前展示的是本地收藏夹快照（通常因为断网）。
  final bool usingCache;

  FavoriteFolder? get selectedFolder {
    final id = selectedFolderId;
    if (id == null) return null;
    for (final folder in folders) {
      if (folder.mediaId == id) return folder;
    }
    return null;
  }

  FavoritesState copyWith({
    List<FavoriteFolder>? folders,
    bool? hasAnyFolder,
    int? selectedFolderId,
    List<FavoriteVideo>? items,
    bool? hasMore,
    int? page,
    bool? loadingMore,
    String? loadMoreError,
    bool clearLoadMoreError = false,
    bool? usingCache,
  }) {
    return FavoritesState(
      folders: folders ?? this.folders,
      hasAnyFolder: hasAnyFolder ?? this.hasAnyFolder,
      selectedFolderId: selectedFolderId ?? this.selectedFolderId,
      items: items ?? this.items,
      hasMore: hasMore ?? this.hasMore,
      page: page ?? this.page,
      loadingMore: loadingMore ?? this.loadingMore,
      loadMoreError: clearLoadMoreError
          ? null
          : loadMoreError ?? this.loadMoreError,
      usingCache: usingCache ?? this.usingCache,
    );
  }
}

/// 收藏夹控制器：只读取设置中开启展示的收藏夹及其分页内容。
///
/// 成功加载后会把收藏夹与已加载歌曲列表写入本地快照，断网时自动回退展示。
class FavoritesController extends AsyncNotifier<FavoritesState> {
  Map<int, CachedFavoritePage> _pages = {};
  List<FavoriteFolder> _allFolders = const [];
  int? _selectedFolderId;
  bool _loadedCache = false;

  FavoritesCacheRepository get _cache =>
      ref.read(favoritesCacheRepositoryProvider);

  void _ensureCacheLoaded() {
    if (_loadedCache) return;
    _loadedCache = true;
    final cached = _cache.load();
    if (cached == null) return;
    _pages = {...cached.pages};
    _allFolders = cached.folders;
    _selectedFolderId = cached.selectedFolderId;
  }

  Future<void> _saveCache({required int? selectedFolderId}) {
    return _cache.save(
      CachedFavorites(
        folders: _allFolders,
        pages: Map.unmodifiable(_pages),
        selectedFolderId: selectedFolderId,
      ),
    );
  }

  FavoriteFolder _withCachedFolderCover(FavoriteFolder folder) {
    final local = _cache.coverPathFor(
      folderId: folder.mediaId,
      url: folder.coverUrl,
      isFolderCover: true,
    );
    if (local == null || local == folder.coverPath) return folder;
    return folder.copyWith(coverPath: local);
  }

  FavoriteVideo _withCachedVideoCover(FavoriteVideo item, int folderId) {
    final local = _cache.coverPathFor(folderId: folderId, url: item.coverUrl);
    if (local == null || local == item.coverPath) return item;
    return item.copyWith(coverPath: local);
  }

  List<FavoriteVideo> _withCachedVideoCovers(
    Iterable<FavoriteVideo> items,
    int folderId,
  ) => List.unmodifiable(
    items.map((item) => _withCachedVideoCover(item, folderId)),
  );

  /// 后台缩略图下载完成后回填本地路径，避免继续走网络图片。
  void _scheduleCoverRefresh() {
    unawaited(_refreshCoversAfterDownloads());
  }

  Future<void> _refreshCoversAfterDownloads() async {
    await _cache.waitForCovers();
    if (!ref.mounted) return;
    _allFolders = List.unmodifiable(_allFolders.map(_withCachedFolderCover));
    _pages = {
      for (final entry in _pages.entries)
        entry.key: CachedFavoritePage(
          items: _withCachedVideoCovers(entry.value.items, entry.key),
          hasMore: entry.value.hasMore,
          page: entry.value.page,
        ),
    };
    final snapshot = state;
    if (snapshot.isLoading || !snapshot.hasValue) return;
    final current = snapshot.value!;
    final selectedId = current.selectedFolderId;
    state = AsyncData(
      current.copyWith(
        folders: List.unmodifiable(current.folders.map(_withCachedFolderCover)),
        items: selectedId == null
            ? current.items
            : _withCachedVideoCovers(current.items, selectedId),
      ),
    );
  }

  int _pickFolderId(List<FavoriteFolder> folders) {
    final preferred = _selectedFolderId;
    if (preferred != null && folders.any((f) => f.mediaId == preferred)) {
      return preferred;
    }
    return folders.first.mediaId;
  }

  Future<FavoritesState> _fetch(
    AuthState auth,
    Set<int> hiddenFolderIds,
  ) async {
    if (auth is! AuthLoggedIn) return const FavoritesState();
    _ensureCacheLoaded();
    final repository = ref.read(userContentRepositoryProvider);
    try {
      final allFolders = await repository.getFavoriteFolders(auth.user.mid);
      _allFolders = List.unmodifiable(allFolders.map(_withCachedFolderCover));
      final validIds = _allFolders.map((folder) => folder.mediaId).toSet();
      _pages.removeWhere((mediaId, _) => !validIds.contains(mediaId));
      final folders = List<FavoriteFolder>.unmodifiable(
        _allFolders.where(
          (folder) => !hiddenFolderIds.contains(folder.mediaId),
        ),
      );
      if (folders.isEmpty) {
        _selectedFolderId = null;
        await _saveCache(selectedFolderId: null);
        _scheduleCoverRefresh();
        return FavoritesState(hasAnyFolder: _allFolders.isNotEmpty);
      }
      final selectedId = _pickFolderId(folders);
      _selectedFolderId = selectedId;
      final page = await repository.getFavoriteItems(selectedId);
      final items = _withCachedVideoCovers(page.items, selectedId);
      _pages[selectedId] = CachedFavoritePage(
        items: items,
        hasMore: page.hasMore,
        page: 1,
      );
      await _saveCache(selectedFolderId: selectedId);
      _scheduleCoverRefresh();
      return FavoritesState(
        folders: folders,
        hasAnyFolder: true,
        selectedFolderId: selectedId,
        items: items,
        hasMore: page.hasMore,
        page: 1,
      );
    } on BilibiliNetworkException {
      final cached = _cache.load();
      if (cached == null) rethrow;
      _allFolders = cached.folders;
      _pages = {...cached.pages};
      final folders = List<FavoriteFolder>.unmodifiable(
        cached.folders.where(
          (folder) => !hiddenFolderIds.contains(folder.mediaId),
        ),
      );
      if (folders.isEmpty) {
        return FavoritesState(
          hasAnyFolder: cached.folders.isNotEmpty,
          usingCache: true,
        );
      }
      final selectedId = _pickFolderId(folders);
      _selectedFolderId = selectedId;
      final page = _pages[selectedId];
      return FavoritesState(
        folders: folders,
        hasAnyFolder: true,
        selectedFolderId: selectedId,
        items: page?.items ?? const [],
        hasMore: page?.hasMore ?? false,
        page: page?.page ?? 1,
        usingCache: true,
      );
    }
  }

  @override
  Future<FavoritesState> build() async {
    final hiddenFolderIds = ref.watch(favoriteVisibilityProvider);
    final auth = await ref.watch(authControllerProvider.future);
    return _fetch(auth, hiddenFolderIds);
  }

  Future<void> selectFolder(FavoriteFolder folder) async {
    final current = state.value ?? const FavoritesState();
    _ensureCacheLoaded();
    final cached = _pages[folder.mediaId];
    _selectedFolderId = folder.mediaId;
    if (cached != null) {
      state = AsyncData(
        current.copyWith(
          selectedFolderId: folder.mediaId,
          items: _withCachedVideoCovers(cached.items, folder.mediaId),
          hasMore: cached.hasMore,
          page: cached.page,
          loadingMore: false,
          clearLoadMoreError: true,
          usingCache: true,
        ),
      );
    } else {
      state = const AsyncLoading();
    }
    try {
      final page = await ref
          .read(userContentRepositoryProvider)
          .getFavoriteItems(folder.mediaId);
      final items = _withCachedVideoCovers(page.items, folder.mediaId);
      _pages[folder.mediaId] = CachedFavoritePage(
        items: items,
        hasMore: page.hasMore,
        page: 1,
      );
      await _saveCache(selectedFolderId: folder.mediaId);
      _scheduleCoverRefresh();
      state = AsyncData(
        current.copyWith(
          selectedFolderId: folder.mediaId,
          items: items,
          hasMore: page.hasMore,
          page: 1,
          loadingMore: false,
          clearLoadMoreError: true,
          usingCache: false,
        ),
      );
    } on BilibiliNetworkException catch (error, stackTrace) {
      if (cached != null) {
        state = AsyncData((state.value ?? current).copyWith(usingCache: true));
        return;
      }
      state = AsyncError(error, stackTrace);
    } catch (error, stackTrace) {
      state = AsyncError(error, stackTrace);
    }
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        current.selectedFolderId == null ||
        !current.hasMore ||
        current.loadingMore) {
      return;
    }
    final folderId = current.selectedFolderId!;
    state = AsyncData(
      current.copyWith(loadingMore: true, clearLoadMoreError: true),
    );
    try {
      final next = await ref
          .read(userContentRepositoryProvider)
          .getFavoriteItems(folderId, page: current.page + 1);
      final nextItems = _withCachedVideoCovers(next.items, folderId);
      final seen = current.items
          .map((item) => '${item.bvid}|${item.aid}')
          .toSet();
      final merged = [
        ...current.items,
        ...nextItems.where((item) => seen.add('${item.bvid}|${item.aid}')),
      ];
      _pages[folderId] = CachedFavoritePage(
        items: List.unmodifiable(merged),
        hasMore: next.hasMore,
        page: current.page + 1,
      );
      await _saveCache(selectedFolderId: folderId);
      _scheduleCoverRefresh();
      state = AsyncData(
        current.copyWith(
          items: List.unmodifiable(merged),
          hasMore: next.hasMore,
          page: current.page + 1,
          loadingMore: false,
          clearLoadMoreError: true,
          usingCache: false,
        ),
      );
    } on BilibiliNetworkException {
      state = AsyncData(
        current.copyWith(
          loadingMore: false,
          loadMoreError: '当前无网络，仅显示已缓存的收藏夹内容',
        ),
      );
    } catch (error) {
      state = AsyncData(
        current.copyWith(loadingMore: false, loadMoreError: error.toString()),
      );
    }
  }

  /// 将视频移出指定收藏夹，并同步更新列表、分页缓存与本地快照。
  Future<void> removeVideo(FavoriteVideo video, {required int folderId}) =>
      removeVideos([video], folderId: folderId);

  /// 批量将视频移出指定收藏夹，并自动清除这些歌曲的本地缓存。
  Future<void> removeVideos(
    Iterable<FavoriteVideo> videos, {
    required int folderId,
  }) async {
    final seen = <String>{};
    final targets = <FavoriteVideo>[];
    for (final video in videos) {
      if (video.aid <= 0) {
        throw const BilibiliParseException('缺少视频 aid，无法移出收藏夹');
      }
      final key = video.bvid.isNotEmpty ? video.bvid : 'av${video.aid}';
      if (seen.add(key)) targets.add(video);
    }
    if (targets.isEmpty) return;

    final repository = ref.read(userContentRepositoryProvider);
    final removed = <FavoriteVideo>[];
    Object? firstError;
    StackTrace? firstStack;
    for (final video in targets) {
      try {
        await repository.removeFavorite(aid: video.aid, mediaId: folderId);
        removed.add(video);
      } catch (error, stackTrace) {
        firstError = error;
        firstStack = stackTrace;
        break;
      }
    }
    if (removed.isNotEmpty) {
      await _applyRemovedVideos(removed, folderId: folderId);
    }
    if (firstError != null) {
      Error.throwWithStackTrace(firstError, firstStack!);
    }
  }

  Future<void> _applyRemovedVideos(
    List<FavoriteVideo> removed, {
    required int folderId,
  }) async {
    final removedKeys = <String>{
      for (final video in removed)
        video.bvid.isNotEmpty ? video.bvid : 'av${video.aid}',
    };
    bool isRemoved(FavoriteVideo item) {
      final key = item.bvid.isNotEmpty ? item.bvid : 'av${item.aid}';
      return removedKeys.contains(key);
    }

    FavoriteFolder decrementFolder(FavoriteFolder folder) {
      if (folder.mediaId != folderId) return folder;
      final count = folder.mediaCount - removed.length;
      return folder.copyWith(mediaCount: count > 0 ? count : 0);
    }

    _allFolders = List.unmodifiable(_allFolders.map(decrementFolder));
    final page = _pages[folderId];
    if (page != null) {
      _pages[folderId] = CachedFavoritePage(
        items: List.unmodifiable(page.items.where((item) => !isRemoved(item))),
        hasMore: page.hasMore,
        page: page.page,
      );
    }
    await ref
        .read(cacheControllerProvider.notifier)
        .clearCacheForVideos(removed, folderId: folderId);
    await _saveCache(selectedFolderId: _selectedFolderId);
    final current = state.value;
    if (current != null) {
      final items = current.selectedFolderId == folderId
          ? List<FavoriteVideo>.unmodifiable(
              current.items.where((item) => !isRemoved(item)),
            )
          : current.items;
      state = AsyncData(
        current.copyWith(
          folders: List.unmodifiable(current.folders.map(decrementFolder)),
          items: items,
        ),
      );
    }
    ref.invalidate(favoriteFoldersProvider);
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final hiddenFolderIds = ref.read(favoriteVisibilityProvider);
      final auth = await ref.read(authControllerProvider.future);
      return _fetch(auth, hiddenFolderIds);
    });
  }
}

final favoritesControllerProvider =
    AsyncNotifierProvider.autoDispose<FavoritesController, FavoritesState>(
      FavoritesController.new,
    );

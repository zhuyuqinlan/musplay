import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/network/bilibili_exception.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/auth_state.dart';
import '../../../data/models/user_content.dart';
import '../../../data/repositories/favorites_cache_repository.dart';
import '../../auth/application/auth_controller.dart';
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
      _allFolders = List.unmodifiable(allFolders);
      final validIds = allFolders.map((folder) => folder.mediaId).toSet();
      _pages.removeWhere((mediaId, _) => !validIds.contains(mediaId));
      final folders = List<FavoriteFolder>.unmodifiable(
        allFolders.where((folder) => !hiddenFolderIds.contains(folder.mediaId)),
      );
      if (folders.isEmpty) {
        _selectedFolderId = null;
        await _saveCache(selectedFolderId: null);
        return FavoritesState(hasAnyFolder: allFolders.isNotEmpty);
      }
      final selectedId = _pickFolderId(folders);
      _selectedFolderId = selectedId;
      final page = await repository.getFavoriteItems(selectedId);
      _pages[selectedId] = CachedFavoritePage(
        items: List.unmodifiable(page.items),
        hasMore: page.hasMore,
        page: 1,
      );
      await _saveCache(selectedFolderId: selectedId);
      return FavoritesState(
        folders: folders,
        hasAnyFolder: true,
        selectedFolderId: selectedId,
        items: List.unmodifiable(page.items),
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
          items: cached.items,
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
      _pages[folder.mediaId] = CachedFavoritePage(
        items: List.unmodifiable(page.items),
        hasMore: page.hasMore,
        page: 1,
      );
      await _saveCache(selectedFolderId: folder.mediaId);
      state = AsyncData(
        current.copyWith(
          selectedFolderId: folder.mediaId,
          items: List.unmodifiable(page.items),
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
      final seen = current.items
          .map((item) => '${item.bvid}|${item.aid}')
          .toSet();
      final merged = [
        ...current.items,
        ...next.items.where((item) => seen.add('${item.bvid}|${item.aid}')),
      ];
      _pages[folderId] = CachedFavoritePage(
        items: List.unmodifiable(merged),
        hasMore: next.hasMore,
        page: current.page + 1,
      );
      await _saveCache(selectedFolderId: folderId);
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

  bool _sameVideo(FavoriteVideo a, FavoriteVideo b) {
    if (a.aid > 0 && b.aid > 0) return a.aid == b.aid;
    if (a.bvid.isNotEmpty && b.bvid.isNotEmpty) return a.bvid == b.bvid;
    return false;
  }

  /// 将视频移出指定收藏夹，并同步更新列表、分页缓存与本地快照。
  Future<void> removeVideo(FavoriteVideo video, {required int folderId}) async {
    if (video.aid <= 0) {
      throw const BilibiliParseException('缺少视频 aid，无法移出收藏夹');
    }
    await ref
        .read(userContentRepositoryProvider)
        .removeFavorite(aid: video.aid, mediaId: folderId);

    FavoriteFolder decrementFolder(FavoriteFolder folder) {
      if (folder.mediaId != folderId) return folder;
      return folder.copyWith(
        mediaCount: folder.mediaCount > 0 ? folder.mediaCount - 1 : 0,
      );
    }

    _allFolders = List.unmodifiable(_allFolders.map(decrementFolder));
    final page = _pages[folderId];
    if (page != null) {
      _pages[folderId] = CachedFavoritePage(
        items: List.unmodifiable(
          page.items.where((item) => !_sameVideo(item, video)),
        ),
        hasMore: page.hasMore,
        page: page.page,
      );
    }
    final current = state.value;
    if (current != null) {
      final items = current.selectedFolderId == folderId
          ? List<FavoriteVideo>.unmodifiable(
              current.items.where((item) => !_sameVideo(item, video)),
            )
          : current.items;
      state = AsyncData(
        current.copyWith(
          folders: List.unmodifiable(current.folders.map(decrementFolder)),
          items: items,
        ),
      );
    }
    await _saveCache(selectedFolderId: _selectedFolderId);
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

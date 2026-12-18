import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/data_providers.dart';
import '../../../data/models/auth_state.dart';
import '../../../data/models/user_content.dart';
import '../../auth/application/auth_controller.dart';

/// 收藏夹页面状态。
class FavoritesState {
  const FavoritesState({
    this.folders = const [],
    this.selectedFolderId,
    this.items = const [],
    this.hasMore = false,
    this.page = 1,
    this.loadingMore = false,
    this.loadMoreError,
  });

  final List<FavoriteFolder> folders;
  final int? selectedFolderId;
  final List<FavoriteVideo> items;
  final bool hasMore;
  final int page;
  final bool loadingMore;
  final String? loadMoreError;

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
    int? selectedFolderId,
    List<FavoriteVideo>? items,
    bool? hasMore,
    int? page,
    bool? loadingMore,
    String? loadMoreError,
    bool clearLoadMoreError = false,
  }) {
    return FavoritesState(
      folders: folders ?? this.folders,
      selectedFolderId: selectedFolderId ?? this.selectedFolderId,
      items: items ?? this.items,
      hasMore: hasMore ?? this.hasMore,
      page: page ?? this.page,
      loadingMore: loadingMore ?? this.loadingMore,
      loadMoreError: clearLoadMoreError
          ? null
          : loadMoreError ?? this.loadMoreError,
    );
  }
}

/// 收藏夹控制器：读取收藏夹列表与分页内容。
class FavoritesController extends AsyncNotifier<FavoritesState> {
  Future<FavoritesState> _load() async {
    final auth = await ref.watch(authControllerProvider.future);
    if (auth is! AuthLoggedIn) return const FavoritesState();
    final repository = ref.read(userContentRepositoryProvider);
    final folders = await repository.getFavoriteFolders(auth.user.mid);
    if (folders.isEmpty) {
      return FavoritesState(folders: List.unmodifiable(folders));
    }
    final first = folders.first;
    final page = await repository.getFavoriteItems(first.mediaId);
    return FavoritesState(
      folders: List.unmodifiable(folders),
      selectedFolderId: first.mediaId,
      items: List.unmodifiable(page.items),
      hasMore: page.hasMore,
      page: 1,
    );
  }

  @override
  Future<FavoritesState> build() => _load();

  Future<void> selectFolder(FavoriteFolder folder) async {
    final current = state.value ?? const FavoritesState();
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final page = await ref
          .read(userContentRepositoryProvider)
          .getFavoriteItems(folder.mediaId);
      return current.copyWith(
        selectedFolderId: folder.mediaId,
        items: List.unmodifiable(page.items),
        hasMore: page.hasMore,
        page: 1,
        loadingMore: false,
        clearLoadMoreError: true,
      );
    });
  }

  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        current.selectedFolderId == null ||
        !current.hasMore ||
        current.loadingMore) {
      return;
    }
    state = AsyncData(current.copyWith(loadingMore: true, clearLoadMoreError: true));
    try {
      final next = await ref
          .read(userContentRepositoryProvider)
          .getFavoriteItems(
            current.selectedFolderId!,
            page: current.page + 1,
          );
      final seen = current.items
          .map((item) => '${item.bvid}|${item.aid}')
          .toSet();
      final merged = [
        ...current.items,
        ...next.items.where((item) => seen.add('${item.bvid}|${item.aid}')),
      ];
      state = AsyncData(
        current.copyWith(
          items: List.unmodifiable(merged),
          hasMore: next.hasMore,
          page: current.page + 1,
          loadingMore: false,
        ),
      );
    } catch (error) {
      state = AsyncData(
        current.copyWith(
          loadingMore: false,
          loadMoreError: error.toString(),
        ),
      );
    }
  }

  Future<void> refresh() async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(_load);
  }
}

final favoritesControllerProvider =
    AsyncNotifierProvider.autoDispose<FavoritesController, FavoritesState>(
      FavoritesController.new,
    );

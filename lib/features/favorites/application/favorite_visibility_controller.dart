import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/storage/preferences.dart';

/// 控制哪些 Bilibili 收藏夹在主界面展示（即“歌单”）。
class FavoriteVisibilityController extends Notifier<Set<int>> {
  @override
  Set<int> build() {
    final store = ref.watch(settingsStoreProvider);
    return Set.unmodifiable(store.readHiddenFavoriteFolderIds());
  }

  /// 设置指定收藏夹是否在主界面展示。
  Future<void> setFolderVisible(int mediaId, bool visible) async {
    final next = {...state};
    if (visible) {
      next.remove(mediaId);
    } else {
      next.add(mediaId);
    }
    state = Set.unmodifiable(next);
    await ref.read(settingsStoreProvider).writeHiddenFavoriteFolderIds(next);
  }

  void toggleFolder(int mediaId) {
    unawaited(setFolderVisible(mediaId, state.contains(mediaId)));
  }

  /// 全部展示 / 全部隐藏（[ids] 为当前可见的收藏夹全集）。
  Future<void> setAllVisible(Iterable<int> ids, {required bool visible}) async {
    final next = visible ? <int>{} : {...ids};
    state = Set.unmodifiable(next);
    await ref.read(settingsStoreProvider).writeHiddenFavoriteFolderIds(next);
  }
}

final favoriteVisibilityProvider =
    NotifierProvider<FavoriteVisibilityController, Set<int>>(
      FavoriteVisibilityController.new,
    );

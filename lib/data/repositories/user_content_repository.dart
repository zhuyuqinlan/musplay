import '../models/user_content.dart';
import '../services/user_content_api.dart';

/// 用户内容仓库：收藏夹与观看历史。
class UserContentRepository {
  UserContentRepository({required this.api});

  final UserContentApi api;

  Future<SpaceVideoPage> getSpaceVideos(
    int mid, {
    int page = 1,
    int pageSize = 30,
  }) => api.fetchSpaceVideos(mid: mid, page: page, pageSize: pageSize);

  Future<List<FavoriteFolder>> getFavoriteFolders(int mid, {int? aid}) =>
      api.fetchFavoriteFolders(mid: mid, aid: aid);

  Future<FavoriteItemsPage> getFavoriteItems(
    int mediaId, {
    int page = 1,
    int pageSize = 20,
  }) => api.fetchFavoriteItems(
    mediaId: mediaId,
    page: page,
    pageSize: pageSize,
  );

  Future<void> addFavorite({
    required int aid,
    required List<int> mediaIds,
  }) => api.addFavorite(aid: aid, mediaIds: mediaIds);

  Future<void> removeFavorite({
    required int aid,
    required int mediaId,
  }) => api.removeFavorite(aid: aid, mediaId: mediaId);

  Future<BilibiliHistoryPage> getHistory({
    int? cursorMax,
    int? cursorViewAt,
    int pageSize = 20,
  }) => api.fetchHistory(
    cursorMax: cursorMax,
    cursorViewAt: cursorViewAt,
    pageSize: pageSize,
  );
}

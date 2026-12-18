import '../models/user_content.dart';
import '../services/user_content_api.dart';

/// 用户内容仓库：收藏夹、稍后再看与观看历史。
class UserContentRepository {
  UserContentRepository({required this.api});

  final UserContentApi api;

  Future<SpaceVideoPage> getSpaceVideos(
    int mid, {
    int page = 1,
    int pageSize = 30,
  }) => api.fetchSpaceVideos(mid: mid, page: page, pageSize: pageSize);

  Future<List<FavoriteFolder>> getFavoriteFolders(int mid) =>
      api.fetchFavoriteFolders(mid: mid);

  Future<FavoriteItemsPage> getFavoriteItems(
    int mediaId, {
    int page = 1,
    int pageSize = 20,
  }) => api.fetchFavoriteItems(
    mediaId: mediaId,
    page: page,
    pageSize: pageSize,
  );

  Future<List<WatchLaterItem>> getWatchLater() => api.fetchWatchLater();

  Future<void> addWatchLater(int aid) => api.addWatchLater(aid);

  Future<void> removeWatchLater(int aid) => api.removeWatchLater(aid);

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

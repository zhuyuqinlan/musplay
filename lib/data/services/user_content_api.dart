import '../../core/constants/bilibili_constants.dart';
import '../../core/network/bilibili_api_client.dart';
import '../../core/network/bilibili_exception.dart';
import '../models/json_utils.dart';
import '../models/user_content.dart';

/// 用户内容接口：收藏夹、稍后再看、观看历史。
class UserContentApi {
  UserContentApi(this._client);

  final BilibiliApiClient _client;

  /// UP 主投稿视频（WBI 签名）。
  Future<SpaceVideoPage> fetchSpaceVideos({
    required int mid,
    int page = 1,
    int pageSize = 30,
  }) async {
    final data = await _client.getData(
      '${BilibiliConstants.apiBase}/x/space/wbi/arc/search',
      query: {
        'mid': mid,
        'ps': pageSize,
        'pn': page,
        'order': 'pubdate',
      },
      wbi: true,
    );
    if (data is! Map) {
      throw const BilibiliParseException('UP 主投稿接口返回格式异常');
    }
    return SpaceVideoPage.fromData(Map<String, dynamic>.from(data));
  }

  /// 收藏夹列表。
  Future<List<FavoriteFolder>> fetchFavoriteFolders({required int mid}) async {
    final data = await _client.getData(
      '${BilibiliConstants.apiBase}/x/v3/fav/folder/created/list-all',
      query: {'up_mid': mid},
    );
    if (data is! Map) {
      throw const BilibiliParseException('收藏夹接口返回格式异常');
    }
    final rawList = data['list'];
    if (rawList is! List) return const [];
    return [
      for (final item in rawList)
        if (item is Map) FavoriteFolder.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// 收藏夹内容（分页）。
  Future<FavoriteItemsPage> fetchFavoriteItems({
    required int mediaId,
    int page = 1,
    int pageSize = 20,
  }) async {
    final data = await _client.getData(
      '${BilibiliConstants.apiBase}/x/v3/fav/resource/list',
      query: {
        'media_id': mediaId,
        'pn': page,
        'ps': pageSize,
        'platform': 'web',
      },
    );
    if (data is! Map) {
      throw const BilibiliParseException('收藏夹内容接口返回格式异常');
    }
    final rawMedias = data['medias'];
    final items = <FavoriteVideo>[];
    if (rawMedias is List) {
      for (final item in rawMedias) {
        if (item is Map) {
          items.add(FavoriteVideo.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    final info = data['info'];
    final infoMap = info is Map ? info : const <String, dynamic>{};
    return FavoriteItemsPage(
      items: List.unmodifiable(items),
      hasMore: data['has_more'] == true,
      title: asString(infoMap['title']),
    );
  }

  /// 稍后再看列表。
  Future<List<WatchLaterItem>> fetchWatchLater() async {
    final data = await _client.getData(
      '${BilibiliConstants.apiBase}/x/v2/history/toview',
    );
    if (data is! Map) {
      throw const BilibiliParseException('稍后再看接口返回格式异常');
    }
    final rawList = data['list'];
    if (rawList is! List) return const [];
    return [
      for (final item in rawList)
        if (item is Map)
          WatchLaterItem.fromJson(Map<String, dynamic>.from(item)),
    ];
  }

  /// 加入稍后再看。
  Future<void> addWatchLater(int aid) async {
    final response = await _client.postFormRawJson(
      '${BilibiliConstants.apiBase}/x/v2/history/toview/add',
      data: {'aid': aid},
    );
    final code = asInt(response['code']);
    if (code != 0) {
      throw BilibiliException.fromApi(code, asString(response['message']));
    }
  }

  /// 从稍后再看移除。
  Future<void> removeWatchLater(int aid) async {
    final response = await _client.postFormRawJson(
      '${BilibiliConstants.apiBase}/x/v2/history/toview/del',
      data: {'aid': aid},
    );
    final code = asInt(response['code']);
    if (code != 0) {
      throw BilibiliException.fromApi(code, asString(response['message']));
    }
  }

  /// 观看历史（游标分页）。
  Future<BilibiliHistoryPage> fetchHistory({
    int? cursorMax,
    int? cursorViewAt,
    int pageSize = 20,
  }) async {
    final data = await _client.getData(
      '${BilibiliConstants.apiBase}/x/web-interface/history/cursor',
      query: {
        'max': ?cursorMax,
        'view_at': ?cursorViewAt,
        'business': 'archive',
        'ps': pageSize,
      },
    );
    if (data is! Map) {
      throw const BilibiliParseException('历史记录接口返回格式异常');
    }
    final rawList = data['list'];
    final items = <BilibiliHistoryItem>[];
    if (rawList is List) {
      for (final item in rawList) {
        if (item is Map) {
          items.add(BilibiliHistoryItem.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    final cursor = data['cursor'];
    final cursorMap = cursor is Map ? cursor : const <String, dynamic>{};
    final nextMax = asInt(cursorMap['max']);
    final nextViewAt = asInt(cursorMap['view_at']);
    return BilibiliHistoryPage(
      items: List.unmodifiable(items),
      nextMax: nextMax > 0 ? nextMax : null,
      nextViewAt: nextViewAt > 0 ? nextViewAt : null,
      hasMore: items.length >= pageSize && nextMax > 0,
    );
  }
}

import '../../core/constants/bilibili_constants.dart';
import '../../core/network/bilibili_api_client.dart';
import '../../core/network/bilibili_exception.dart';
import '../models/json_utils.dart';
import '../models/search_suggestion.dart';
import '../models/video_comment.dart';
import '../models/video_detail.dart';
import '../models/video_search_result.dart';

/// 视频相关接口：搜索与视频信息。
class VideoApi {
  VideoApi(this._client);

  final BilibiliApiClient _client;

  /// 搜索视频（需要 WBI 签名与 `buvid3`）。
  Future<VideoSearchResult> searchVideos(String keyword, {int page = 1}) async {
    await _client.ensureBuvid();
    final data = await _client.getData(
      '${BilibiliConstants.apiBase}/x/web-interface/wbi/search/type',
      query: {'search_type': 'video', 'keyword': keyword, 'page': page},
      wbi: true,
    );
    if (data is! Map) {
      throw const BilibiliParseException('搜索接口返回格式异常');
    }
    return VideoSearchResult.fromData(Map<String, dynamic>.from(data));
  }

  /// 获取搜索候选词（复刻 Bilibili 官网搜索框下拉建议）。
  Future<List<SearchSuggestion>> fetchSearchSuggestions(String keyword) async {
    final term = keyword.trim();
    if (term.isEmpty) return const [];
    final response = await _client.getRawJson(
      '${BilibiliConstants.suggestBase}/main/suggest',
      query: {'term': term, 'main_ver': 'v1', 'highlight': ''},
    );
    final code = asInt(response['code']);
    if (code != 0) {
      throw BilibiliException.fromApi(code, asString(response['message']));
    }
    final result = response['result'];
    if (result is! Map) return const [];
    final tags = result['tag'];
    if (tags is! List) return const [];
    final suggestions = <SearchSuggestion>[];
    for (final item in tags) {
      if (item is! Map) continue;
      final suggestion = SearchSuggestion.fromJson(
        Map<String, dynamic>.from(item),
      );
      if (suggestion.value.isNotEmpty) suggestions.add(suggestion);
    }
    return List.unmodifiable(suggestions);
  }

  /// 获取视频评论（公开接口，只读浏览，使用 `/x/v2/reply/main` 游标分页）。
  Future<VideoCommentsPage> fetchVideoComments({
    required int aid,
    int cursor = 0,
    int pageSize = 20,
  }) async {
    if (aid <= 0) {
      throw const BilibiliApiException('缺少有效的 AV 号');
    }
    final data = await _client.getData(
      '${BilibiliConstants.apiBase}/x/v2/reply/main',
      query: {'type': 1, 'oid': aid, 'mode': 3, 'next': cursor, 'ps': pageSize},
    );
    if (data is! Map) {
      throw const BilibiliParseException('评论接口返回格式异常');
    }
    return VideoCommentsPage.fromData(
      Map<String, dynamic>.from(data),
      fallbackCursor: cursor,
    );
  }

  /// 获取视频详情，支持 bvid 或 aid。
  Future<VideoDetail> fetchVideoDetail({String? bvid, int? aid}) async {
    if ((bvid == null || bvid.isEmpty) && aid == null) {
      throw const BilibiliApiException('需要提供 BV 号或 AV 号');
    }
    final normalizedBvid = (bvid == null || bvid.isEmpty) ? null : bvid;
    final query = <String, dynamic>{'bvid': ?normalizedBvid, 'aid': ?aid};
    try {
      final data = await _client.getData(
        '${BilibiliConstants.apiBase}/x/web-interface/wbi/view',
        query: query,
        wbi: true,
      );
      if (data is! Map) {
        throw const BilibiliParseException('视频信息接口返回格式异常');
      }
      return VideoDetail.fromViewData(Map<String, dynamic>.from(data));
    } on BilibiliOfflineException {
      // 断网 / 超时不再请求非 WBI 备用接口，直接向上抛出并走离线提示。
      rethrow;
    } on BilibiliAuthException {
      rethrow;
    } on BilibiliNotFoundException {
      rethrow;
    } on BilibiliPermissionException {
      rethrow;
    } on BilibiliException {
      // wbi/view 不可用时回退到文档中保留的非 WBI 地址
      final data = await _client.getData(
        '${BilibiliConstants.apiBase}/x/web-interface/view',
        query: query,
      );
      if (data is! Map) {
        throw const BilibiliParseException('视频信息接口返回格式异常');
      }
      return VideoDetail.fromViewData(Map<String, dynamic>.from(data));
    }
  }
}

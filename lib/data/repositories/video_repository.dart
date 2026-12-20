import '../../core/utils/video_reference.dart';
import '../models/video_comment.dart';
import '../models/video_detail.dart';
import '../models/video_detail_bundle.dart';
import '../models/search_suggestion.dart';
import '../models/video_search_result.dart';
import '../services/video_api.dart';
import 'audio_stream_repository.dart';

/// 视频仓库：搜索、详情与音频流组合。
class VideoRepository {
  VideoRepository({required this.videoApi, required this.audioStreams});

  final VideoApi videoApi;
  final AudioStreamRepository audioStreams;

  Future<VideoSearchResult> searchVideos(String keyword, {int page = 1}) =>
      videoApi.searchVideos(keyword, page: page);

  Future<List<SearchSuggestion>> searchSuggestions(String keyword) =>
      videoApi.fetchSearchSuggestions(keyword);

  Future<VideoDetail> getVideoDetail({String? bvid, int? aid}) =>
      videoApi.fetchVideoDetail(bvid: bvid, aid: aid);

  Future<VideoCommentsPage> getVideoComments({
    required int aid,
    int cursor = 0,
    int pageSize = 20,
  }) => videoApi.fetchVideoComments(
    aid: aid,
    cursor: cursor,
    pageSize: pageSize,
  );

  Future<VideoDetailBundle> getVideoDetailBundle(
    VideoReference reference, {
    int? page,
    bool forceRefresh = false,
  }) async {
    final detail = await getVideoDetail(
      bvid: reference.bvid,
      aid: reference.aid,
    );
    final cid = _cidForPage(detail, page);
    final playUrl = await audioStreams.resolve(
      bvid: detail.bvid,
      aid: detail.aid,
      cid: cid,
      forceRefresh: forceRefresh,
    );
    return VideoDetailBundle(
      detail: detail,
      playUrl: playUrl,
      selectedCid: cid,
    );
  }

  int _cidForPage(VideoDetail detail, int? page) {
    if (page == null) return detail.cid;
    for (final item in detail.pages) {
      if (item.page == page) return item.cid;
    }
    return detail.cid;
  }
}

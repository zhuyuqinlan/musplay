import 'json_utils.dart';
import 'video_summary.dart';

/// 视频搜索结果页。
class VideoSearchResult {
  const VideoSearchResult({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.numPages,
  });

  final List<VideoSummary> items;
  final int page;
  final int pageSize;
  final int total;
  final int numPages;

  bool get hasMore => page < numPages;

  factory VideoSearchResult.fromData(Map<String, dynamic> data) {
    final raw = data['result'];
    final items = <VideoSummary>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          items.add(
            VideoSummary.fromSearchJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    return VideoSearchResult(
      items: items,
      page: asInt(data['page'], fallback: 1),
      pageSize: asInt(data['pagesize'], fallback: 20),
      total: asInt(data['numResults']),
      numPages: asInt(data['numPages']),
    );
  }
}

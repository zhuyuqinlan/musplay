import 'json_utils.dart';

/// 搜索 / 列表场景下的视频摘要。
class VideoSummary {
  const VideoSummary({
    required this.bvid,
    required this.aid,
    required this.title,
    required this.author,
    required this.authorMid,
    required this.coverUrl,
    required this.durationSeconds,
    required this.description,
  });

  final String bvid;
  final int aid;
  final String title;
  final String author;
  final int authorMid;
  final String coverUrl;
  final int durationSeconds;
  final String description;

  factory VideoSummary.fromSearchJson(Map<String, dynamic> json) {
    return VideoSummary(
      bvid: asString(json['bvid']),
      aid: asInt(json['aid']),
      title: stripHtmlTags(asString(json['title'])).trim(),
      author: asString(json['author']),
      authorMid: asInt(json['mid']),
      coverUrl: normalizeBilibiliUrl(asString(json['pic'])),
      durationSeconds: parseDurationValue(json['duration']),
      description: stripHtmlTags(asString(json['description'])).trim(),
    );
  }
}

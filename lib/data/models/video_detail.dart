import 'json_utils.dart';

/// 视频分 P 信息。
class VideoPage {
  const VideoPage({
    required this.cid,
    required this.page,
    required this.part,
    required this.durationSeconds,
  });

  final int cid;
  final int page;
  final String part;
  final int durationSeconds;

  factory VideoPage.fromJson(Map<String, dynamic> json) {
    return VideoPage(
      cid: asInt(json['cid']),
      page: asInt(json['page'], fallback: 1),
      part: asString(json['part']),
      durationSeconds: asInt(json['duration']),
    );
  }
}

/// 视频详情（view 接口）。
class VideoDetail {
  const VideoDetail({
    required this.bvid,
    required this.aid,
    required this.cid,
    required this.title,
    required this.description,
    required this.coverUrl,
    required this.durationSeconds,
    required this.ownerMid,
    required this.ownerName,
    required this.ownerFace,
    required this.pubdate,
    required this.viewCount,
    required this.pages,
  });

  final String bvid;
  final int aid;
  final int cid;
  final String title;
  final String description;
  final String coverUrl;
  final int durationSeconds;
  final int ownerMid;
  final String ownerName;
  final String ownerFace;
  final int pubdate;
  final int viewCount;
  final List<VideoPage> pages;

  factory VideoDetail.fromViewData(Map<String, dynamic> data) {
    final owner = data['owner'];
    final ownerMap = owner is Map ? owner : const <String, dynamic>{};
    final stat = data['stat'];
    final statMap = stat is Map ? stat : const <String, dynamic>{};
    final rawPages = data['pages'];
    final pages = <VideoPage>[];
    if (rawPages is List) {
      for (final item in rawPages) {
        if (item is Map) {
          pages.add(VideoPage.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    final cid = asInt(data['cid']);
    if (pages.isEmpty && cid > 0) {
      pages.add(
        VideoPage(
          cid: cid,
          page: 1,
          part: asString(data['title']),
          durationSeconds: asInt(data['duration']),
        ),
      );
    }
    return VideoDetail(
      bvid: asString(data['bvid']),
      aid: asInt(data['aid']),
      cid: cid,
      title: asString(data['title']).trim(),
      description: asString(data['desc']).trim(),
      coverUrl: normalizeBilibiliUrl(asString(data['pic'])),
      durationSeconds: asInt(data['duration']),
      ownerMid: asInt(ownerMap['mid']),
      ownerName: asString(ownerMap['name']),
      ownerFace: normalizeBilibiliUrl(asString(ownerMap['face'])),
      pubdate: asInt(data['pubdate']),
      viewCount: asInt(statMap['view']),
      pages: List.unmodifiable(pages),
    );
  }
}

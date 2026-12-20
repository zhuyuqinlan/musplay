import 'json_utils.dart';
import 'video_summary.dart';

/// Bilibili 收藏夹。
class FavoriteFolder {
  const FavoriteFolder({
    required this.mediaId,
    required this.title,
    required this.mediaCount,
    required this.coverUrl,
    this.coverPath,
    this.containsVideo = false,
  });

  final int mediaId;
  final String title;
  final int mediaCount;
  final String coverUrl;

  /// 本地缓存的封面缩略图文件路径，在线加载时为 null。
  final String? coverPath;

  /// 按视频 rid 查询收藏夹列表时，该视频是否已在此收藏夹中。
  final bool containsVideo;

  FavoriteFolder copyWith({
    String? coverPath,
    int? mediaCount,
    bool? containsVideo,
  }) => FavoriteFolder(
    mediaId: mediaId,
    title: title,
    mediaCount: mediaCount ?? this.mediaCount,
    coverUrl: coverUrl,
    coverPath: coverPath ?? this.coverPath,
    containsVideo: containsVideo ?? this.containsVideo,
  );

  Map<String, dynamic> toJson() => {
    'id': mediaId,
    'title': title,
    'media_count': mediaCount,
    'cover': coverUrl,
    if (coverPath != null) 'cover_path': coverPath,
  };

  factory FavoriteFolder.fromJson(Map<String, dynamic> json) {
    final id = asInt(json['id'], fallback: asInt(json['fid']));
    final coverPath = asString(json['cover_path'] ?? json['cover_file']);
    return FavoriteFolder(
      mediaId: id,
      title: asString(json['title'], fallback: '未命名收藏夹'),
      mediaCount: asInt(json['media_count']),
      coverUrl: normalizeBilibiliUrl(
        asString(json['cover'] ?? json['cover_url']),
      ),
      coverPath: coverPath.isEmpty ? null : coverPath,
      containsVideo: asInt(json['fav_state']) == 1,
    );
  }
}

/// 收藏夹中的视频条目。
class FavoriteVideo {
  const FavoriteVideo({
    required this.aid,
    required this.bvid,
    required this.title,
    required this.author,
    required this.coverUrl,
    required this.durationSeconds,
    this.coverPath,
    this.audioPath,
  });

  final int aid;
  final String bvid;
  final String title;
  final String author;
  final String coverUrl;
  final int durationSeconds;

  /// 本地缓存的封面缩略图文件路径，在线加载时为 null。
  final String? coverPath;

  /// 本地缓存的音频文件路径，尚未缓存时为 null。
  final String? audioPath;

  FavoriteVideo copyWith({String? coverPath, String? audioPath}) =>
      FavoriteVideo(
        aid: aid,
        bvid: bvid,
        title: title,
        author: author,
        coverUrl: coverUrl,
        durationSeconds: durationSeconds,
        coverPath: coverPath ?? this.coverPath,
        audioPath: audioPath ?? this.audioPath,
      );

  Map<String, dynamic> toJson() => {
    'aid': aid,
    'bvid': bvid,
    'title': title,
    'author': author,
    'cover': coverUrl,
    'duration': durationSeconds,
    if (coverPath != null) 'cover_path': coverPath,
    if (audioPath != null) 'audio_path': audioPath,
  };

  factory FavoriteVideo.fromJson(Map<String, dynamic> json) {
    final upper = json['upper'];
    final upperMap = upper is Map ? upper : const <String, dynamic>{};
    final coverPath = asString(json['cover_path'] ?? json['cover_file']);
    final audioPath = asString(json['audio_path'] ?? json['audio_file']);
    return FavoriteVideo(
      aid: asInt(json['aid'], fallback: asInt(json['id'])),
      bvid: asString(json['bvid']),
      title: stripHtmlTags(asString(json['title'])).trim(),
      author: asString(upperMap['name'] ?? json['author'], fallback: '未知 UP 主'),
      coverUrl: normalizeBilibiliUrl(asString(json['cover'] ?? json['pic'])),
      durationSeconds: parseDurationValue(json['duration']),
      coverPath: coverPath.isEmpty ? null : coverPath,
      audioPath: audioPath.isEmpty ? null : audioPath,
    );
  }
}

/// 收藏夹条目分页结果。
class FavoriteItemsPage {
  const FavoriteItemsPage({
    required this.items,
    required this.hasMore,
    required this.title,
  });

  final List<FavoriteVideo> items;
  final bool hasMore;
  final String title;
}

/// Bilibili 观看历史条目。
class BilibiliHistoryItem {
  const BilibiliHistoryItem({
    required this.aid,
    required this.bvid,
    required this.cid,
    required this.title,
    required this.author,
    required this.coverUrl,
    required this.durationSeconds,
    required this.progressSeconds,
    required this.viewedAtSeconds,
    required this.business,
  });

  final int aid;
  final String bvid;
  final int cid;
  final String title;
  final String author;
  final String coverUrl;
  final int durationSeconds;
  final int progressSeconds;
  final int viewedAtSeconds;
  final String business;

  factory BilibiliHistoryItem.fromJson(Map<String, dynamic> json) {
    final history = json['history'];
    final historyMap = history is Map
        ? Map<String, dynamic>.from(history)
        : const <String, dynamic>{};
    final rawVideos = json['videos'];
    final videos = rawVideos is List ? rawVideos : const <dynamic>[];
    final firstVideo = videos.isNotEmpty && videos.first is Map
        ? Map<String, dynamic>.from(videos.first as Map)
        : const <String, dynamic>{};
    final progress = asInt(json['progress']);
    final business = asString(historyMap['business']);
    return BilibiliHistoryItem(
      aid: asInt(historyMap['oid'], fallback: asInt(json['aid'])),
      bvid: asString(
        historyMap['bvid'],
        fallback: asString(
          json['bvid'],
          fallback: asString(firstVideo['bvid']),
        ),
      ),
      cid: asInt(historyMap['cid'], fallback: asInt(firstVideo['cid'])),
      title: stripHtmlTags(asString(json['title'])).trim(),
      author: asString(json['author_name'], fallback: '未知 UP 主'),
      coverUrl: normalizeBilibiliUrl(
        asString(json['cover'] ?? firstVideo['pic']),
      ),
      durationSeconds: parseDurationValue(json['duration']),
      progressSeconds: progress > 0 ? progress : 0,
      viewedAtSeconds: asInt(json['view_at']),
      business: business.isEmpty ? 'archive' : business,
    );
  }
}

/// 历史记录分页结果。
class BilibiliHistoryPage {
  const BilibiliHistoryPage({
    required this.items,
    required this.nextMax,
    required this.nextViewAt,
    required this.hasMore,
  });

  final List<BilibiliHistoryItem> items;
  final int? nextMax;
  final int? nextViewAt;
  final bool hasMore;
}

/// UP 主空间投稿分页结果。
class SpaceVideoPage {
  const SpaceVideoPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
  });

  final List<VideoSummary> items;
  final int page;
  final int pageSize;
  final int total;

  bool get hasMore => items.length < total;

  factory SpaceVideoPage.fromData(Map<String, dynamic> data) {
    final list = data['list'];
    final listMap = list is Map ? list : const <String, dynamic>{};
    final rawVlist = listMap['vlist'];
    final items = <VideoSummary>[];
    if (rawVlist is List) {
      for (final item in rawVlist) {
        if (item is Map) {
          items.add(
            VideoSummary.fromSearchJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    final rawPage = data['page'];
    final pageMap = rawPage is Map ? rawPage : const <String, dynamic>{};
    return SpaceVideoPage(
      items: List.unmodifiable(items),
      page: asInt(pageMap['pn'], fallback: 1),
      pageSize: asInt(pageMap['ps'], fallback: 30),
      total: asInt(pageMap['count']),
    );
  }
}

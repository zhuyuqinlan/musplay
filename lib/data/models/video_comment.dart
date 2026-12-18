import 'json_utils.dart';

/// 视频评论（只读浏览）。
class VideoComment {
  const VideoComment({
    required this.rpid,
    required this.mid,
    required this.author,
    required this.avatarUrl,
    required this.message,
    required this.likeCount,
    required this.createdAtSeconds,
    required this.replyCount,
    this.replies = const [],
  });

  final int rpid;
  final int mid;
  final String author;
  final String avatarUrl;
  final String message;
  final int likeCount;
  final int createdAtSeconds;
  final int replyCount;

  /// 接口返回的楼中楼预览（只解析一层，仅用于浏览展示）。
  final List<VideoComment> replies;

  factory VideoComment.fromJson(
    Map<String, dynamic> json, {
    bool includeReplies = false,
  }) {
    final member = json['member'];
    final memberMap = member is Map
        ? Map<String, dynamic>.from(member)
        : const <String, dynamic>{};
    final content = json['content'];
    final contentMap = content is Map
        ? Map<String, dynamic>.from(content)
        : const <String, dynamic>{};
    final rawReplies = json['replies'];
    final replies = <VideoComment>[];
    if (includeReplies && rawReplies is List) {
      for (final item in rawReplies) {
        if (item is Map) {
          replies.add(
            VideoComment.fromJson(Map<String, dynamic>.from(item)),
          );
        }
      }
    }
    return VideoComment(
      rpid: asInt(json['rpid']),
      mid: asInt(memberMap['mid'], fallback: asInt(json['mid'])),
      author: asString(
        memberMap['uname'],
        fallback: '匿名用户',
      ),
      avatarUrl: normalizeBilibiliUrl(
        asString(memberMap['avatar'] ?? memberMap['face']),
      ),
      message: asString(contentMap['message']).trim(),
      likeCount: asInt(json['like']),
      createdAtSeconds: asInt(json['ctime']),
      replyCount: asInt(json['rcount']),
      replies: List.unmodifiable(replies),
    );
  }
}

/// 视频评论分页结果。
class VideoCommentsPage {
  const VideoCommentsPage({
    required this.items,
    required this.page,
    required this.pageSize,
    required this.total,
    required this.hasMore,
  });

  final List<VideoComment> items;
  final int page;
  final int pageSize;
  final int total;
  final bool hasMore;

  factory VideoCommentsPage.fromData(
    Map<String, dynamic> data, {
    required int page,
    required int pageSize,
  }) {
    final rawReplies = data['replies'];
    final items = <VideoComment>[];
    if (rawReplies is List) {
      for (final item in rawReplies) {
        if (item is Map) {
          items.add(
            VideoComment.fromJson(
              Map<String, dynamic>.from(item),
              includeReplies: true,
            ),
          );
        }
      }
    }
    final rawPage = data['page'];
    final pageMap = rawPage is Map
        ? Map<String, dynamic>.from(rawPage)
        : const <String, dynamic>{};
    final resolvedPage = asInt(pageMap['num'], fallback: page);
    final resolvedPageSize = asInt(pageMap['size'], fallback: pageSize);
    final count = asInt(pageMap['count'], fallback: items.length);
    final hasMore =
        items.isNotEmpty &&
        (count > 0
            ? resolvedPage * resolvedPageSize < count
            : items.length >= resolvedPageSize);
    return VideoCommentsPage(
      items: List.unmodifiable(items),
      page: resolvedPage <= 0 ? page : resolvedPage,
      pageSize: resolvedPageSize <= 0 ? pageSize : resolvedPageSize,
      total: count,
      hasMore: hasMore,
    );
  }
}

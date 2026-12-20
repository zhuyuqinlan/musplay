import 'json_utils.dart';

/// 评论内联表情（如 `[笑哭]`）。
class CommentEmote {
  const CommentEmote({required this.id, required this.text, required this.url});

  final int id;
  final String text;
  final String url;

  factory CommentEmote.fromJson(Map<String, dynamic> json) {
    return CommentEmote(
      id: asInt(json['id']),
      text: asString(json['text']),
      url: normalizeBilibiliUrl(asString(json['url'])),
    );
  }
}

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
    this.emotes = const {},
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

  /// 评论中使用的自定义表情，key 为 `[表情名]`。
  final Map<String, CommentEmote> emotes;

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
    final rawEmotes = contentMap['emote'];
    final emotes = <String, CommentEmote>{};
    if (rawEmotes is Map) {
      for (final entry in rawEmotes.entries) {
        final value = entry.value;
        if (value is! Map) continue;
        final emote = CommentEmote.fromJson(Map<String, dynamic>.from(value));
        final code = emote.text.isNotEmpty ? emote.text : entry.key.toString();
        if (code.isEmpty || emote.url.isEmpty) continue;
        emotes[code] = emote;
      }
    }
    final rawReplies = json['replies'];
    final replies = <VideoComment>[];
    if (includeReplies && rawReplies is List) {
      for (final item in rawReplies) {
        if (item is Map) {
          replies.add(VideoComment.fromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    return VideoComment(
      rpid: asInt(json['rpid']),
      mid: asInt(memberMap['mid'], fallback: asInt(json['mid'])),
      author: asString(memberMap['uname'], fallback: '匿名用户'),
      avatarUrl: normalizeBilibiliUrl(
        asString(memberMap['avatar'] ?? memberMap['face']),
      ),
      message: asString(contentMap['message']).trim(),
      likeCount: asInt(json['like']),
      createdAtSeconds: asInt(json['ctime']),
      replyCount: asInt(json['rcount']),
      emotes: Map.unmodifiable(emotes),
      replies: List.unmodifiable(replies),
    );
  }
}

/// 视频评论分页结果（游标分页）。
class VideoCommentsPage {
  const VideoCommentsPage({
    required this.items,
    required this.total,
    required this.hasMore,
    required this.nextCursor,
  });

  final List<VideoComment> items;
  final int total;
  final bool hasMore;

  /// 下一页游标（`/x/v2/reply/main` 的 `cursor.next`）。
  final int nextCursor;

  factory VideoCommentsPage.fromData(
    Map<String, dynamic> data, {
    int fallbackCursor = 0,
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
    final rawCursor = data['cursor'];
    final hasCursor = rawCursor is Map;
    final cursorMap = rawCursor is Map
        ? Map<String, dynamic>.from(rawCursor)
        : const <String, dynamic>{};
    final rawPage = data['page'];
    final pageMap = rawPage is Map
        ? Map<String, dynamic>.from(rawPage)
        : const <String, dynamic>{};
    final total = hasCursor
        ? asInt(cursorMap['all_count'], fallback: items.length)
        : asInt(pageMap['count'], fallback: items.length);
    final nextCursor = hasCursor
        ? asInt(cursorMap['next'], fallback: fallbackCursor)
        : fallbackCursor;
    final bool hasMore;
    if (items.isEmpty) {
      hasMore = false;
    } else if (hasCursor) {
      hasMore = cursorMap['is_end'] != true;
    } else {
      final resolvedPage = asInt(pageMap['num'], fallback: 1);
      final resolvedPageSize = asInt(pageMap['size'], fallback: items.length);
      hasMore = total > 0
          ? resolvedPage * resolvedPageSize < total
          : items.length >= resolvedPageSize;
    }
    return VideoCommentsPage(
      items: List.unmodifiable(items),
      total: total,
      hasMore: hasMore,
      nextCursor: nextCursor,
    );
  }
}

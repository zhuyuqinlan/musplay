import '../../../data/models/video_comment.dart';

/// 评论正文片段：普通文本或 B 站自定义表情。
sealed class CommentMessagePart {
  const CommentMessagePart();
}

/// 普通文本（可包含 Unicode Emoji）。
final class CommentTextPart extends CommentMessagePart {
  const CommentTextPart(this.text);

  final String text;
}

/// B 站自定义表情（如 `[笑哭]`）。
final class CommentEmotePart extends CommentMessagePart {
  const CommentEmotePart({required this.code, required this.emote});

  final String code;
  final CommentEmote emote;
}

/// 将评论正文按自定义表情代码切分为文本与表情片段。
///
/// 未有对应表情资源的 `[...]` 文本保持原样；Unicode Emoji 留在文本片段中。
List<CommentMessagePart> parseCommentMessage(
  String message,
  Map<String, CommentEmote> emotes,
) {
  if (message.isEmpty) return const [];
  if (emotes.isEmpty) return [CommentTextPart(message)];

  final codes = emotes.keys.where((code) => code.isNotEmpty).toList()
    ..sort((a, b) => b.length.compareTo(a.length));
  if (codes.isEmpty) return [CommentTextPart(message)];

  final pattern = RegExp(codes.map(RegExp.escape).join('|'));
  final parts = <CommentMessagePart>[];
  var cursor = 0;
  for (final match in pattern.allMatches(message)) {
    if (match.start > cursor) {
      parts.add(CommentTextPart(message.substring(cursor, match.start)));
    }
    final code = match.group(0)!;
    final emote = emotes[code];
    if (emote == null) {
      parts.add(CommentTextPart(code));
    } else {
      parts.add(CommentEmotePart(code: code, emote: emote));
    }
    cursor = match.end;
  }
  if (cursor < message.length) {
    parts.add(CommentTextPart(message.substring(cursor)));
  }
  return List.unmodifiable(parts);
}

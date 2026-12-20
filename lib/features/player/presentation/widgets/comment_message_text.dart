import 'package:material_ui/material_ui.dart';

import '../../../../core/constants/bilibili_constants.dart';
import '../../../../data/models/video_comment.dart';
import '../../domain/comment_message.dart';

/// 评论文本：支持 B 站自定义表情图片与 Unicode Emoji 混排。
class CommentMessageText extends StatelessWidget {
  const CommentMessageText({
    super.key,
    required this.message,
    required this.emotes,
    this.style,
  });

  final String message;
  final Map<String, CommentEmote> emotes;
  final TextStyle? style;

  static const List<String> _emojiFontFallback = [
    'Noto Color Emoji',
    'Segoe UI Emoji',
    'Apple Color Emoji',
  ];

  @override
  Widget build(BuildContext context) {
    final parts = parseCommentMessage(message, emotes);
    final fontSize = style?.fontSize ?? 14;
    final emoteSize = fontSize * 1.45;
    return Text.rich(
      TextSpan(
        style: style?.copyWith(fontFamilyFallback: _emojiFontFallback),
        children: [
          for (final part in parts)
            if (part is CommentEmotePart)
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 1.5),
                  child: _CommentEmoteImage(emote: part.emote, size: emoteSize),
                ),
              )
            else if (part is CommentTextPart)
              TextSpan(text: part.text),
        ],
      ),
    );
  }
}

class _CommentEmoteImage extends StatelessWidget {
  const _CommentEmoteImage({required this.emote, required this.size});

  final CommentEmote emote;
  final double size;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final fallback = Text(
      emote.text,
      style: TextStyle(
        fontSize: size * 0.6,
        color: colorScheme.onSurfaceVariant,
        height: 1,
      ),
    );
    if (emote.url.isEmpty) return fallback;
    final cacheSize = (size * MediaQuery.devicePixelRatioOf(context)).ceil();
    return Semantics(
      label: emote.text,
      child: SizedBox(
        width: size,
        height: size,
        child: Image.network(
          emote.url,
          fit: BoxFit.contain,
          headers: BilibiliConstants.streamHeaders,
          cacheWidth: cacheSize,
          cacheHeight: cacheSize,
          gaplessPlayback: true,
          errorBuilder: (context, error, stackTrace) => Center(child: fallback),
          loadingBuilder: (context, child, loadingProgress) {
            if (loadingProgress == null) return child;
            return Center(
              child: Container(
                width: size * 0.55,
                height: size * 0.55,
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

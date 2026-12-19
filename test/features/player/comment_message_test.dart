import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/data/models/video_comment.dart';
import 'package:musplay/features/player/domain/comment_message.dart';

void main() {
  test('解析评论内联表情映射与楼中楼表情资源', () {
    final comment = VideoComment.fromJson({
      'rpid': 1,
      'ctime': 1700000000,
      'member': {'mid': 42, 'uname': '用户A'},
      'content': {
        'message': '开心 [笑哭]',
        'emote': {
          '[笑哭]': {
            'id': 509,
            'text': '[笑哭]',
            'url': '//i0.hdslb.com/bfs/emote/c3043ba94babf824dea03ce500d0e73763bf4f40.png',
          },
        },
      },
      'replies': [
        {
          'rpid': 2,
          'ctime': 1700000100,
          'member': {'mid': 43, 'uname': '用户B'},
          'content': {
            'message': '[doge] 好',
            'emote': {
              '[doge]': {
                'id': 100,
                'text': '[doge]',
                'url': 'http://i0.hdslb.com/bfs/emote/doge.png',
              },
            },
          },
        },
      ],
    }, includeReplies: true);

    expect(comment.emotes['[笑哭]']?.id, 509);
    expect(
      comment.emotes['[笑哭]']?.url,
      'https://i0.hdslb.com/bfs/emote/c3043ba94babf824dea03ce500d0e73763bf4f40.png',
    );
    expect(comment.replies.single.emotes['[doge]']?.text, '[doge]');
    expect(
      comment.replies.single.emotes['[doge]']?.url,
      'https://i0.hdslb.com/bfs/emote/doge.png',
    );
  });

  test('评论正文按自定义表情切分并保留 Unicode Emoji 与未知方括号文本', () {
    const emote = CommentEmote(
      id: 509,
      text: '[笑哭]',
      url: 'https://i0.hdslb.com/bfs/emote/emoji.png',
    );

    final parts = parseCommentMessage('你好 [笑哭] 😂 [不存在] [笑哭]', const {
      '[笑哭]': emote,
    });

    expect(parts, hasLength(4));
    expect((parts[0] as CommentTextPart).text, '你好 ');
    expect((parts[1] as CommentEmotePart).code, '[笑哭]');
    expect((parts[2] as CommentTextPart).text, ' 😂 [不存在] ');
    expect((parts[3] as CommentEmotePart).emote.url, emote.url);
  });

  test('相似表情代码优先匹配较长者', () {
    const short = CommentEmote(id: 1, text: '[笑]', url: 'https://x/s.png');
    const long = CommentEmote(id: 2, text: '[笑哭]', url: 'https://x/l.png');

    final parts = parseCommentMessage('看 [笑哭]', const {
      '[笑]': short,
      '[笑哭]': long,
    });

    expect(parts, hasLength(2));
    expect((parts[0] as CommentTextPart).text, '看 ');
    expect((parts[1] as CommentEmotePart).code, '[笑哭]');
    expect((parts[1] as CommentEmotePart).emote.id, 2);
  });
}

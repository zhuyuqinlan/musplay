import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/cookie_store.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/services/video_api.dart';

ResponseBody _json(Map<String, dynamic> body) => ResponseBody.fromString(
  jsonEncode(body),
  200,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('视频评论接口解析评论、楼中楼预览与游标分页参数', () async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/x/v2/reply/main') {
        return _json({
          'code': 0,
          'data': {
            'cursor': {'is_end': false, 'next': 12, 'all_count': 5},
            'replies': [
              {
                'rpid': 1001,
                'ctime': 1700000000,
                'like': 12,
                'rcount': 2,
                'member': {
                  'mid': 42,
                  'uname': '测试用户',
                  'avatar': '//i0.hdslb.com/avatar.jpg',
                },
                'content': {'message': '好听'},
                'replies': [
                  {
                    'rpid': 1002,
                    'ctime': 1700000100,
                    'like': 1,
                    'member': {'mid': 43, 'uname': '回复用户'},
                    'content': {'message': '确实'},
                  },
                ],
              },
            ],
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });
    final client = BilibiliApiClient(
      dio: createBilibiliDio(adapter: adapter),
      cookieStore: CookieStore(MemoryKeyValueStore()),
    );
    final api = VideoApi(client);

    final page = await api.fetchVideoComments(
      aid: 170001,
      cursor: 10,
      pageSize: 2,
    );

    expect(page.total, 5);
    expect(page.hasMore, isTrue);
    expect(page.nextCursor, 12);
    expect(page.items, hasLength(1));
    final comment = page.items.single;
    expect(comment.rpid, 1001);
    expect(comment.author, '测试用户');
    expect(comment.avatarUrl, 'https://i0.hdslb.com/avatar.jpg');
    expect(comment.message, '好听');
    expect(comment.likeCount, 12);
    expect(comment.createdAtSeconds, 1700000000);
    expect(comment.replyCount, 2);
    expect(comment.replies.single.author, '回复用户');
    expect(comment.replies.single.message, '确实');
    expect(comment.replies.single.replies, isEmpty);

    final request = adapter.requests.single;
    expect(request.uri.path, '/x/v2/reply/main');
    expect(request.queryParameters['type'], 1);
    expect(request.queryParameters['oid'], 170001);
    expect(request.queryParameters['mode'], 3);
    expect(request.queryParameters['next'], 10);
    expect(request.queryParameters['ps'], 2);
  });

  test('视频评论为空时 hasMore 为 false', () async {
    final adapter = _FakeAdapter((options) {
      return _json({
        'code': 0,
        'data': {
          'cursor': {'is_end': true, 'next': 0, 'all_count': 0},
          'replies': null,
        },
      });
    });
    final client = BilibiliApiClient(
      dio: createBilibiliDio(adapter: adapter),
      cookieStore: CookieStore(MemoryKeyValueStore()),
    );
    final page = await VideoApi(client).fetchVideoComments(aid: 170001);
    expect(page.items, isEmpty);
    expect(page.total, 0);
    expect(page.hasMore, isFalse);
  });
}

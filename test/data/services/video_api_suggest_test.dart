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
  test('搜索候选词接口使用官网 suggest 域名并解析高亮片段', () async {
    final adapter = _FakeAdapter((options) {
      return _json({
        'code': 0,
        'result': {
          'tag': [
            {
              'value': '周杰伦歌曲全集',
              'term': '周杰伦歌曲全集',
              'name': '<em class="suggest_high_light">周杰伦</em>歌曲全集',
            },
            {
              'value': '周杰伦演唱会',
              'term': '周杰伦演唱会',
              'name': '<em class="suggest_high_light">周杰伦</em>演唱会',
            },
          ],
        },
      });
    });
    final client = BilibiliApiClient(
      dio: createBilibiliDio(adapter: adapter),
      cookieStore: CookieStore(MemoryKeyValueStore()),
    );

    final suggestions = await VideoApi(client).fetchSearchSuggestions(' 周杰伦 ');

    expect(suggestions, hasLength(2));
    expect(suggestions.first.value, '周杰伦歌曲全集');
    expect(suggestions.first.segments.first.text, '周杰伦');
    expect(suggestions.first.segments.first.highlighted, isTrue);
    expect(suggestions.last.value, '周杰伦演唱会');

    final request = adapter.requests.single;
    expect(request.uri.host, 's.search.bilibili.com');
    expect(request.uri.path, '/main/suggest');
    expect(request.queryParameters['term'], '周杰伦');
    expect(request.queryParameters['main_ver'], 'v1');
  });

  test('搜索候选词为空时直接返回空列表且不发起请求', () async {
    final adapter = _FakeAdapter((options) {
      return _json({
        'code': 0,
        'result': {'tag': []},
      });
    });
    final client = BilibiliApiClient(
      dio: createBilibiliDio(adapter: adapter),
      cookieStore: CookieStore(MemoryKeyValueStore()),
    );

    final suggestions = await VideoApi(client).fetchSearchSuggestions('   ');

    expect(suggestions, isEmpty);
    expect(adapter.requests, isEmpty);
  });

  test('搜索候选词接口返回异常结构时安全返回空列表', () async {
    final adapter = _FakeAdapter((options) {
      return _json({'code': 0, 'result': null});
    });
    final client = BilibiliApiClient(
      dio: createBilibiliDio(adapter: adapter),
      cookieStore: CookieStore(MemoryKeyValueStore()),
    );

    final suggestions = await VideoApi(client).fetchSearchSuggestions('周杰伦');

    expect(suggestions, isEmpty);
  });
}

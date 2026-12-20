import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/cookie_store.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/services/user_content_api.dart';

ResponseBody _json(
  Map<String, dynamic> body, {
  int statusCode = 200,
  Map<String, List<String>> headers = const {},
}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...headers,
    },
  );
}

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
  test('收藏夹、收藏与观看历史解析和请求参数', () async {
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': -101,
          'message': '账号未登录',
          'data': {
            'isLogin': false,
            'wbi_img': {
              'img_url':
                  'https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png',
              'sub_url':
                  'https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png',
            },
          },
        });
      }
      if (path == '/x/space/wbi/arc/search') {
        return _json({
          'code': 0,
          'data': {
            'list': {
              'vlist': [
                {
                  'aid': 170010,
                  'bvid': 'BV1xx411c7mE',
                  'title': '<em>空间投稿</em>',
                  'pic': '//i0.hdslb.com/space.jpg',
                  'duration': 90,
                  'author': '空间 UP 主',
                  'mid': 99,
                },
              ],
            },
            'page': {'pn': 1, 'ps': 30, 'count': 1},
          },
        });
      }
      if (path == '/x/v3/fav/folder/created/list-all') {
        final rid = '${options.queryParameters['rid'] ?? ''}';
        return _json({
          'code': 0,
          'data': {
            'count': 1,
            'list': [
              {
                'id': 100,
                'fid': 100,
                'title': '默认收藏夹',
                'media_count': 2,
                'cover': '//i0.hdslb.com/folder.jpg',
                'fav_state': rid == '170001' ? 1 : 0,
              },
            ],
          },
        });
      }
      if (path == '/x/v3/fav/resource/list') {
        return _json({
          'code': 0,
          'data': {
            'info': {'title': '默认收藏夹'},
            'has_more': true,
            'medias': [
              {
                'aid': 170001,
                'bvid': 'BV1xx411c7mD',
                'title': '<em>晴天</em>',
                'cover': '//i0.hdslb.com/cover.jpg',
                'duration': 242,
                'upper': {'mid': 99, 'name': '音乐 UP 主'},
              },
            ],
          },
        });
      }
      if (path == '/x/v3/fav/resource/deal') {
        return _json({'code': 0, 'data': {}});
      }
      if (path == '/x/web-interface/history/cursor') {
        return _json({
          'code': 0,
          'data': {
            'cursor': {'max': 1234, 'view_at': 1700000000, 'business': 'archive'},
            'list': [
              {
                'title': '历史视频',
                'cover': '//i0.hdslb.com/history.jpg',
                'author_name': '历史 UP 主',
                'view_at': 1700000123,
                'duration': 300,
                'progress': 60,
                'history': {
                  'oid': 170001,
                  'bvid': 'BV1xx411c7mD',
                  'cid': 1001,
                  'business': 'archive',
                },
              },
            ],
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    final store = CookieStore(MemoryKeyValueStore());
    await store.setCookie('bili_jct', 'csrf-token');
    final client = BilibiliApiClient(
      dio: createBilibiliDio(adapter: adapter),
      cookieStore: store,
    );
    final api = UserContentApi(client);

    final folders = await api.fetchFavoriteFolders(mid: 42);
    expect(folders.single.mediaId, 100);
    expect(folders.single.title, '默认收藏夹');
    expect(folders.single.coverUrl, 'https://i0.hdslb.com/folder.jpg');
    expect(folders.single.containsVideo, isFalse);

    final foldersForVideo = await api.fetchFavoriteFolders(
      mid: 42,
      aid: 170001,
    );
    expect(foldersForVideo.single.containsVideo, isTrue);

    final page = await api.fetchFavoriteItems(mediaId: 100, page: 2);
    expect(page.title, '默认收藏夹');
    expect(page.hasMore, isTrue);
    expect(page.items.single.title, '晴天');
    expect(page.items.single.author, '音乐 UP 主');
    expect(page.items.single.durationSeconds, 242);

    await api.addFavorite(aid: 170001, mediaIds: [100]);
    await api.removeFavorite(aid: 170002, mediaId: 100);

    final space = await api.fetchSpaceVideos(mid: 99);
    expect(space.items.single.title, '空间投稿');
    expect(space.items.single.bvid, 'BV1xx411c7mE');
    expect(space.items.single.author, '空间 UP 主');
    expect(space.hasMore, isFalse);

    final history = await api.fetchHistory(cursorMax: 99, cursorViewAt: 88, pageSize: 1);
    expect(history.items.single.bvid, 'BV1xx411c7mD');
    expect(history.items.single.aid, 170001);
    expect(history.items.single.progressSeconds, 60);
    expect(history.nextMax, 1234);
    expect(history.hasMore, isTrue);

    final folderRequest = adapter.requests.firstWhere(
      (r) => r.uri.path == '/x/v3/fav/folder/created/list-all',
    );
    expect(folderRequest.queryParameters['up_mid'], 42);
    expect(folderRequest.queryParameters['rid'], isNull);
    final membershipRequest = adapter.requests.firstWhere(
      (r) =>
          r.uri.path == '/x/v3/fav/folder/created/list-all' &&
          '${r.queryParameters['rid']}' == '170001',
    );
    expect('${membershipRequest.queryParameters['type']}', '2');
    final itemsRequest = adapter.requests.firstWhere(
      (r) => r.uri.path == '/x/v3/fav/resource/list',
    );
    expect(itemsRequest.queryParameters['media_id'], 100);
    expect(itemsRequest.queryParameters['pn'], 2);
    final favoriteRequests = adapter.requests
        .where((r) => r.uri.path == '/x/v3/fav/resource/deal')
        .toList();
    expect(favoriteRequests, hasLength(2));
    final favoriteRequest = favoriteRequests.first;
    expect(favoriteRequest.method, 'POST');
    expect(favoriteRequest.data['rid'], 170001);
    expect(favoriteRequest.data['type'], 2);
    expect(favoriteRequest.data['add_media_ids'], '100');
    expect(favoriteRequest.data['del_media_ids'], '');
    expect(favoriteRequest.data['csrf'], 'csrf-token');
    expect(favoriteRequest.headers['Cookie'], contains('bili_jct=csrf-token'));
    final removeRequest = favoriteRequests.last;
    expect(removeRequest.method, 'POST');
    expect(removeRequest.data['rid'], 170002);
    expect(removeRequest.data['type'], 2);
    expect(removeRequest.data['add_media_ids'], '');
    expect(removeRequest.data['del_media_ids'], '100');
    expect(removeRequest.data['csrf'], 'csrf-token');
    final spaceRequest = adapter.requests.firstWhere(
      (r) => r.uri.path == '/x/space/wbi/arc/search',
    );
    expect(spaceRequest.queryParameters['mid'], '99');
    expect(spaceRequest.queryParameters['w_rid'], isNotNull);
    final historyRequest = adapter.requests.firstWhere(
      (r) => r.uri.path == '/x/web-interface/history/cursor',
    );
    expect(historyRequest.queryParameters['max'], 99);
    expect(historyRequest.queryParameters['view_at'], 88);
    expect(historyRequest.queryParameters['business'], 'archive');
  });
}

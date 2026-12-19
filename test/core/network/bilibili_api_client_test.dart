import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/bilibili_exception.dart';
import 'package:musplay/core/network/cookie_store.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/models/auth_state.dart';
import 'package:musplay/data/models/qr_login.dart';
import 'package:musplay/data/repositories/auth_repository.dart';
import 'package:musplay/data/services/auth_api.dart';
import 'package:musplay/data/services/video_api.dart';

const _imgUrl =
    'https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png';
const _subUrl =
    'https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png';

ResponseBody _jsonBody(
  Map<String, dynamic> body, {
  int statusCode = 200,
  Map<String, List<String>>? headers,
}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    statusCode,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...?headers,
    },
  );
}

Map<String, dynamic> _navNotLoggedIn() => {
  'code': -101,
  'message': '账号未登录',
  'data': {
    'isLogin': false,
    'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
  },
};

Map<String, dynamic> _searchData() => {
  'code': 0,
  'message': '0',
  'data': {
    'page': 1,
    'pagesize': 20,
    'numResults': 1,
    'numPages': 1,
    'result': [
      {
        'bvid': 'BV1xx411c7mD',
        'aid': 170001,
        'title': '<em class="keyword">周杰伦</em> 晴天',
        'author': 'UP 主',
        'mid': 99,
        'pic': '//i0.hdslb.com/cover.jpg',
        'duration': '4:02',
      },
    ],
  },
};

void main() {
  group('BilibiliApiClient', () {
    test('搜索前获取 buvid3、WBI 密钥并正确签名', () async {
      final adapter = _FakeAdapter((options) {
        final path = options.uri.path;
        if (path == '/x/frontend/finger/spi') {
          return _jsonBody({
            'code': 0,
            'data': {'b_3': 'buvid3-value', 'b_4': 'buvid4-value'},
          });
        }
        if (path == '/x/web-interface/nav') return _jsonBody(_navNotLoggedIn());
        if (path == '/x/web-interface/wbi/search/type') {
          return _jsonBody(_searchData());
        }
        return _jsonBody({'code': -404, 'message': 'not found'});
      });
      final cookieStore = CookieStore(MemoryKeyValueStore());
      final client = BilibiliApiClient(
        dio: createBilibiliDio(adapter: adapter),
        cookieStore: cookieStore,
      );
      final result = await VideoApi(client).searchVideos('周杰伦');

      expect(result.items.single.title, '周杰伦 晴天');
      expect(adapter.requests.map((r) => r.uri.path).toList(), [
        '/x/frontend/finger/spi',
        '/x/web-interface/nav',
        '/x/web-interface/wbi/search/type',
      ]);

      final searchRequest = adapter.requests.last;
      expect(searchRequest.queryParameters['search_type'], 'video');
      expect(searchRequest.queryParameters['keyword'], '周杰伦');
      expect(searchRequest.queryParameters['wts'], isNotNull);
      expect((searchRequest.queryParameters['w_rid'] as String).length, 32);
      expect(searchRequest.headers['Cookie'], contains('buvid3=buvid3-value'));
    });

    test('遇到 -352 时刷新 WBI 密钥并重试一次', () async {
      var navCalls = 0;
      var searchCalls = 0;
      final adapter = _FakeAdapter((options) {
        final path = options.uri.path;
        if (path == '/x/frontend/finger/spi') {
          return _jsonBody({
            'code': 0,
            'data': {'b_3': 'buvid3-value', 'b_4': 'buvid4-value'},
          });
        }
        if (path == '/x/web-interface/nav') {
          navCalls++;
          final keys = navCalls == 1
              ? [_imgUrl, _subUrl]
              : [
                  'https://i0.hdslb.com/bfs/wbi/aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa.png',
                  'https://i0.hdslb.com/bfs/wbi/bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb.png',
                ];
          return _jsonBody({
            'code': -101,
            'message': '账号未登录',
            'data': {
              'wbi_img': {'img_url': keys[0], 'sub_url': keys[1]},
            },
          });
        }
        if (path == '/x/web-interface/wbi/search/type') {
          searchCalls++;
          if (searchCalls == 1) {
            return _jsonBody({'code': -352, 'message': '风控校验失败'});
          }
          return _jsonBody(_searchData());
        }
        return _jsonBody({'code': -404, 'message': 'not found'});
      });
      final client = BilibiliApiClient(
        dio: createBilibiliDio(adapter: adapter),
        cookieStore: CookieStore(MemoryKeyValueStore()),
      );
      final result = await VideoApi(client).searchVideos('周杰伦');

      expect(navCalls, 2);
      expect(searchCalls, 2);
      expect(result.items, hasLength(1));
    });

    test('视频详情在 wbi/view 失败时回退到 /x/web-interface/view', () async {
      final adapter = _FakeAdapter((options) {
        final path = options.uri.path;
        if (path == '/x/web-interface/nav') return _jsonBody(_navNotLoggedIn());
        if (path == '/x/web-interface/wbi/view') {
          return _jsonBody({'code': -400, 'message': '请求错误'});
        }
        if (path == '/x/web-interface/view') {
          return _jsonBody({
            'code': 0,
            'data': {
              'bvid': 'BV1xx411c7mD',
              'aid': 170001,
              'cid': 1001,
              'title': '测试视频',
              'desc': '',
              'pic': '//i0.hdslb.com/cover.jpg',
              'duration': 120,
              'owner': {'mid': 1, 'name': 'UP', 'face': ''},
              'stat': {'view': 10},
              'pages': [],
            },
          });
        }
        return _jsonBody({'code': -404, 'message': 'not found'});
      });
      final client = BilibiliApiClient(
        dio: createBilibiliDio(adapter: adapter),
        cookieStore: CookieStore(MemoryKeyValueStore()),
      );
      final detail = await VideoApi(client)
          .fetchVideoDetail(bvid: 'BV1xx411c7mD');
      expect(detail.title, '测试视频');
      expect(detail.pages.single.cid, 1001);
    });
  });

  group('二维码登录与登录态', () {
    test('轮询成功时保存 Set-Cookie、refresh_token 并补充 buvid', () async {
      final adapter = _FakeAdapter((options) {
        final path = options.uri.path;
        if (path == '/x/passport-login/web/qrcode/poll') {
          return _jsonBody(
            {
              'code': 0,
              'data': {
                'code': 0,
                'message': '',
                'refresh_token': 'refresh-token-1',
                'url':
                    'https://passport.biligame.com/crossDomain'
                    '?SESSDATA=from%2Curl&bili_jct=csrf-url&DedeUserID=42',
              },
            },
            headers: {
              'set-cookie': [
                'SESSDATA=from%2Cheader; Domain=.bilibili.com; Path=/; HttpOnly',
              ],
            },
          );
        }
        if (path == '/x/frontend/finger/spi') {
          return _jsonBody({
            'code': 0,
            'data': {'b_3': 'b3-value', 'b_4': 'b4-value'},
          });
        }
        return _jsonBody({'code': -404, 'message': 'not found'});
      });
      final secureStore = MemoryKeyValueStore();
      final cookieStore = CookieStore(secureStore);
      final client = BilibiliApiClient(
        dio: createBilibiliDio(adapter: adapter),
        cookieStore: cookieStore,
      );
      final repository = AuthRepository(
        api: AuthApi(client),
        secureStore: secureStore,
      );

      final result = await repository.pollQrLogin('key-123');

      expect(result.status, QrPollStatus.success);
      expect(cookieStore.hasSessionCookie, isTrue);
      expect(cookieStore.valueOf('bili_jct'), 'csrf-url');
      expect(cookieStore.valueOf('DedeUserID'), '42');
      expect(cookieStore.valueOf('buvid3'), 'b3-value');
      expect(
        await secureStore.read('bilibili.refresh_token'),
        'refresh-token-1',
      );
    });

    test('轮询中间状态不会被当作错误抛出', () async {
      final adapter = _FakeAdapter((options) {
        return _jsonBody({
          'code': 0,
          'data': {
            'code': 86090,
            'message': '已扫码未确认',
            'url': '',
            'refresh_token': '',
          },
        });
      });
      final client = BilibiliApiClient(
        dio: createBilibiliDio(adapter: adapter),
        cookieStore: CookieStore(MemoryKeyValueStore()),
      );
      final result = await AuthApi(client).pollQrCode('key-123');
      expect(result.status, QrPollStatus.scannedNotConfirmed);
    });

    test('restoreSession 根据 nav 返回登录、过期与未登录状态', () async {
      var navResponse = <String, dynamic>{
        'code': 0,
        'data': {
          'isLogin': true,
          'mid': 100,
          'uname': '测试用户',
          'face': '//i0.hdslb.com/face.jpg',
          'level_info': {'current_level': 5},
          'vipStatus': 1,
          'vipType': 2,
        },
      };
      final adapter = _FakeAdapter((options) => _jsonBody(navResponse));
      final cookieStore = CookieStore(MemoryKeyValueStore());
      final client = BilibiliApiClient(
        dio: createBilibiliDio(adapter: adapter),
        cookieStore: cookieStore,
      );
      final repository = AuthRepository(
        api: AuthApi(client),
        secureStore: MemoryKeyValueStore(),
      );

      expect(await repository.restoreSession(), isA<AuthLoggedOut>());
      expect(adapter.requests, isEmpty);

      await cookieStore.setCookie('SESSDATA', 'session');
      final loggedIn = await repository.restoreSession();
      expect(loggedIn, isA<AuthLoggedIn>());
      final user = (loggedIn as AuthLoggedIn).user;
      expect(user.uname, '测试用户');
      expect(user.level, 5);
      expect(user.isVip, isTrue);
      expect(user.face, 'https://i0.hdslb.com/face.jpg');

      navResponse = {
        'code': -101,
        'message': '账号未登录',
        'data': {'isLogin': false},
      };
      expect(await repository.restoreSession(), isA<AuthExpired>());
    });

    test('restoreSession 断网时回退到上次保存的用户资料，退出登录后清除', () async {
      final secureStore = MemoryKeyValueStore();
      final cookieStore = CookieStore(secureStore);
      await cookieStore.setCookie('SESSDATA', 'session');
      final onlineAdapter = _FakeAdapter(
        (options) => _jsonBody({
          'code': 0,
          'data': {
            'isLogin': true,
            'mid': 100,
            'uname': '离线用户',
            'face': '',
            'level_info': {'current_level': 4},
            'vipStatus': 0,
            'vipType': 0,
          },
        }),
      );
      final repository = AuthRepository(
        api: AuthApi(
          BilibiliApiClient(
            dio: createBilibiliDio(adapter: onlineAdapter),
            cookieStore: cookieStore,
          ),
        ),
        secureStore: secureStore,
      );
      expect(await repository.restoreSession(), isA<AuthLoggedIn>());

      final offlineAdapter = _FakeAdapter(
        (options) => throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      );
      final offlineRepository = AuthRepository(
        api: AuthApi(
          BilibiliApiClient(
            dio: createBilibiliDio(adapter: offlineAdapter),
            cookieStore: CookieStore(secureStore),
          ),
        ),
        secureStore: secureStore,
      );
      final cached = await offlineRepository.restoreSession();
      expect(cached, isA<AuthLoggedIn>());
      expect((cached as AuthLoggedIn).user.uname, '离线用户');

      await offlineRepository.logout();
      final cookieAfter = CookieStore(secureStore);
      await cookieAfter.setCookie('SESSDATA', 'session');
      final nextRepository = AuthRepository(
        api: AuthApi(
          BilibiliApiClient(
            dio: createBilibiliDio(adapter: offlineAdapter),
            cookieStore: cookieAfter,
          ),
        ),
        secureStore: secureStore,
      );
      expect(
        () => nextRepository.restoreSession(),
        throwsA(isA<BilibiliNetworkException>()),
      );
    });
  });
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

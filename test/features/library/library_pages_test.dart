import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/app_paths.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/data_providers.dart';
import 'package:musplay/features/favorites/application/favorite_visibility_controller.dart';
import 'package:musplay/features/favorites/application/favorites_controller.dart';
import 'package:musplay/features/favorites/presentation/favorites_page.dart';
import 'package:musplay/features/history/presentation/history_page.dart';
import 'package:musplay/features/player/application/player_providers.dart';
import 'package:musplay/features/settings/presentation/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/test_playback.dart';

const _imgUrl =
    'https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png';
const _subUrl =
    'https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png';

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

Future<ProviderContainer> _pumpPage(
  WidgetTester tester,
  Widget page, {
  Map<String, Object> initial = const {},
  SharedPreferences? preferences,
  SecureKeyValueStore? secureStore,
  Dio? dio,
}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  var prefs = preferences;
  if (prefs == null) {
    SharedPreferences.setMockInitialValues(initial);
    prefs = await SharedPreferences.getInstance();
  }
  final storagePaths = AppStoragePaths(
    Directory.systemTemp.createTempSync('musplay-pages-'),
  );
  addTearDown(() {
    if (storagePaths.rootDirectory.existsSync()) {
      storagePaths.rootDirectory.deleteSync(recursive: true);
    }
  });
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      appStoragePathsProvider.overrideWithValue(storagePaths),
      secureKeyValueStoreProvider.overrideWithValue(
        secureStore ?? MemoryKeyValueStore(),
      ),
      if (dio != null) dioProvider.overrideWithValue(dio),
      playbackCoordinatorProvider.overrideWith((ref) {
        final coordinator = createTestPlaybackCoordinator();
        ref.onDispose(coordinator.dispose);
        return coordinator;
      }),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        locale: const Locale('zh', 'CN'),
        supportedLocales: const [Locale('zh', 'CN'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Scaffold(body: page),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

void main() {
  testWidgets('收藏夹页不再展示本地收藏与稍后再看', (tester) async {
    await _pumpPage(tester, const FavoritesPage());
    expect(find.text('收藏夹'), findsWidgets);
    expect(find.text('本地收藏'), findsNothing);
    expect(find.text('稍后再看'), findsNothing);
    expect(find.text('登录后查看 Bilibili 收藏夹'), findsOneWidget);
  });

  testWidgets('已登录时收藏夹与 Bilibili 历史加载展示', (tester) async {
    final secureStore = MemoryKeyValueStore();
    await secureStore.write(
      'bilibili.cookies',
      jsonEncode([
        {
          'name': 'SESSDATA',
          'value': 'sess',
          'domain': 'bilibili.com',
          'hostOnly': false,
        },
      ]),
    );
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': 0,
          'data': {
            'isLogin': true,
            'mid': 42,
            'uname': '测试用户',
            'face': '',
            'level_info': {'current_level': 5},
            'vipStatus': 1,
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (path == '/x/v3/fav/folder/created/list-all') {
        return _json({
          'code': 0,
          'data': {
            'list': [
              {'id': 100, 'title': '默认收藏夹', 'media_count': 1},
            ],
          },
        });
      }
      if (path == '/x/v3/fav/resource/list') {
        return _json({
          'code': 0,
          'data': {
            'info': {'title': '默认收藏夹'},
            'has_more': false,
            'medias': [
              {
                'aid': 170001,
                'bvid': 'BV1xx411c7mD',
                'title': '收藏的视频',
                'duration': 242,
                'upper': {'mid': 1, 'name': 'UP 主'},
              },
            ],
          },
        });
      }
      if (path == '/x/web-interface/history/cursor') {
        return _json({
          'code': 0,
          'data': {
            'cursor': {'max': 0, 'view_at': 0},
            'list': [
              {
                'title': '历史视频',
                'author_name': 'UP 主',
                'duration': 120,
                'view_at': 1700000000,
                'history': {
                  'oid': 170003,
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
    final dio = createBilibiliDio(adapter: adapter);

    final favoritesContainer = await _pumpPage(
      tester,
      const FavoritesPage(),
      secureStore: secureStore,
      dio: dio,
    );
    expect(find.textContaining('默认收藏夹'), findsOneWidget);
    expect(find.text('收藏的视频'), findsOneWidget);
    favoritesContainer.dispose();

    await _pumpPage(
      tester,
      const HistoryPage(),
      secureStore: secureStore,
      dio: dio,
    );
    await tester.tap(find.text('Bilibili 历史'));
    await tester.pumpAndSettle();
    expect(find.text('历史视频'), findsOneWidget);
  });

  testWidgets('收藏夹条目可移出当前收藏夹并同步本地快照', (tester) async {
    final secureStore = MemoryKeyValueStore();
    await secureStore.write(
      'bilibili.cookies',
      jsonEncode([
        {
          'name': 'SESSDATA',
          'value': 'sess',
          'domain': 'bilibili.com',
          'hostOnly': false,
        },
      ]),
    );
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': 0,
          'data': {
            'isLogin': true,
            'mid': 42,
            'uname': '测试用户',
            'face': '',
            'level_info': {'current_level': 5},
            'vipStatus': 0,
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (path == '/x/v3/fav/folder/created/list-all') {
        return _json({
          'code': 0,
          'data': {
            'list': [
              {'id': 100, 'title': '默认收藏夹', 'media_count': 1},
            ],
          },
        });
      }
      if (path == '/x/v3/fav/resource/list') {
        return _json({
          'code': 0,
          'data': {
            'info': {'title': '默认收藏夹'},
            'has_more': false,
            'medias': [
              {
                'aid': 170001,
                'bvid': 'BV1xx411c7mD',
                'title': '收藏的视频',
                'duration': 242,
                'upper': {'mid': 1, 'name': 'UP 主'},
              },
            ],
          },
        });
      }
      if (path == '/x/v3/fav/resource/deal') {
        return _json({'code': 0, 'data': {}});
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    final container = await _pumpPage(
      tester,
      const FavoritesPage(),
      secureStore: secureStore,
      dio: createBilibiliDio(adapter: adapter),
    );
    expect(find.text('收藏的视频'), findsOneWidget);
    expect(find.text('默认收藏夹 · 1'), findsOneWidget);

    await tester.tap(find.byTooltip('更多操作'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('移出收藏夹'));
    await tester.pumpAndSettle();
    expect(find.text('移出收藏夹？'), findsOneWidget);
    await tester.tap(find.text('移出'));
    await tester.pumpAndSettle();

    final removeRequest = adapter.requests.singleWhere(
      (r) => r.uri.path == '/x/v3/fav/resource/deal' && r.method == 'POST',
    );
    expect(removeRequest.data['rid'], 170001);
    expect(removeRequest.data['type'], 2);
    expect(removeRequest.data['add_media_ids'], '');
    expect(removeRequest.data['del_media_ids'], '100');
    expect(find.text('收藏的视频'), findsNothing);
    expect(find.text('收藏夹是空的'), findsOneWidget);
    expect(find.text('默认收藏夹 · 0'), findsOneWidget);
    final cached = container.read(favoritesCacheRepositoryProvider).load();
    expect(cached, isNotNull);
    expect(cached!.folders.single.mediaCount, 0);
    expect(cached.pages[100]!.items, isEmpty);
  });

  testWidgets('设置页列出收藏夹并可隐藏部分收藏夹', (tester) async {
    final secureStore = MemoryKeyValueStore();
    await secureStore.write(
      'bilibili.cookies',
      jsonEncode([
        {
          'name': 'SESSDATA',
          'value': 'sess',
          'domain': 'bilibili.com',
          'hostOnly': false,
        },
      ]),
    );
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': 0,
          'data': {
            'isLogin': true,
            'mid': 42,
            'uname': '测试用户',
            'face': '',
            'level_info': {'current_level': 5},
            'vipStatus': 0,
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (path == '/x/v3/fav/folder/created/list-all') {
        return _json({
          'code': 0,
          'data': {
            'list': [
              {'id': 100, 'title': '默认收藏夹', 'media_count': 1},
              {'id': 200, 'title': '隐藏收藏夹', 'media_count': 2},
            ],
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    final container = await _pumpPage(
      tester,
      const SettingsPage(),
      secureStore: secureStore,
      dio: createBilibiliDio(adapter: adapter),
    );
    expect(find.text('主界面收藏夹'), findsOneWidget);
    // 默认折叠，展开后才显示收藏夹列表
    expect(find.text('默认收藏夹'), findsNothing);
    await tester.tap(find.text('主界面收藏夹'));
    await tester.pumpAndSettle();
    expect(find.text('默认收藏夹'), findsOneWidget);
    expect(find.text('隐藏收藏夹'), findsOneWidget);

    await tester.tap(find.text('隐藏收藏夹'));
    await tester.pumpAndSettle();
    final preferences = container.read(sharedPreferencesProvider);
    expect(preferences.getStringList('settings.hidden_favorite_folders'), [
      '200',
    ]);
    expect(container.read(favoriteVisibilityProvider), contains(200));
  });

  testWidgets('主界面只展示未被隐藏的收藏夹', (tester) async {
    final secureStore = MemoryKeyValueStore();
    await secureStore.write(
      'bilibili.cookies',
      jsonEncode([
        {
          'name': 'SESSDATA',
          'value': 'sess',
          'domain': 'bilibili.com',
          'hostOnly': false,
        },
      ]),
    );
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': 0,
          'data': {
            'isLogin': true,
            'mid': 42,
            'uname': '测试用户',
            'face': '',
            'level_info': {'current_level': 5},
            'vipStatus': 0,
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (path == '/x/v3/fav/folder/created/list-all') {
        return _json({
          'code': 0,
          'data': {
            'list': [
              {'id': 100, 'title': '默认收藏夹', 'media_count': 1},
              {'id': 200, 'title': '隐藏收藏夹', 'media_count': 2},
            ],
          },
        });
      }
      if (path == '/x/v3/fav/resource/list') {
        return _json({
          'code': 0,
          'data': {
            'info': {'title': '默认收藏夹'},
            'has_more': false,
            'medias': [
              {
                'aid': 170001,
                'bvid': 'BV1xx411c7mD',
                'title': '收藏的视频',
                'duration': 242,
                'upper': {'mid': 1, 'name': 'UP 主'},
              },
            ],
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    await _pumpPage(
      tester,
      const FavoritesPage(),
      secureStore: secureStore,
      dio: createBilibiliDio(adapter: adapter),
      initial: {
        'settings.hidden_favorite_folders': ['200'],
      },
    );
    expect(find.textContaining('默认收藏夹'), findsOneWidget);
    expect(find.textContaining('隐藏收藏夹'), findsNothing);
    expect(find.text('收藏的视频'), findsOneWidget);
  });

  testWidgets('全部收藏夹被隐藏时不加载隐藏收藏夹内容', (tester) async {
    final secureStore = MemoryKeyValueStore();
    await secureStore.write(
      'bilibili.cookies',
      jsonEncode([
        {
          'name': 'SESSDATA',
          'value': 'sess',
          'domain': 'bilibili.com',
          'hostOnly': false,
        },
      ]),
    );
    var itemsRequested = false;
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': 0,
          'data': {
            'isLogin': true,
            'mid': 42,
            'uname': '测试用户',
            'face': '',
            'level_info': {'current_level': 5},
            'vipStatus': 0,
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (path == '/x/v3/fav/folder/created/list-all') {
        return _json({
          'code': 0,
          'data': {
            'list': [
              {'id': 100, 'title': '默认收藏夹', 'media_count': 1},
              {'id': 200, 'title': '隐藏收藏夹', 'media_count': 2},
            ],
          },
        });
      }
      if (path == '/x/v3/fav/resource/list') {
        itemsRequested = true;
        return _json({
          'code': 0,
          'data': {
            'info': {'title': '默认收藏夹'},
            'has_more': false,
            'medias': const [],
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    await _pumpPage(
      tester,
      const FavoritesPage(),
      secureStore: secureStore,
      dio: createBilibiliDio(adapter: adapter),
      initial: {
        'settings.hidden_favorite_folders': ['100', '200'],
      },
    );
    expect(find.text('没有要展示的收藏夹'), findsOneWidget);
    expect(itemsRequested, isFalse);
  });

  testWidgets('收藏夹页播放全部并从点击曲目继续播放当前列表', (tester) async {
    final secureStore = MemoryKeyValueStore();
    await secureStore.write(
      'bilibili.cookies',
      jsonEncode([
        {
          'name': 'SESSDATA',
          'value': 'sess',
          'domain': 'bilibili.com',
          'hostOnly': false,
        },
      ]),
    );
    final requestedPages = <int>[];
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': 0,
          'data': {
            'isLogin': true,
            'mid': 42,
            'uname': '测试用户',
            'face': '',
            'level_info': {'current_level': 5},
            'vipStatus': 0,
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (path == '/x/v3/fav/folder/created/list-all') {
        return _json({
          'code': 0,
          'data': {
            'list': [
              {'id': 100, 'title': '默认收藏夹', 'media_count': 3},
            ],
          },
        });
      }
      if (path == '/x/v3/fav/resource/list') {
        final page =
            int.tryParse('${options.queryParameters['pn'] ?? '1'}') ?? 1;
        requestedPages.add(page);
        if (page == 1) {
          return _json({
            'code': 0,
            'data': {
              'info': {'title': '默认收藏夹'},
              'has_more': true,
              'medias': [
                {
                  'aid': 170001,
                  'bvid': 'BV1xx411c7mA',
                  'title': '第一首',
                  'duration': 60,
                  'upper': {'mid': 1, 'name': 'UP 主'},
                },
                {
                  'aid': 170002,
                  'bvid': 'BV1xx411c7mB',
                  'title': '第二首',
                  'duration': 70,
                  'upper': {'mid': 1, 'name': 'UP 主'},
                },
              ],
            },
          });
        }
        return _json({
          'code': 0,
          'data': {
            'info': {'title': '默认收藏夹'},
            'has_more': false,
            'medias': [
              {
                'aid': 170003,
                'bvid': 'BV1xx411c7mC',
                'title': '第三首',
                'duration': 80,
                'upper': {'mid': 1, 'name': 'UP 主'},
              },
            ],
          },
        });
      }
      if (path == '/x/web-interface/wbi/view') {
        final bvid = '${options.queryParameters['bvid'] ?? ''}';
        var aid = int.tryParse('${options.queryParameters['aid'] ?? ''}') ?? 0;
        var title = '视频';
        var duration = 60;
        switch (bvid) {
          case 'BV1xx411c7mA':
            aid = 170001;
            title = '第一首';
            duration = 60;
          case 'BV1xx411c7mB':
            aid = 170002;
            title = '第二首';
            duration = 70;
          case 'BV1xx411c7mC':
            aid = 170003;
            title = '第三首';
            duration = 80;
        }
        return _json({
          'code': 0,
          'data': {
            'aid': aid,
            'bvid': bvid,
            'cid': 1000 + aid,
            'title': title,
            'desc': '',
            'pic': '',
            'duration': duration,
            'owner': {'mid': 1, 'name': 'UP 主', 'face': ''},
            'stat': {'view': 1},
            'pages': [
              {'cid': 1000 + aid, 'page': 1, 'part': '', 'duration': duration},
            ],
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    final container = await _pumpPage(
      tester,
      const FavoritesPage(),
      secureStore: secureStore,
      dio: createBilibiliDio(adapter: adapter),
    );
    expect(find.text('播放全部'), findsOneWidget);
    expect(find.text('批量操作'), findsOneWidget);

    await tester.tap(find.text('播放全部'));
    await tester.pumpAndSettle();

    final coordinator = container.read(playbackCoordinatorProvider);
    expect(coordinator.state.queue.map((item) => item.title).toList(), [
      '第一首',
      '第二首',
      '第三首',
    ]);
    expect(coordinator.state.currentItem?.title, '第一首');
    expect(requestedPages, [1, 1, 2]);
    // 成功播放后不显示 SnackBar 提示
    expect(find.byType(SnackBar), findsNothing);

    // 点击列表中的歌曲：以当前已加载列表为队列，并从该曲目开始播放。
    await tester.tap(find.text('第二首'));
    await tester.pumpAndSettle();
    expect(coordinator.state.queue.map((item) => item.title).toList(), [
      '第一首',
      '第二首',
    ]);
    expect(coordinator.state.currentItem?.title, '第二首');
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('收藏夹多 P 视频展开后点击其它视频从该视频开始播放', (tester) async {
    final secureStore = MemoryKeyValueStore();
    await secureStore.write(
      'bilibili.cookies',
      jsonEncode([
        {
          'name': 'SESSDATA',
          'value': 'sess',
          'domain': 'bilibili.com',
          'hostOnly': false,
        },
      ]),
    );
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': 0,
          'data': {
            'isLogin': true,
            'mid': 42,
            'uname': '测试用户',
            'face': '',
            'level_info': {'current_level': 5},
            'vipStatus': 0,
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (path == '/x/v3/fav/folder/created/list-all') {
        return _json({
          'code': 0,
          'data': {
            'list': [
              {'id': 100, 'title': '默认收藏夹', 'media_count': 2},
            ],
          },
        });
      }
      if (path == '/x/v3/fav/resource/list') {
        return _json({
          'code': 0,
          'data': {
            'info': {'title': '默认收藏夹'},
            'has_more': false,
            'medias': [
              {
                'aid': 170001,
                'bvid': 'BV1xx411c7mA',
                'title': '多P视频',
                'duration': 120,
                'upper': {'mid': 1, 'name': 'UP 主'},
              },
              {
                'aid': 170002,
                'bvid': 'BV1xx411c7mB',
                'title': '第二首',
                'duration': 70,
                'upper': {'mid': 1, 'name': 'UP 主'},
              },
            ],
          },
        });
      }
      if (path == '/x/web-interface/wbi/view') {
        final bvid = '${options.queryParameters['bvid'] ?? ''}';
        if (bvid == 'BV1xx411c7mA') {
          return _json({
            'code': 0,
            'data': {
              'aid': 170001,
              'bvid': bvid,
              'cid': 2001,
              'title': '多P视频',
              'desc': '',
              'pic': '',
              'duration': 120,
              'owner': {'mid': 1, 'name': 'UP 主', 'face': ''},
              'stat': {'view': 1},
              'pages': [
                {'cid': 2001, 'page': 1, 'part': '第一P', 'duration': 60},
                {'cid': 2002, 'page': 2, 'part': '第二P', 'duration': 60},
              ],
            },
          });
        }
        return _json({
          'code': 0,
          'data': {
            'aid': 170002,
            'bvid': bvid,
            'cid': 3001,
            'title': '第二首',
            'desc': '',
            'pic': '',
            'duration': 70,
            'owner': {'mid': 1, 'name': 'UP 主', 'face': ''},
            'stat': {'view': 1},
            'pages': [
              {'cid': 3001, 'page': 1, 'part': '', 'duration': 70},
            ],
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    final container = await _pumpPage(
      tester,
      const FavoritesPage(),
      secureStore: secureStore,
      dio: createBilibiliDio(adapter: adapter),
    );

    await tester.tap(find.text('第二首'));
    await tester.pumpAndSettle();

    final coordinator = container.read(playbackCoordinatorProvider);
    expect(coordinator.state.queue.map((item) => item.id).toList(), [
      'BV1xx411c7mA:2001',
      'BV1xx411c7mA:2002',
      'BV1xx411c7mB:0',
    ]);
    expect(coordinator.state.currentItem?.id, 'BV1xx411c7mB:0');
    expect(coordinator.state.currentItem?.title, '第二首');
  });

  testWidgets('点击最近播放条目以当前列表为队列并从该条目开始播放', (tester) async {
    final recent = [
      {
        'track': {
          'id': 'a',
          'title': '最近第一首',
          'author': 'UP 主',
          'coverUrl': '',
          'bvid': 'BVa',
          'aid': 1,
          'cid': 2,
          'durationMs': 60000,
        },
        'playedAtMs': 1700000000000,
      },
      {
        'track': {
          'id': 'b',
          'title': '最近第二首',
          'author': 'UP 主',
          'coverUrl': '',
          'bvid': 'BVb',
          'aid': 3,
          'cid': 4,
          'durationMs': 70000,
        },
        'playedAtMs': 1699999990000,
      },
    ];
    final container = await _pumpPage(
      tester,
      const HistoryPage(),
      initial: {'library.recent': jsonEncode(recent)},
    );

    await tester.tap(find.text('最近第二首'));
    await tester.pumpAndSettle();

    final coordinator = container.read(playbackCoordinatorProvider);
    expect(coordinator.state.queue.map((item) => item.id).toList(), ['a', 'b']);
    expect(coordinator.state.currentItem?.id, 'b');
  });

  testWidgets('收藏夹列表滚动到底部附近自动加载下一页', (tester) async {
    final secureStore = MemoryKeyValueStore();
    await secureStore.write(
      'bilibili.cookies',
      jsonEncode([
        {
          'name': 'SESSDATA',
          'value': 'sess',
          'domain': 'bilibili.com',
          'hostOnly': false,
        },
      ]),
    );
    final requestedPages = <int>[];
    List<Map<String, dynamic>> mediaForPage(int page) {
      if (page == 1) {
        return [
          for (var i = 1; i <= 15; i++)
            {
              'aid': 170000 + i,
              'bvid': 'BV1xx411c${i.toString().padLeft(4, '0')}',
              'title': '第一页歌曲 $i',
              'duration': 60,
              'upper': {'mid': 1, 'name': 'UP 主'},
            },
        ];
      }
      return [
        {
          'aid': 180001,
          'bvid': 'BV1yy411c70001',
          'title': '第二页歌曲',
          'duration': 70,
          'upper': {'mid': 1, 'name': 'UP 主'},
        },
      ];
    }

    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': 0,
          'data': {
            'isLogin': true,
            'mid': 42,
            'uname': '测试用户',
            'face': '',
            'level_info': {'current_level': 5},
            'vipStatus': 0,
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (path == '/x/v3/fav/folder/created/list-all') {
        return _json({
          'code': 0,
          'data': {
            'list': [
              {'id': 100, 'title': '默认收藏夹', 'media_count': 16},
            ],
          },
        });
      }
      if (path == '/x/v3/fav/resource/list') {
        final page =
            int.tryParse('${options.queryParameters['pn'] ?? '1'}') ?? 1;
        requestedPages.add(page);
        return _json({
          'code': 0,
          'data': {
            'info': {'title': '默认收藏夹'},
            'has_more': page == 1,
            'medias': mediaForPage(page),
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    final container = await _pumpPage(
      tester,
      const FavoritesPage(),
      secureStore: secureStore,
      dio: createBilibiliDio(adapter: adapter),
    );
    expect(requestedPages, [1]);
    expect(find.text('加载更多'), findsNothing);
    expect(
      container.read(favoritesControllerProvider).value!.items,
      hasLength(15),
    );

    await tester.drag(find.byType(ListView).last, const Offset(0, -4000));
    await tester.pumpAndSettle();

    expect(requestedPages, [1, 2]);
    expect(
      container.read(favoritesControllerProvider).value!.items,
      hasLength(16),
    );
  });
}

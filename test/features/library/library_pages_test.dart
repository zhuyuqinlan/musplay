import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/features/history/presentation/history_page.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/models/audio_stream.dart';
import 'package:musplay/data/models/local_library.dart';
import 'package:musplay/features/download/presentation/downloads_page.dart';
import 'package:musplay/features/favorites/presentation/favorites_page.dart';
import 'package:musplay/features/player/application/player_providers.dart';
import 'package:musplay/features/playlist/application/local_library_controller.dart';
import 'package:musplay/features/playlist/presentation/playlists_page.dart';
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

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => handler(options);

  @override
  void close({bool force = false}) {}
}

Future<ProviderContainer> _pumpPage(
  WidgetTester tester,
  Widget page, {
  Map<String, Object> initial = const {},
  SecureKeyValueStore? secureStore,
  Dio? dio,
}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues(initial);
  final preferences = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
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

StoredTrack _track(String id, String title) => StoredTrack(
  id: id,
  title: title,
  author: '测试 UP 主',
  coverUrl: '',
  bvid: 'BV1xx411c7mD',
  aid: 1,
  cid: 2,
  durationMs: 200000,
  preferredSource: AudioSource.dash,
  preferredQualityLabel: '192K',
);

void main() {
  testWidgets('本地歌单创建、打开与空态', (tester) async {
    await _pumpPage(tester, const PlaylistsPage());
    expect(find.text('还没有本地歌单'), findsOneWidget);

    await tester.tap(find.text('新建歌单').first);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '通勤路上');
    await tester.tap(find.widgetWithText(FilledButton, '确定'));
    await tester.pumpAndSettle();

    expect(find.text('通勤路上'), findsOneWidget);
    await tester.tap(find.text('通勤路上'));
    await tester.pumpAndSettle();
    expect(find.text('歌单里还没有曲目'), findsOneWidget);
  });

  testWidgets('本地收藏展示并支持播放全部', (tester) async {
    final container = await _pumpPage(tester, const FavoritesPage());
    await tester
        .runAsync(() async {
          await container
              .read(localLibraryControllerProvider.notifier)
              .toggleFavorite(_track('a', '本地收藏曲目'));
        });
    await tester.pumpAndSettle();
    await tester.tap(find.text('本地收藏'));
    await tester.pumpAndSettle();
    expect(find.text('本地收藏曲目'), findsOneWidget);
    expect(find.text('播放全部'), findsOneWidget);
  });

  testWidgets('下载页展示空任务与本地音乐入口', (tester) async {
    await _pumpPage(tester, const DownloadsPage());
    expect(find.text('下载任务 · 0'), findsOneWidget);
    expect(find.text('还没有下载任务'), findsOneWidget);
    expect(find.text('还没有本地音乐'), findsOneWidget);
    expect(find.text('导入本地音频'), findsWidgets);
  });

  testWidgets('已登录时收藏夹、稍后再看与 Bilibili 历史加载展示', (tester) async {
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
              {
                'id': 100,
                'title': '默认收藏夹',
                'media_count': 1,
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
      if (path == '/x/v2/history/toview') {
        return _json({
          'code': 0,
          'data': {
            'list': [
              {
                'aid': 170002,
                'title': '稍后再看的视频',
                'duration': 100,
                'bvid': 'BV1xx411c7mD',
                'owner': {'name': 'UP 主'},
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

    await _pumpPage(
      tester,
      const PlaylistsPage(),
      secureStore: secureStore,
      dio: dio,
    );
    await tester.tap(find.text('稍后再看'));
    await tester.pumpAndSettle();
    expect(find.text('稍后再看的视频'), findsOneWidget);
  });
}

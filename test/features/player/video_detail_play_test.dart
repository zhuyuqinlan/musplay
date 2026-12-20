import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/data_providers.dart';
import 'package:musplay/features/player/application/playback_coordinator.dart';
import 'package:musplay/features/player/application/player_providers.dart';
import 'package:musplay/features/player/domain/playback_item.dart';
import 'package:musplay/features/search/presentation/video_detail_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_audio_engine.dart';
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

void main() {
  testWidgets('视频详情页默认最佳音质立即播放 / 下一首播放 / 加入队列', (tester) async {
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': -101,
          'data': {
            'isLogin': false,
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (path == '/x/web-interface/wbi/view') {
        return _json({
          'code': 0,
          'data': {
            'bvid': 'BV1xx411c7mD',
            'aid': 170001,
            'cid': 1001,
            'title': '测试音频',
            'desc': '简介',
            'pic': '',
            'duration': 242,
            'owner': {'mid': 1, 'name': 'UP 主', 'face': ''},
            'stat': {'view': 100},
            'pages': [
              {'cid': 1001, 'page': 1, 'part': '完整版', 'duration': 242},
            ],
          },
        });
      }
      if (path == '/x/player/wbi/playurl') {
        return _json({
          'code': 0,
          'data': {
            'dash': {
              'duration': 242,
              'audio': [
                {
                  'id': 30280,
                  'baseUrl': 'https://upos.example/192.m4s',
                  'bandwidth': 190000,
                  'codecs': 'mp4a.40.2',
                  'mimeType': 'audio/mp4',
                },
                {
                  'id': 30232,
                  'baseUrl': 'https://upos.example/132.m4s',
                  'bandwidth': 130000,
                  'codecs': 'mp4a.40.2',
                  'mimeType': 'audio/mp4',
                },
              ],
              'flac': {
                'display': true,
                'audio': {
                  'id': 30251,
                  'baseUrl': 'https://upos.example/flac.m4s',
                  'bandwidth': 900000,
                  'codecs': 'fLaC',
                  'mimeType': 'audio/mp4',
                },
              },
            },
          },
        });
      }
      if (path == '/x/v2/reply/main') {
        return _json({
          'code': 0,
          'data': {
            'cursor': {'is_end': true, 'next': 0, 'all_count': 1},
            'replies': [
              {
                'rpid': 1001,
                'ctime': 1700000000,
                'like': 1,
                'rcount': 0,
                'member': {'mid': 42, 'uname': '评论用户', 'avatar': ''},
                'content': {'message': '测试评论内容'},
              },
            ],
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    final engine = FakeAudioEngine();
    final container = ProviderContainer(
      overrides: [
        secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
        playbackCoordinatorProvider.overrideWith((ref) {
          final repository = ref.watch(audioStreamRepositoryProvider);
          final coordinator = PlaybackCoordinator(
            engine: engine,
            resolveStream: (item, {forceRefresh = false}) =>
                resolvePlaybackStream(
                  repository,
                  item,
                  forceRefresh: forceRefresh,
                ),
          );
          ref.onDispose(coordinator.dispose);
          return coordinator;
        }),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: VideoDetailPage(routeId: 'BV1xx411c7mD'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('音频播放'), findsOneWidget);
    expect(find.text('默认使用最佳音质播放'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, '立即播放'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, '加入队列'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, '下一首播放'), findsOneWidget);
    // 未登录时不显示加入收藏夹入口；滚动到评论区后按需加载评论。
    expect(find.text('加入收藏夹'), findsNothing);
    expect(find.text('评论'), findsOneWidget);
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -1000),
    );
    await tester.pumpAndSettle();
    expect(find.text('评论用户'), findsOneWidget);
    expect(find.text('测试评论内容'), findsOneWidget);

    // 滚回顶部后继续验证播放操作。
    await tester.ensureVisible(find.widgetWithText(FilledButton, '立即播放'));
    await tester.pumpAndSettle();

    // 不再展示音频流选择列表，默认使用最佳音质播放
    expect(find.text('可用音频流'), findsNothing);
    expect(find.byType(Radio<int>), findsNothing);

    await tester.tap(find.widgetWithText(FilledButton, '立即播放'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    final coordinator = container.read(playbackCoordinatorProvider);
    expect(coordinator.state.currentItem?.title, '测试音频');
    expect(coordinator.state.currentItem?.cid, 1001);
    expect(coordinator.state.currentItem?.id, 'BV1xx411c7mD:1001');
    expect(coordinator.state.isPlaying, isTrue);
    expect(engine.loadedUrls, ['https://upos.example/flac.m4s']);
    expect(find.byType(SnackBar), findsNothing);

    // 立即播放会替换当前队列；重复加入不会再次入队。
    await tester.tap(find.widgetWithText(OutlinedButton, '加入队列'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(coordinator.state.queue.length, 1);
    expect(find.byType(SnackBar), findsNothing);

    // 下一首播放：队列里只有别的曲目时，插入到当前曲目之后。
    final dummy = PlaybackItem(
      id: 'dummy',
      title: '占位曲目',
      author: 'UP 主',
      coverUrl: '',
      bvid: 'BV1xx411c7mD',
      aid: 170001,
      cid: 1001,
      duration: const Duration(seconds: 242),
    );
    await coordinator.playItem(dummy);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(find.widgetWithText(OutlinedButton, '下一首播放'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(coordinator.state.queue.map((item) => item.id).toList(), [
      'dummy',
      'BV1xx411c7mD:1001',
    ]);
    expect(coordinator.state.currentItem?.id, 'dummy');
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('视频详情页加入收藏夹只列出设置中开启的收藏夹', (tester) async {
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
        {
          'name': 'bili_jct',
          'value': 'csrf-token',
          'domain': 'bilibili.com',
          'hostOnly': false,
        },
      ]),
    );
    SharedPreferences.setMockInitialValues({
      'settings.hidden_favorite_folders': ['200'],
    });
    final preferences = await SharedPreferences.getInstance();

    RequestOptions? favoriteRequest;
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
      if (path == '/x/web-interface/wbi/view') {
        return _json({
          'code': 0,
          'data': {
            'bvid': 'BV1xx411c7mD',
            'aid': 170001,
            'cid': 1001,
            'title': '测试音频',
            'desc': '简介',
            'pic': '',
            'duration': 242,
            'owner': {'mid': 1, 'name': 'UP 主', 'face': ''},
            'stat': {'view': 100},
            'pages': [
              {'cid': 1001, 'page': 1, 'part': '完整版', 'duration': 242},
            ],
          },
        });
      }
      if (path == '/x/player/wbi/playurl') {
        return _json({
          'code': 0,
          'data': {
            'dash': {
              'duration': 242,
              'audio': [
                {
                  'id': 30280,
                  'baseUrl': 'https://upos.example/192.m4s',
                  'bandwidth': 190000,
                  'codecs': 'mp4a.40.2',
                  'mimeType': 'audio/mp4',
                },
              ],
            },
          },
        });
      }
      if (path == '/x/v3/fav/folder/created/list-all') {
        return _json({
          'code': 0,
          'data': {
            'list': [
              {'id': 100, 'title': '默认收藏夹', 'media_count': 3},
              {'id': 200, 'title': '隐藏收藏夹', 'media_count': 5},
            ],
          },
        });
      }
      if (path == '/x/v3/fav/resource/deal') {
        favoriteRequest = options;
        return _json({'code': 0, 'data': {}});
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        secureKeyValueStoreProvider.overrideWithValue(secureStore),
        dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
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
        child: const MaterialApp(
          home: VideoDetailPage(routeId: 'BV1xx411c7mD'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('加入收藏夹'), findsOneWidget);
    await tester.tap(find.text('加入收藏夹'));
    await tester.pumpAndSettle();

    expect(find.text('默认收藏夹'), findsOneWidget);
    expect(find.text('隐藏收藏夹'), findsNothing);
    await tester.tap(find.text('默认收藏夹'));
    await tester.pumpAndSettle();

    expect(favoriteRequest, isNotNull);
    expect(favoriteRequest!.data['rid'], 170001);
    expect(favoriteRequest!.data['type'], 2);
    expect(favoriteRequest!.data['add_media_ids'], '100');
    expect(favoriteRequest!.data['csrf'], 'csrf-token');
    expect(find.byType(SnackBar), findsNothing);
  });

  testWidgets('详情页已收藏歌曲展示已收藏并禁用已加入的收藏夹', (tester) async {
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
        {
          'name': 'bili_jct',
          'value': 'csrf-token',
          'domain': 'bilibili.com',
          'hostOnly': false,
        },
      ]),
    );
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();

    RequestOptions? favoriteRequest;
    var addedToOther = false;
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
      if (path == '/x/web-interface/wbi/view') {
        return _json({
          'code': 0,
          'data': {
            'bvid': 'BV1xx411c7mD',
            'aid': 170001,
            'cid': 1001,
            'title': '测试音频',
            'desc': '简介',
            'pic': '',
            'duration': 242,
            'owner': {'mid': 1, 'name': 'UP 主', 'face': ''},
            'stat': {'view': 100},
            'pages': [
              {'cid': 1001, 'page': 1, 'part': '完整版', 'duration': 242},
            ],
          },
        });
      }
      if (path == '/x/player/wbi/playurl') {
        return _json({
          'code': 0,
          'data': {
            'dash': {
              'duration': 242,
              'audio': [
                {
                  'id': 30280,
                  'baseUrl': 'https://upos.example/192.m4s',
                  'bandwidth': 190000,
                  'codecs': 'mp4a.40.2',
                  'mimeType': 'audio/mp4',
                },
              ],
            },
          },
        });
      }
      if (path == '/x/v3/fav/folder/created/list-all') {
        final rid = '${options.queryParameters['rid'] ?? ''}';
        return _json({
          'code': 0,
          'data': {
            'list': [
              {
                'id': 100,
                'title': '默认收藏夹',
                'media_count': 1,
                'fav_state': rid == '170001' ? 1 : 0,
              },
              {
                'id': 300,
                'title': '其他收藏夹',
                'media_count': 5,
                'fav_state': addedToOther ? 1 : 0,
              },
            ],
          },
        });
      }
      if (path == '/x/v3/fav/resource/deal') {
        favoriteRequest = options;
        if (options.data is Map &&
            (options.data as Map)['add_media_ids'] == '300') {
          addedToOther = true;
        }
        return _json({'code': 0, 'data': {}});
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        secureKeyValueStoreProvider.overrideWithValue(secureStore),
        dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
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
        child: const MaterialApp(
          home: VideoDetailPage(routeId: 'BV1xx411c7mD'),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('已收藏'), findsOneWidget);
    expect(find.text('加入收藏夹'), findsNothing);
    await tester.tap(find.text('已收藏'));
    await tester.pumpAndSettle();

    expect(find.text('已加入收藏夹'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('已收藏'),
      ),
      findsOneWidget,
    );

    // 已加入的收藏夹不可重复添加。
    await tester.tap(find.text('默认收藏夹'));
    await tester.pumpAndSettle();
    expect(favoriteRequest, isNull);
    expect(find.text('已加入收藏夹'), findsOneWidget);

    await tester.tap(find.text('其他收藏夹'));
    await tester.pumpAndSettle();
    expect(favoriteRequest, isNotNull);
    expect(favoriteRequest!.data['rid'], 170001);
    expect(favoriteRequest!.data['add_media_ids'], '300');
    expect(find.text('已加入收藏夹'), findsNothing);
    expect(find.text('已收藏'), findsOneWidget);
  });
}

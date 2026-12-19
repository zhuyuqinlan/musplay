import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/app_paths.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/data_providers.dart';
import 'package:musplay/data/models/cache_task.dart';
import 'package:musplay/features/cache/application/cache_controller.dart';
import 'package:musplay/features/favorites/presentation/favorites_page.dart';
import 'package:musplay/features/player/application/player_providers.dart';
import 'package:musplay/features/player/domain/playback_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/test_playback.dart';

const _imgUrl =
    'https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png';
const _subUrl =
    'https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png';
final List<int> _coverBytes = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=',
);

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

class _Fixtures {
  _Fixtures({
    required this.preferences,
    required this.secureStore,
    required this.container,
  });

  final SharedPreferences preferences;
  final MemoryKeyValueStore secureStore;
  final ProviderContainer container;
}

Future<_Fixtures> _pumpFavorites(
  WidgetTester tester, {
  required SharedPreferences preferences,
  required MemoryKeyValueStore secureStore,
  required _FakeAdapter adapter,
  required AppStoragePaths storagePaths,
}) async {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      secureKeyValueStoreProvider.overrideWithValue(secureStore),
      dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
      appStoragePathsProvider.overrideWithValue(storagePaths),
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
      child: const MaterialApp(home: Scaffold(body: FavoritesPage())),
    ),
  );
  await tester.pumpAndSettle();
  return _Fixtures(
    preferences: preferences,
    secureStore: secureStore,
    container: container,
  );
}

class _ApiFixture {
  _ApiFixture({this.online = true, this.payload = const []});

  final bool online;
  final List<int> payload;

  _FakeAdapter build() {
    return _FakeAdapter((options) {
      if (!online) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      if (options.uri.host == 'cdn.example') {
        final bytes = Uint8List.fromList(payload);
        return ResponseBody(
          Stream.value(bytes),
          200,
          headers: {
            Headers.contentLengthHeader: ['${bytes.length}'],
          },
        );
      }
      if (options.uri.host == 'img.example') {
        final bytes = Uint8List.fromList(_coverBytes);
        return ResponseBody(
          Stream.value(bytes),
          200,
          headers: {
            Headers.contentLengthHeader: ['${bytes.length}'],
            Headers.contentTypeHeader: ['image/png'],
          },
        );
      }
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
              {
                'id': 100,
                'title': '默认收藏夹',
                'media_count': 1,
                'cover': 'https://img.example/folder.png',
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
                'cover': 'https://img.example/cover.png',
                'upper': {'mid': 1, 'name': 'UP 主'},
              },
            ],
          },
        });
      }
      if (path == '/x/web-interface/wbi/view') {
        return _json({
          'code': 0,
          'data': {
            'aid': 170001,
            'bvid': 'BV1xx411c7mD',
            'cid': 1001,
            'title': '收藏的视频',
            'desc': '',
            'pic': '',
            'duration': 242,
            'owner': {'mid': 1, 'name': 'UP 主', 'face': ''},
            'stat': {'view': 1},
            'pages': [
              {'cid': 1001, 'page': 1, 'part': '', 'duration': 242},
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
                  'baseUrl': 'https://cdn.example/audio.m4s',
                  'bandwidth': 192000,
                  'codecs': 'mp4a.40.2',
                  'mimeType': 'audio/mp4',
                },
              ],
            },
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });
  }
}

void main() {
  testWidgets('收藏夹与歌曲列表写入本地快照，断网时仍可查看并播放已缓存音频', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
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
    final appDataDirectory = Directory.systemTemp.createTempSync(
      'musplay-fav-data-',
    );
    addTearDown(() {
      if (appDataDirectory.existsSync()) {
        appDataDirectory.deleteSync(recursive: true);
      }
    });
    final storagePaths = AppStoragePaths(appDataDirectory);
    final payload = utf8.encode('fake-audio-bytes');

    final online = await _pumpFavorites(
      tester,
      preferences: preferences,
      secureStore: secureStore,
      adapter: _ApiFixture(online: true, payload: payload).build(),
      storagePaths: storagePaths,
    );
    expect(find.text('收藏的视频'), findsOneWidget);

    // 等待后台下载缩略图文件并写入 favorites.json 引用。
    final repository = online.container.read(favoritesCacheRepositoryProvider);
    for (var i = 0; i < 200; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      final snapshot = repository.load();
      if (snapshot != null &&
          snapshot.folders.single.coverPath != null &&
          snapshot.pages[100]!.items.single.coverPath != null) {
        break;
      }
    }
    await tester.pump();
    final saved = repository.load()!;
    expect(saved.folders.single.coverPath, isNotNull);
    expect(saved.pages[100]!.items.single.coverPath, isNotNull);
    expect(saved.pages[100]!.items.single.coverPath, contains('favorites'));
    expect(saved.pages[100]!.items.single.coverPath, contains('100'));
    for (final path in [
      saved.folders.single.coverPath!,
      saved.pages[100]!.items.single.coverPath!,
    ]) {
      final coverFile = File(path);
      expect(coverFile.existsSync(), isTrue);
      expect(coverFile.path, contains('favorites${Platform.pathSeparator}100'));
      expect(coverFile.readAsBytesSync(), _coverBytes);
    }
    expect(storagePaths.favoritesMetadataFile.existsSync(), isTrue);
    final raw = jsonDecode(
      storagePaths.favoritesMetadataFile.readAsStringSync(),
    ) as Map<String, dynamic>;
    expect(raw['version'], 1);
    final rawFolder =
        (raw['folders'] as List).single as Map<String, dynamic>;
    final rawItem =
        (((raw['pages'] as Map)['100'] as Map)['items'] as List).single
            as Map<String, dynamic>;
    expect(rawFolder['cover_file'], startsWith('favorites/100/cover_'));
    expect(rawItem['cover_file'], startsWith('favorites/100/thumb_'));

    // 播放收藏夹歌曲时自动缓存音频到对应收藏夹文件夹。
    final item = PlaybackItem(
      id: 'BV1xx411c7mD:1001',
      title: '收藏的视频',
      author: 'UP 主',
      coverUrl: 'https://img.example/cover.png',
      coverPath: saved.pages[100]!.items.single.coverPath,
      bvid: 'BV1xx411c7mD',
      aid: 170001,
      cid: 1001,
      duration: const Duration(seconds: 242),
      favoriteFolderId: 100,
    );
    unawaited(
      online.container
          .read(cacheControllerProvider.notifier)
          .autoCachePlayed(item),
    );
    await tester.pump();
    for (var i = 0; i < 200; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      final tasks = online.container.read(cacheControllerProvider);
      if (tasks.isNotEmpty && tasks.single.status == CacheStatus.completed) {
        break;
      }
      if (tasks.isNotEmpty && tasks.single.status == CacheStatus.failed) {
        fail('缓存失败：${tasks.single.errorMessage}');
      }
    }
    await tester.pump();
    expect(
      online.container.read(cacheControllerProvider).single.status,
      CacheStatus.completed,
    );
    expect(find.byTooltip('已缓存 · 离线播放'), findsOneWidget);
    final cachedPath = online
        .container
        .read(cacheControllerProvider)
        .single
        .localPath;
    expect(cachedPath, isNotNull);
    expect(cachedPath, contains('favorites${Platform.pathSeparator}100'));
    expect(File(cachedPath!).readAsBytesSync(), payload);
    final rawAfterAudio = jsonDecode(
      storagePaths.favoritesMetadataFile.readAsStringSync(),
    ) as Map<String, dynamic>;
    final cachedItem =
        (((rawAfterAudio['pages'] as Map)['100'] as Map)['items'] as List)
                .single
            as Map<String, dynamic>;
    expect(
      cachedItem['audio_file'],
      startsWith('favorites/100/audio_'),
    );
    expect(
      (rawAfterAudio['audio_refs'] as Map)['BV1xx411c7mD'],
      cachedItem['audio_file'],
    );

    // 断网后重新打开收藏夹页：认证回退到本地用户资料，列表来自本地快照。
    final offlineAdapter = _ApiFixture(online: false).build();
    final offline = await _pumpFavorites(
      tester,
      preferences: preferences,
      secureStore: secureStore,
      adapter: offlineAdapter,
      storagePaths: storagePaths,
    );
    expect(find.text('当前无网络，正在显示本地缓存的收藏夹内容'), findsOneWidget);
    expect(find.text('收藏的视频'), findsOneWidget);
    expect(find.byTooltip('已缓存 · 离线播放'), findsOneWidget);

    // 点击已缓存歌曲直接播放本地文件，不触发详情 / 播放地址请求。
    final beforePlay = offlineAdapter.requests.length;
    await tester.tap(find.text('收藏的视频'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final coordinator = offline.container.read(playbackCoordinatorProvider);
    expect(coordinator.state.currentItem?.title, '收藏的视频');
    expect(coordinator.state.currentItem?.localPath, isNotNull);
    expect(
      coordinator.state.currentItem!.localPath,
      contains('favorites${Platform.pathSeparator}100'),
    );
    expect(offlineAdapter.requests.length, beforePlay);
  });
}

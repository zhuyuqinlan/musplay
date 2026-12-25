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
import 'package:musplay/data/models/local_library.dart';
import 'package:musplay/data/models/user_content.dart';
import 'package:musplay/data/repositories/favorites_cache_repository.dart';
import 'package:musplay/features/cache/application/cache_controller.dart';
import 'package:musplay/features/favorites/application/favorites_controller.dart';
import 'package:musplay/features/favorites/presentation/favorites_page.dart';
import 'package:musplay/features/player/application/player_providers.dart';
import 'package:musplay/features/player/domain/playback_item.dart';
import 'package:musplay/data/repositories/local_library_repository.dart';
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
  _ApiFixture({this.online = true, this.payload = const [], this.medias});

  final bool online;
  final List<int> payload;
  final List<Map<String, dynamic>>? medias;

  List<Map<String, dynamic>> get _mediaList =>
      medias ??
      [
        {
          'aid': 170001,
          'bvid': 'BV1xx411c7mD',
          'title': '收藏的视频',
          'duration': 242,
          'cover': 'https://img.example/cover.png',
          'upper': {'mid': 1, 'name': 'UP 主'},
        },
      ];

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
                'media_count': _mediaList.length,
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
            'medias': _mediaList,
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
      if (path == '/x/v3/fav/resource/deal') {
        return _json({'code': 0, 'data': {}});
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
    // 下载完成后当前页面状态应立即回填本地缩略图路径，不再继续加载网络图片。
    for (var i = 0; i < 100; i++) {
      final state = online.container.read(favoritesControllerProvider).value;
      if (state != null && state.items.single.coverPath != null) break;
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
    final stateAfterCovers = online.container
        .read(favoritesControllerProvider)
        .value!;
    expect(stateAfterCovers.items.single.coverPath, isNotNull);
    expect(stateAfterCovers.items.single.coverPath, contains('favorites'));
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
    final rawFolder = (raw['folders'] as List).single as Map<String, dynamic>;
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
    expect(find.byTooltip('已缓存'), findsOneWidget);
    final cachedPath = online.container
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
    expect(cachedItem['audio_file'], startsWith('favorites/100/audio_'));
    final audioRefsAfterAudio = rawAfterAudio['audio_refs'] as Map;
    expect(audioRefsAfterAudio.values, contains(cachedItem['audio_file']));
    // 多 P 修复后音频引用按分 P（cid）记录。
    final cachedTrack = online.container.read(cacheControllerProvider).single;
    expect(
      audioRefsAfterAudio['BV1xx411c7mD:cid${cachedTrack.track.cid}'],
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
    expect(find.byTooltip('已缓存'), findsOneWidget);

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

  testWidgets('批量移出收藏夹并自动清除歌曲本地缓存', (tester) async {
    const coverUrl1 = 'https://img.example/cover1.png';
    const coverUrl2 = 'https://img.example/cover2.png';
    final medias = [
      {
        'aid': 170001,
        'bvid': 'BV1xx411c7mD',
        'title': '缓存歌曲一',
        'duration': 242,
        'cover': coverUrl1,
        'upper': {'mid': 1, 'name': 'UP 主甲'},
      },
      {
        'aid': 170002,
        'bvid': 'BV1yy411c7mE',
        'title': '缓存歌曲二',
        'duration': 188,
        'cover': coverUrl2,
        'upper': {'mid': 2, 'name': 'UP 主乙'},
      },
    ];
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
      'musplay-fav-batch-',
    );
    addTearDown(() {
      if (appDataDirectory.existsSync()) {
        appDataDirectory.deleteSync(recursive: true);
      }
    });
    final storagePaths = AppStoragePaths(appDataDirectory);
    storagePaths.ensureDirectories();
    final folderDirectory = storagePaths.folderDirectory('100');
    folderDirectory.createSync(recursive: true);
    final audioFile1 = File(
      '${folderDirectory.path}${Platform.pathSeparator}audio_one.m4s',
    );
    final audioFile2 = File(
      '${folderDirectory.path}${Platform.pathSeparator}audio_two.m4s',
    );
    audioFile1.writeAsBytesSync([1, 2, 3]);
    audioFile2.writeAsBytesSync([4, 5, 6]);

    final adapter = _ApiFixture(online: true, medias: medias).build();
    final seedRepository = FavoritesCacheRepository(
      storagePaths,
      createBilibiliDio(adapter: adapter),
    );
    await seedRepository.save(
      CachedFavorites(
        folders: const [
          FavoriteFolder(
            mediaId: 100,
            title: '默认收藏夹',
            mediaCount: 2,
            coverUrl: '',
          ),
        ],
        selectedFolderId: 100,
        pages: {
          100: CachedFavoritePage(
            items: [
              FavoriteVideo(
                aid: 170001,
                bvid: 'BV1xx411c7mD',
                title: '缓存歌曲一',
                author: 'UP 主甲',
                coverUrl: '',
                durationSeconds: 242,
                audioPath: audioFile1.path,
              ),
              FavoriteVideo(
                aid: 170002,
                bvid: 'BV1yy411c7mE',
                title: '缓存歌曲二',
                author: 'UP 主乙',
                coverUrl: '',
                durationSeconds: 188,
                audioPath: audioFile2.path,
              ),
            ],
            hasMore: false,
            page: 1,
          ),
        },
      ),
    );
    seedRepository.dispose();

    CacheTask makeTask(int index, File file) {
      final aid = index == 0 ? 170001 : 170002;
      final bvid = index == 0 ? 'BV1xx411c7mD' : 'BV1yy411c7mE';
      final title = index == 0 ? '缓存歌曲一' : '缓存歌曲二';
      return CacheTask(
        id: '$bvid:1001|30280|dash',
        track: StoredTrack(
          id: '$bvid:1001',
          title: title,
          author: index == 0 ? 'UP 主甲' : 'UP 主乙',
          coverUrl: '',
          bvid: bvid,
          aid: aid,
          cid: 1001,
          durationMs: (index == 0 ? 242 : 188) * 1000,
          localPath: file.path,
          favoriteFolderId: 100,
        ),
        streamId: 30280,
        qualityLabel: '192K',
        status: CacheStatus.completed,
        receivedBytes: 3,
        totalBytes: 3,
        createdAtMs: 1,
        localPath: file.path,
      );
    }

    SharedPreferences.setMockInitialValues({
      'library.cache_tasks': jsonEncode([
        makeTask(0, audioFile1).toJson(),
        makeTask(1, audioFile2).toJson(),
      ]),
    });
    final preferences = await SharedPreferences.getInstance();
    final fixtures = await _pumpFavorites(
      tester,
      preferences: preferences,
      secureStore: secureStore,
      adapter: adapter,
      storagePaths: storagePaths,
    );
    final container = fixtures.container;
    expect(find.text('缓存歌曲一'), findsOneWidget);
    expect(find.text('缓存歌曲二'), findsOneWidget);

    final repository = container.read(favoritesCacheRepositoryProvider);
    String? coverPath1;
    String? coverPath2;
    for (var i = 0; i < 200; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      coverPath1 = repository.coverPathFor(folderId: 100, url: coverUrl1);
      coverPath2 = repository.coverPathFor(folderId: 100, url: coverUrl2);
      if (coverPath1 != null && coverPath2 != null) break;
    }
    expect(coverPath1, isNotNull);
    expect(coverPath2, isNotNull);
    expect(File(coverPath1!).existsSync(), isTrue);
    expect(File(coverPath2!).existsSync(), isTrue);

    await tester.tap(find.text('批量操作'));
    await tester.pump();
    expect(find.byType(Checkbox), findsNWidgets(2));
    await tester.tap(find.byType(Checkbox).at(0));
    await tester.pump();
    await tester.tap(find.byType(Checkbox).at(1));
    await tester.pump();
    expect(find.text('已选 2 首'), findsOneWidget);

    await tester.tap(find.text('移出收藏夹（2）'));
    await tester.pumpAndSettle();
    expect(find.text('移出收藏夹？'), findsOneWidget);
    expect(find.textContaining('清除它们的本地缓存'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '移出'));
    await tester.pump();
    for (var i = 0; i < 200; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      if (container.read(cacheControllerProvider).isEmpty &&
          !audioFile1.existsSync() &&
          !audioFile2.existsSync() &&
          !File(coverPath1).existsSync() &&
          !File(coverPath2).existsSync()) {
        break;
      }
    }
    await tester.pump();

    final dealRequests = adapter.requests
        .where((request) => request.uri.path == '/x/v3/fav/resource/deal')
        .toList();
    expect(dealRequests, hasLength(2));
    expect(dealRequests.map((request) => request.data['rid']).toSet(), {
      170001,
      170002,
    });
    expect(
      dealRequests.every((request) => request.data['del_media_ids'] == '100'),
      isTrue,
    );
    expect(find.text('收藏夹是空的'), findsOneWidget);
    expect(find.text('默认收藏夹 · 0'), findsOneWidget);
    expect(container.read(cacheControllerProvider), isEmpty);
    expect(
      container.read(localLibraryRepositoryProvider).loadCacheTasks(),
      isEmpty,
    );
    expect(audioFile1.existsSync(), isFalse);
    expect(audioFile2.existsSync(), isFalse);
    expect(File(coverPath1).existsSync(), isFalse);
    expect(File(coverPath2).existsSync(), isFalse);

    final snapshot = repository.load()!;
    expect(snapshot.pages[100]!.items, isEmpty);
    final raw = jsonDecode(
      storagePaths.favoritesMetadataFile.readAsStringSync(),
    ) as Map<String, dynamic>;
    expect((raw['audio_refs'] as Map).containsKey('BV1xx411c7mD'), isFalse);
    expect((raw['audio_refs'] as Map).containsKey('BV1yy411c7mE'), isFalse);
    final pageItems = (((raw['pages'] as Map)['100'] as Map)['items'] as List);
    expect(pageItems, isEmpty);
  });

  testWidgets('断网时点击已缓存歌曲直接本地播放且不请求未缓存条目', (tester) async {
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
    await secureStore.write(
      'bilibili.cached_user',
      jsonEncode({
        'mid': 42,
        'uname': '测试用户',
        'face': '',
        'level': 5,
        'vipStatus': 0,
        'vipType': 0,
      }),
    );
    final appDataDirectory = Directory.systemTemp.createTempSync(
      'musplay-fav-offline-mix-',
    );
    addTearDown(() {
      if (appDataDirectory.existsSync()) {
        appDataDirectory.deleteSync(recursive: true);
      }
    });
    final storagePaths = AppStoragePaths(appDataDirectory);
    storagePaths.ensureDirectories();
    final folderDirectory = storagePaths.folderDirectory('100');
    folderDirectory.createSync(recursive: true);
    final audioFile = File(
      '${folderDirectory.path}${Platform.pathSeparator}audio_cached.m4s',
    );
    audioFile.writeAsBytesSync([1, 2, 3]);

    final seedRepository = FavoritesCacheRepository(
      storagePaths,
      createBilibiliDio(adapter: _ApiFixture(online: false).build()),
    );
    await seedRepository.save(
      CachedFavorites(
        folders: const [
          FavoriteFolder(
            mediaId: 100,
            title: '默认收藏夹',
            mediaCount: 2,
            coverUrl: '',
          ),
        ],
        selectedFolderId: 100,
        pages: {
          100: CachedFavoritePage(
            items: [
              FavoriteVideo(
                aid: 170001,
                bvid: 'BV1xx411c7mD',
                title: '缓存歌曲',
                author: 'UP 主甲',
                coverUrl: '',
                durationSeconds: 242,
                audioPath: audioFile.path,
              ),
              const FavoriteVideo(
                aid: 170002,
                bvid: 'BV1yy411c7mE',
                title: '未缓存歌曲',
                author: 'UP 主乙',
                coverUrl: '',
                durationSeconds: 188,
              ),
            ],
            hasMore: false,
            page: 1,
          ),
        },
      ),
    );
    seedRepository.dispose();

    SharedPreferences.setMockInitialValues({
      'library.cache_tasks': jsonEncode([
        CacheTask(
          id: 'BV1xx411c7mD:1001|30280|dash',
          track: StoredTrack(
            id: 'BV1xx411c7mD:1001',
            title: '缓存歌曲',
            author: 'UP 主甲',
            coverUrl: '',
            bvid: 'BV1xx411c7mD',
            aid: 170001,
            cid: 1001,
            durationMs: 242000,
            localPath: audioFile.path,
            favoriteFolderId: 100,
          ),
          streamId: 30280,
          qualityLabel: '192K',
          status: CacheStatus.completed,
          receivedBytes: 3,
          totalBytes: 3,
          createdAtMs: 1,
          localPath: audioFile.path,
        ).toJson(),
      ]),
    });
    final preferences = await SharedPreferences.getInstance();
    final offlineAdapter = _ApiFixture(online: false).build();
    final offline = await _pumpFavorites(
      tester,
      preferences: preferences,
      secureStore: secureStore,
      adapter: offlineAdapter,
      storagePaths: storagePaths,
    );

    expect(find.text('缓存歌曲'), findsOneWidget);
    expect(find.text('未缓存歌曲'), findsOneWidget);

    await tester.tap(find.text('缓存歌曲'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    final coordinator = offline.container.read(playbackCoordinatorProvider);
    expect(coordinator.state.currentItem?.title, '缓存歌曲');
    expect(coordinator.state.currentItem?.localPath, audioFile.path);
    expect(coordinator.state.queue.map((item) => item.title).toList(), [
      '缓存歌曲',
      '未缓存歌曲',
    ]);
    // 离线时仅尝试详情解析（确认是否多 P，失败后回退本地缓存）；
    // 不发起任何播放地址 / 音频流请求。
    final playUrlRequests = offlineAdapter.requests
        .where((request) => request.uri.path.contains('playurl'))
        .length;
    expect(playUrlRequests, 0);
  });

  testWidgets('缓存整个收藏夹列表：断网显示全部收藏夹标签，切换无离线提示闪烁', (tester) async {
    var online = true;
    var delayFolder200 = false;
    final folders = [
      {'id': 100, 'title': '默认收藏夹', 'media_count': 1},
      {'id': 200, 'title': '音乐收藏', 'media_count': 1},
    ];
    Map<String, dynamic> folderItems(int id, String title) => {
      'info': {'title': id == 100 ? '默认收藏夹' : '音乐收藏'},
      'has_more': false,
      'medias': [
        {
          'aid': id * 10,
          'bvid': 'BV$id',
          'title': title,
          'duration': 100,
          'upper': {'mid': 1, 'name': 'UP 主'},
        },
      ],
    };
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/x/web-interface/nav') {
        if (!online) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        }
        return _json({
          'code': 0,
          'data': {
            'isLogin': true,
            'mid': 42,
            'uname': '测试用户',
            'face': '',
            'level_info': {'current_level': 5},
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (!online) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      if (options.uri.path == '/x/v3/fav/folder/created/list-all') {
        return _json({
          'code': 0,
          'data': {'list': folders},
        });
      }
      if (options.uri.path == '/x/v3/fav/resource/list') {
        final mediaId = options.uri.queryParameters['media_id'];
        if (mediaId == '200' && delayFolder200) {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        }
        return _json({
          'code': 0,
          'data': mediaId == '200'
              ? folderItems(200, '音乐收藏的歌曲')
              : folderItems(100, '默认收藏夹的歌曲'),
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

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
    final tempDir = Directory.systemTemp.createTempSync('musplay-fav-multi-');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final storagePaths = AppStoragePaths(tempDir);

    Future<_Fixtures> pump() => _pumpFavorites(
      tester,
      preferences: preferences,
      secureStore: secureStore,
      adapter: adapter,
      storagePaths: storagePaths,
    );

    // 在线先浏览收藏夹 100（收藏夹 200 未缓存），用于后续测试未缓存页断网场景。
    final first = await pump();
    expect(find.text('默认收藏夹的歌曲'), findsOneWidget);
    expect(find.text('音乐收藏 · 1'), findsOneWidget);
    // 在线切换：切换过程中与完成后都不显示「当前无网络」提示。
    delayFolder200 = true;
    await tester.tap(find.text('音乐收藏 · 1'));
    await tester.pump();
    expect(find.text('当前无网络，正在显示本地缓存的收藏夹内容'), findsNothing);
    expect(find.text('音乐收藏 · 1'), findsOneWidget);
    expect(find.text('默认收藏夹 · 1'), findsOneWidget);
    delayFolder200 = false;
    await tester.pumpAndSettle();
    expect(find.text('音乐收藏的歌曲'), findsOneWidget);
    expect(find.text('当前无网络，正在显示本地缓存的收藏夹内容'), findsNothing);
    first.container.dispose();
    await tester.pump(const Duration(milliseconds: 100));

    // 断网重开：显示所有收藏夹标签与离线提示，切换收藏夹展示本地缓存且不闪烁。
    online = false;
    final second = await pump();
    expect(find.text('当前无网络，正在显示本地缓存的收藏夹内容'), findsOneWidget);
    expect(find.text('默认收藏夹 · 1'), findsOneWidget);
    expect(find.text('音乐收藏 · 1'), findsOneWidget);
    expect(find.text('加载失败'), findsNothing);

    await tester.tap(find.text('默认收藏夹 · 1'));
    await tester.pump();
    expect(find.text('默认收藏夹的歌曲'), findsOneWidget);
    expect(find.text('当前无网络，正在显示本地缓存的收藏夹内容'), findsOneWidget);
    expect(find.text('加载失败'), findsNothing);

    await tester.tap(find.text('音乐收藏 · 1'));
    await tester.pump();
    expect(find.text('音乐收藏的歌曲'), findsOneWidget);
    expect(find.text('当前无网络，正在显示本地缓存的收藏夹内容'), findsOneWidget);
    await tester.pumpAndSettle();
    second.container.dispose();
    await tester.pump(const Duration(milliseconds: 100));
  });
}

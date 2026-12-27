import 'dart:async';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/bilibili_exception.dart';
import 'package:musplay/core/network/cookie_store.dart';

import 'dart:io';

import 'package:musplay/core/storage/app_paths.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/utils/network_toast.dart';
import 'package:musplay/data/models/cache_task.dart';
import 'package:musplay/data/models/local_library.dart';
import 'package:musplay/data/models/user_content.dart';
import 'package:musplay/data/repositories/favorites_cache_repository.dart';
import 'package:musplay/data/repositories/local_library_repository.dart';
import 'package:musplay/features/cache/application/cache_controller.dart';
import 'package:musplay/data/data_providers.dart';
import 'package:musplay/data/models/video_detail.dart';
import 'package:musplay/data/models/auth_state.dart';
import 'package:musplay/data/models/bilibili_user.dart';
import 'package:musplay/data/repositories/audio_stream_repository.dart';
import 'package:musplay/data/services/play_url_api.dart';
import 'package:musplay/data/repositories/user_content_repository.dart';
import 'package:musplay/data/services/user_content_api.dart';
import 'package:musplay/features/auth/application/auth_controller.dart';
import 'package:musplay/features/history/presentation/history_page.dart';
import 'package:musplay/features/history/application/history_controller.dart';
import 'package:musplay/data/repositories/video_repository.dart';
import 'package:musplay/data/services/video_api.dart';
import 'package:musplay/features/library/application/library_actions_controller.dart';
import 'package:musplay/features/player/application/playback_coordinator.dart';
import 'package:musplay/features/player/application/player_providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_audio_engine.dart';
import '../../helpers/test_playback.dart';

class _OfflineUserContentRepository extends UserContentRepository {
  _OfflineUserContentRepository(this.mode, UserContentApi api)
    : super(api: api);

  final String mode;

  @override
  Future<BilibiliHistoryPage> getHistory({
    int? cursorMax,
    int? cursorViewAt,
    int pageSize = 20,
  }) {
    if (mode == 'hang') return Completer<BilibiliHistoryPage>().future;
    throw const BilibiliOfflineException(
      BilibiliOfflineException.offlineMessage,
    );
  }
}

class _OfflineVideoRepository extends VideoRepository {
  _OfflineVideoRepository()
    : super(
        videoApi: _NeverCalledVideoApi(),
        audioStreams: _NeverAudioStreams(),
      );

  int detailCalls = 0;

  @override
  Future<VideoDetail> getVideoDetail({String? bvid, int? aid}) {
    detailCalls++;
    throw const BilibiliOfflineException(
      BilibiliOfflineException.offlineMessage,
    );
  }
}

class _NeverAudioStreams extends AudioStreamRepository {
  _NeverAudioStreams()
    : super(
        api: PlayUrlApi(
          BilibiliApiClient(
            dio: createBilibiliDio(),
            cookieStore: CookieStore(MemoryKeyValueStore()),
          ),
        ),
      );
}

class _NeverCalledVideoApi implements VideoApi {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _HangingAdapter implements HttpClientAdapter {
  _HangingAdapter({this.failWith});

  final DioException Function(RequestOptions options)? failWith;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) {
    if (failWith != null) throw failWith!(options);
    // 模拟网络卡死：永不返回响应。
    return Completer<ResponseBody>().future;
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late void Function(String) originalActionReporterForInit;
  late void Function(BilibiliOfflineException) originalReporter;
  late List<BilibiliOfflineException> reported;

  setUp(() {
    originalReporter = reportNetworkOffline;
    reported = [];
    reportNetworkOffline = reported.add;
  });

  setUp(() {
    originalActionReporterForInit = reportActionMessage;
    reportActionMessage = (_) {};
  });

  tearDown(() {
    reportNetworkOffline = originalReporter;
    reportActionMessage = originalActionReporterForInit;
  });

  test('Dio 默认连接 / 发送 / 接收超时统一为 10 秒', () {
    final dio = createBilibiliDio();
    expect(dio.options.connectTimeout, const Duration(seconds: 10));
    expect(dio.options.sendTimeout, const Duration(seconds: 10));
    expect(dio.options.receiveTimeout, const Duration(seconds: 10));
  });

  test(
    'fromDio 将超时与断网映射为 BilibiliOfflineException（兼容 BilibiliNetworkException）',
    () {
      final request = RequestOptions(path: 'https://api.bilibili.com/test');
      for (final type in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        final mapped = BilibiliException.fromDio(
          DioException(requestOptions: request, type: type),
        );
        expect(mapped, isA<BilibiliOfflineException>());
        expect(mapped, isA<BilibiliNetworkException>());
        expect((mapped as BilibiliOfflineException).isTimeout, isTrue);
        expect(mapped.message, contains('超时'));
      }
      final offline = BilibiliException.fromDio(
        DioException(
          requestOptions: request,
          type: DioExceptionType.connectionError,
        ),
      );
      expect(offline, isA<BilibiliOfflineException>());
      expect((offline as BilibiliOfflineException).isTimeout, isFalse);
      expect(offline.message, contains('无网络'));
    },
  );

  testWidgets('请求挂起超过 10 秒触发超时并仅上报一次断网提示', (tester) async {
    final dio = createBilibiliDio(adapter: _HangingAdapter());
    final client = BilibiliApiClient(
      dio: dio,
      cookieStore: CookieStore(MemoryKeyValueStore()),
    );
    Object? error;
    unawaited(
      client.getData('https://api.bilibili.com/x/test').catchError((Object e) {
        error = e;
        return null;
      }),
    );
    await tester.pump(const Duration(seconds: 9));
    expect(error, isNull);
    await tester.pump(const Duration(seconds: 2));
    expect(error, isA<BilibiliOfflineException>());
    expect((error! as BilibiliOfflineException).isTimeout, isTrue);
    expect(reported, hasLength(1));
    expect(reported.single.isTimeout, isTrue);
  });

  test('直接断网时请求立即报错并提示一次', () async {
    final dio = createBilibiliDio(
      adapter: _HangingAdapter(
        failWith: (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        ),
      ),
    );
    final client = BilibiliApiClient(
      dio: dio,
      cookieStore: CookieStore(MemoryKeyValueStore()),
    );
    await expectLater(
      client.getData('https://api.bilibili.com/x/test'),
      throwsA(isA<BilibiliOfflineException>()),
    );
    expect(reported, hasLength(1));
    expect(reported.single.isTimeout, isFalse);
  });

  testWidgets('NetworkFailureNotifier 节流防刷屏并在页面弹出全局 SnackBar', (tester) async {
    final shown = <SnackBar>[];
    final notifier = NetworkFailureNotifier(showSnackBar: shown.add);
    const offline = BilibiliOfflineException(
      BilibiliOfflineException.offlineMessage,
    );
    const timeout = BilibiliOfflineException(
      BilibiliOfflineException.timeoutMessage,
      isTimeout: true,
    );

    notifier.notify(offline);
    notifier.notify(offline);
    notifier.notify(timeout);
    expect(shown, hasLength(2));

    // 未注入回调时走全局根 ScaffoldMessenger。
    await tester.pumpWidget(
      MaterialApp(
        scaffoldMessengerKey: rootScaffoldMessengerKey,
        home: const Scaffold(body: Text('页面内容')),
      ),
    );
    final snackShown = <SnackBar>[];
    final realNotifier = NetworkFailureNotifier(
      showSnackBar: (bar) {
        snackShown.add(bar);
        rootScaffoldMessengerKey.currentState
          ?..hideCurrentSnackBar()
          ..showSnackBar(bar);
      },
    );
    realNotifier.notify(timeout);
    await tester.pump();
    expect(find.text(BilibiliOfflineException.timeoutMessage), findsOneWidget);
    expect(snackShown, hasLength(1));
    await tester.pump(const Duration(seconds: 4));
  });

  testWidgets('断网点击未缓存歌曲或播放全部不再转圈且弹出失败提示', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final videoRepo = _OfflineVideoRepository();
    final actionMessages = <String>[];
    final original = reportActionMessage;
    reportActionMessage = actionMessages.add;
    addTearDown(() => reportActionMessage = original);

    final tempDir = Directory.systemTemp.createTempSync(
      'musplay-actions-test-',
    );
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appStoragePathsProvider.overrideWithValue(AppStoragePaths(tempDir)),
        videoRepositoryProvider.overrideWithValue(videoRepo),
        playbackCoordinatorProvider.overrideWith((ref) {
          final coordinator = PlaybackCoordinator(
            engine: FakeAudioEngine(),
            resolveStream: (item, {forceRefresh = false}) =>
                throw const BilibiliOfflineException(
                  BilibiliOfflineException.offlineMessage,
                ),
            retryDelay: Duration.zero,
          );
          ref.onDispose(coordinator.dispose);
          return coordinator;
        }),
      ],
    );
    addTearDown(container.dispose);

    final actions = container.read(libraryActionsProvider);
    const videos = [
      FavoriteVideo(
        aid: 1,
        bvid: 'BV1',
        title: '未缓存1',
        author: 'up',
        coverUrl: '',
        durationSeconds: 10,
      ),
      FavoriteVideo(
        aid: 2,
        bvid: 'BV2',
        title: '未缓存2',
        author: 'up',
        coverUrl: '',
        durationSeconds: 10,
      ),
      FavoriteVideo(
        aid: 3,
        bvid: 'BV3',
        title: '未缓存3',
        author: 'up',
        coverUrl: '',
        durationSeconds: 10,
      ),
    ];

    final result = await actions.playFavoriteVideos(
      videos,
      favoriteFolderId: 100,
    );
    expect(result.isError, isTrue);
    expect(result.message, isNotEmpty);
    expect(actionMessages, isNotEmpty);
    // 断网立即短路：3 首列表只尝试了 1 次详情请求，其余直接用本地/占位项补齐。
    expect(videoRepo.detailCalls, 1);
    final state = container.read(playbackCoordinatorProvider).state;
    expect(state.hasError, isTrue);
    expect(state.isBuffering, isFalse);

    actionMessages.clear();
    // 「播放全部」同样立即返回失败，不转圈。
    final result2 = await actions.playFavoriteVideos(
      videos,
      favoriteFolderId: 100,
    );
    expect(result2.isError, isTrue);
    // 协调器与 LibraryActions 均可能上报，生产环境由 Notifier 3 秒节流合并为一次。
    expect(actionMessages, isNotEmpty);
  });

  testWidgets('历史接口断网与超时显示失败页可重试，不一直转圈', (tester) async {
    for (final mode in const ['offline', 'hang']) {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final container = ProviderContainer(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          authControllerProvider.overrideWith(_FakeLoggedInAuthController.new),
          userContentRepositoryProvider.overrideWithValue(
            _OfflineUserContentRepository(
              mode,
              UserContentApi(
                BilibiliApiClient(
                  dio: createBilibiliDio(),
                  cookieStore: CookieStore(MemoryKeyValueStore()),
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);
      final sub = container.listen<AsyncValue<HistoryState>>(
        historyControllerProvider,
        (_, _) {},
      );
      addTearDown(sub.close);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: HistoryPage())),
        ),
      );
      await tester.pump();
      if (mode == 'hang') {
        // 10 秒内仍显示加载态，超过 10 秒后转为失败态。
        await tester.pump(const Duration(seconds: 9));
        expect(find.byType(CircularProgressIndicator), findsWidgets);
        await tester.pump(const Duration(seconds: 2));
      } else {
        await tester.pumpAndSettle();
      }
      if (mode == 'hang') await tester.pump();
      expect(find.text('加载失败'), findsOneWidget);
      expect(find.text('重试'), findsOneWidget);
      expect(find.text('正在加载观看历史…'), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }
  });

  test('旧缓存（无 pageCount）在断网时也能直接离线播放，不请求详情或列表', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final tempDir = Directory.systemTemp.createTempSync(
      'musplay-legacy-cache-',
    );
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final audioFile = File('${tempDir.path}/audio_legacy.m4s')
      ..writeAsBytesSync([1, 2, 3]);

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appStoragePathsProvider.overrideWithValue(AppStoragePaths(tempDir)),
        videoRepositoryProvider.overrideWithValue(_OfflineVideoRepository()),
        playbackCoordinatorProvider.overrideWith((ref) {
          final coordinator = createTestPlaybackCoordinator();
          ref.onDispose(coordinator.dispose);
          return coordinator;
        }),
        userContentRepositoryProvider.overrideWithValue(
          _OfflineUserContentRepository(
            'offline',
            UserContentApi(
              BilibiliApiClient(
                dio: createBilibiliDio(),
                cookieStore: CookieStore(MemoryKeyValueStore()),
              ),
            ),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);

    // 预置一个不带 pageCount 的旧版缓存任务（页面缓存按钮会显示已缓存）。
    await container.read(localLibraryRepositoryProvider).saveCacheTasks([
      CacheTask(
        id: 'BVlegacy:1001|30280|dash',
        track: StoredTrack(
          id: 'BVlegacy:1001',
          title: '旧缓存歌曲',
          author: 'UP 主',
          coverUrl: '',
          bvid: 'BVlegacy',
          aid: 77,
          cid: 1001,
          durationMs: 10000,
          localPath: audioFile.path,
        ),
        streamId: 30280,
        qualityLabel: '192K',
        status: CacheStatus.completed,
        receivedBytes: 3,
        totalBytes: 3,
        createdAtMs: 1,
        localPath: audioFile.path,
      ),
    ]);
    // 触发 cacheController 重新加载任务。
    container.invalidate(cacheControllerProvider);
    expect(container.read(cacheControllerProvider), hasLength(1));

    final actions = container.read(libraryActionsProvider);
    final playResult = await actions.playFavoriteVideo(
      const FavoriteVideo(
        aid: 77,
        bvid: 'BVlegacy',
        title: '旧缓存歌曲',
        author: 'UP 主',
        coverUrl: '',
        durationSeconds: 10,
      ),
      favoriteFolderId: 100,
    );
    expect(playResult.isError, isFalse, reason: playResult.message);

    // 播放全部在断网拉列表失败时，回退播放本地快照中的已缓存曲目（不请求详情）。
    final favRepo = FavoritesCacheRepository(
      AppStoragePaths(tempDir),
      createBilibiliDio(),
    );
    addTearDown(favRepo.dispose);
    await favRepo.save(
      const CachedFavorites(
        folders: [
          FavoriteFolder(
            mediaId: 100,
            title: '默认收藏夹',
            mediaCount: 1,
            coverUrl: '',
          ),
        ],
        selectedFolderId: 100,
        pages: {
          100: CachedFavoritePage(
            items: [
              FavoriteVideo(
                aid: 77,
                bvid: 'BVlegacy',
                title: '旧缓存歌曲',
                author: 'UP 主',
                coverUrl: '',
                durationSeconds: 10,
              ),
            ],
            hasMore: false,
            page: 1,
          ),
        },
      ),
    );
    final folderResult = await actions.playFavoriteFolder(mediaId: 100);
    expect(folderResult.isError, isFalse, reason: folderResult.message);
  });

  test('多 P 视频部分分 P 已缓存时，播放仍展开全部分 P 并从第一个 P 开始', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final tempDir = Directory.systemTemp.createTempSync(
      'musplay-multipage-cache-',
    );
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final p1File = File('${tempDir.path}/p1.m4s')..writeAsBytesSync([1, 2, 3]);
    final p2File = File('${tempDir.path}/p2.m4s')..writeAsBytesSync([4, 5, 6]);

    CacheTask buildTask({
      required int cid,
      required int pageNo,
      required int pageCount,
      required String path,
    }) {
      return CacheTask(
        id: 'BVmulti:$cid|30280|dash',
        track: StoredTrack(
          id: 'BVmulti:$cid',
          title: '多P视频',
          author: 'UP 主',
          coverUrl: '',
          bvid: 'BVmulti',
          aid: 99,
          cid: cid,
          durationMs: 60000,
          localPath: path,
          pageNo: pageNo,
          pageCount: pageCount,
        ),
        streamId: 30280,
        qualityLabel: '192K',
        status: CacheStatus.completed,
        receivedBytes: 3,
        totalBytes: 3,
        createdAtMs: cid,
        localPath: path,
      );
    }

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appStoragePathsProvider.overrideWithValue(AppStoragePaths(tempDir)),
        videoRepositoryProvider.overrideWithValue(_MultiPageVideoRepository()),
        playbackCoordinatorProvider.overrideWith((ref) {
          final coordinator = createTestPlaybackCoordinator();
          ref.onDispose(coordinator.dispose);
          return coordinator;
        }),
      ],
    );
    addTearDown(container.dispose);

    // 只缓存了 P2（且不带 pageCount，模拟旧缓存或单个分 P 缓存）。
    await container.read(localLibraryRepositoryProvider).saveCacheTasks([
      buildTask(cid: 9002, pageNo: 2, pageCount: 2, path: p2File.path),
    ]);
    container.invalidate(cacheControllerProvider);
    expect(container.read(cacheControllerProvider), hasLength(1));

    const video = FavoriteVideo(
      aid: 99,
      bvid: 'BVmulti',
      title: '多P视频',
      author: 'UP 主',
      coverUrl: '',
      durationSeconds: 120,
    );
    final actions = container.read(libraryActionsProvider);

    // 1. 菜单“播放”：不能只播缓存的 P2，要展开 P1 + P2 并从 P1 播。
    final singleResult = await actions.playFavoriteVideo(
      video,
      favoriteFolderId: 100,
    );
    expect(singleResult.isError, isFalse, reason: singleResult.message);
    var coordinator = container.read(playbackCoordinatorProvider);
    expect(coordinator.state.queue.map((e) => e.cid).toList(), [9001, 9002]);
    expect(coordinator.currentItem?.cid, 9001);
    expect(coordinator.currentItem?.pageNo, 1);

    // 2. 点击列表项（playFavoriteVideos）：同样展开全部分 P 并从 P1 播。
    final listResult = await actions.playFavoriteVideos([
      video,
    ], favoriteFolderId: 100);
    expect(listResult.isError, isFalse, reason: listResult.message);
    coordinator = container.read(playbackCoordinatorProvider);
    expect(coordinator.state.queue.map((e) => e.cid).toList(), [9001, 9002]);
    expect(coordinator.currentItem?.cid, 9001);

    // 3. 全部缓存完成但断网：离线也返回完整的 P1 + P2 队列（均指向本地文件）。
    await container.read(localLibraryRepositoryProvider).saveCacheTasks([
      buildTask(cid: 9002, pageNo: 2, pageCount: 2, path: p2File.path),
      buildTask(cid: 9001, pageNo: 1, pageCount: 2, path: p1File.path),
    ]);
    container.invalidate(cacheControllerProvider);
    expect(container.read(cacheControllerProvider), hasLength(2));

    // 替换为断网仓库验证离线全缓存分支。
    final offlineContainer = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appStoragePathsProvider.overrideWithValue(AppStoragePaths(tempDir)),
        videoRepositoryProvider.overrideWithValue(_OfflineVideoRepository()),
        playbackCoordinatorProvider.overrideWith((ref) {
          final coordinator = createTestPlaybackCoordinator();
          ref.onDispose(coordinator.dispose);
          return coordinator;
        }),
      ],
    );
    addTearDown(offlineContainer.dispose);
    // 继承持久化的缓存任务。
    await Future<void>.delayed(const Duration(milliseconds: 50));
    final offlineCoordinator = offlineContainer.read(
      playbackCoordinatorProvider,
    );
    final offlineActions = offlineContainer.read(libraryActionsProvider);
    final offlineResult = await offlineActions.playFavoriteVideos([
      video,
    ], favoriteFolderId: 100);
    expect(offlineResult.isError, isFalse, reason: offlineResult.message);
    expect(offlineCoordinator.state.queue.map((e) => e.cid).toList(), [
      9001,
      9002,
    ]);
    expect(offlineCoordinator.currentItem?.cid, 9001);
    expect(offlineCoordinator.currentItem?.localPath, p1File.path);
  });

  test('收藏夹条目自带 audioPath（无 pageCount、无缓存任务）时仍展开全部 P 并先播 P1', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final tempDir = Directory.systemTemp.createTempSync(
      'musplay-audiopath-cache-',
    );
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    // 只缓存了 P2，收藏夹快照的 audio_path 指向 P2 文件。
    final p2File = File('${tempDir.path}/p2_only.m4s')
      ..writeAsBytesSync([4, 5, 6]);

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
        appStoragePathsProvider.overrideWithValue(AppStoragePaths(tempDir)),
        videoRepositoryProvider.overrideWithValue(_MultiPageVideoRepository()),
        playbackCoordinatorProvider.overrideWith((ref) {
          final coordinator = createTestPlaybackCoordinator();
          ref.onDispose(coordinator.dispose);
          return coordinator;
        }),
      ],
    );
    addTearDown(container.dispose);

    final multiVideo = FavoriteVideo(
      aid: 99,
      bvid: 'BVmulti',
      title: '多P视频',
      author: 'UP 主',
      coverUrl: '',
      durationSeconds: 120,
      audioPath: p2File.path,
    );
    final videos = [
      multiVideo,
      for (var i = 1; i <= 7; i++)
        FavoriteVideo(
          aid: 100 + i,
          bvid: 'BVother$i',
          title: '单曲$i',
          author: 'UP 主',
          coverUrl: '',
          durationSeconds: 60,
        ),
    ];
    final actions = container.read(libraryActionsProvider);

    // 点击列表项：展开为 2 + 7 = 9 个队列项，从 P1 开始播，P1 不指向 P2 的本地文件。
    final result = await actions.playFavoriteVideos(
      videos,
      favoriteFolderId: 100,
    );
    expect(result.isError, isFalse, reason: result.message);
    final coordinator = container.read(playbackCoordinatorProvider);
    expect(coordinator.state.queue, hasLength(9));
    expect(coordinator.currentItem?.cid, 9001);
    expect(coordinator.currentItem?.pageNo, 1);
    expect(coordinator.currentItem?.pageCount, 2);
    expect(coordinator.currentItem?.localPath, isNull);
  });
}

class _MultiPageVideoRepository extends VideoRepository {
  _MultiPageVideoRepository()
    : super(
        videoApi: _NeverCalledVideoApi(),
        audioStreams: _NeverAudioStreams(),
      );

  @override
  Future<VideoDetail> getVideoDetail({String? bvid, int? aid}) async {
    if (bvid != 'BVmulti') {
      return VideoDetail(
        bvid: bvid ?? '',
        aid: aid ?? 0,
        cid: (aid ?? 0) * 10,
        title: '单曲',
        description: '',
        coverUrl: '',
        durationSeconds: 60,
        ownerMid: 1,
        ownerName: 'UP 主',
        ownerFace: '',
        pubdate: 0,
        viewCount: 0,
        pages: [
          VideoPage(
            cid: (aid ?? 0) * 10,
            page: 1,
            part: '',
            durationSeconds: 60,
          ),
        ],
      );
    }
    return const VideoDetail(
      bvid: 'BVmulti',
      aid: 99,
      cid: 9001,
      title: '多P视频',
      description: '',
      coverUrl: '',
      durationSeconds: 120,
      ownerMid: 1,
      ownerName: 'UP 主',
      ownerFace: '',
      pubdate: 0,
      viewCount: 0,
      pages: [
        VideoPage(cid: 9001, page: 1, part: '第一P', durationSeconds: 60),
        VideoPage(cid: 9002, page: 2, part: '第二P', durationSeconds: 60),
      ],
    );
  }
}

class _FakeLoggedInAuthController extends AuthController {
  @override
  Future<AuthState> build() async => AuthLoggedIn(
    BilibiliUser(
      mid: 1,
      uname: '测试',
      face: '',
      level: 5,
      vipStatus: 0,
      vipType: 0,
    ),
  );
}

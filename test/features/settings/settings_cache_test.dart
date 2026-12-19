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
import 'package:musplay/data/models/cache_task.dart';
import 'package:musplay/data/models/local_library.dart';
import 'package:musplay/data/models/user_content.dart';
import 'package:musplay/data/repositories/favorites_cache_repository.dart';
import 'package:musplay/features/cache/application/cache_controller.dart';
import 'package:musplay/features/settings/presentation/settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

ResponseBody _json(Map<String, dynamic> body) => ResponseBody.fromString(
  jsonEncode(body),
  200,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

class _FakeAdapter implements HttpClientAdapter {
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => _json({
    'code': -101,
    'data': {'isLogin': false},
  });

  @override
  void close({bool force = false}) {}
}

void main() {
  testWidgets('设置页可清理所有离线缓存且保留收藏夹快照', (tester) async {
    tester.view.physicalSize = const Size(1280, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final tempDirectory = Directory.systemTemp.createTempSync(
      'musplay-settings-cache-',
    );
    addTearDown(() {
      if (tempDirectory.existsSync()) {
        tempDirectory.deleteSync(recursive: true);
      }
    });
    final storagePaths = AppStoragePaths(tempDirectory);
    storagePaths.ensureDirectories();
    final folderDirectory = storagePaths.folderDirectory('100');
    folderDirectory.createSync(recursive: true);
    final cachedFile = File(
      '${folderDirectory.path}${Platform.pathSeparator}audio_sample.m4s',
    );
    cachedFile.writeAsBytesSync([1, 2, 3, 4]);
    final thumbnailFile = File(
      '${folderDirectory.path}${Platform.pathSeparator}thumb_sample.png',
    );
    thumbnailFile.writeAsBytesSync([5, 6, 7]);
    final dio = createBilibiliDio(adapter: _FakeAdapter());
    final seedRepository = FavoritesCacheRepository(storagePaths, dio);
    await seedRepository.save(
      CachedFavorites(
        folders: const [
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
                aid: 170001,
                bvid: 'BV1xx411c7mD',
                title: '已缓存歌曲',
                author: 'UP 主',
                coverUrl: '',
                durationSeconds: 242,
                audioPath: cachedFile.path,
              ),
            ],
            hasMore: false,
            page: 1,
          ),
        },
      ),
    );
    seedRepository.dispose();

    final task = CacheTask(
      id: 'BV1xx411c7mD:1001|30280|dash',
      track: StoredTrack(
        id: 'BV1xx411c7mD:1001',
        title: '已缓存歌曲',
        author: 'UP 主',
        coverUrl: '',
        bvid: 'BV1xx411c7mD',
        aid: 170001,
        cid: 1001,
        durationMs: 242000,
        preferredStreamId: 30280,
        preferredQualityLabel: '192K',
        localPath: cachedFile.path,
      ),
      streamId: 30280,
      qualityLabel: '192K',
      status: CacheStatus.completed,
      receivedBytes: 4,
      totalBytes: 4,
      createdAtMs: 1,
      localPath: cachedFile.path,
    );
    SharedPreferences.setMockInitialValues({
      'library.cache_tasks': jsonEncode([task.toJson()]),
    });
    final preferences = await SharedPreferences.getInstance();
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        appStoragePathsProvider.overrideWithValue(storagePaths),
        dioProvider.overrideWithValue(dio),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: Scaffold(body: SettingsPage())),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('已缓存 1 首音频'), findsOneWidget);
    expect(find.text('全局快捷键'), findsOneWidget);
    final clearButton = find.widgetWithText(OutlinedButton, '清理所有缓存');
    await tester.ensureVisible(clearButton);
    await tester.pumpAndSettle();
    expect(tester.widget<OutlinedButton>(clearButton).onPressed, isNotNull);

    await tester.tap(clearButton);
    await tester.pumpAndSettle();
    expect(find.text('清理所有缓存？'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '清理'));
    await tester.pump();
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 30));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      if (container.read(cacheControllerProvider).isEmpty &&
          !cachedFile.existsSync()) {
        break;
      }
    }
    await tester.pump(const Duration(milliseconds: 300));

    expect(container.read(cacheControllerProvider), isEmpty);
    expect(cachedFile.existsSync(), isFalse);
    expect(find.byType(SnackBar), findsNothing);
    // 清理音频缓存不影响 favorites.json 与收藏夹目录中的缩略图
    expect(thumbnailFile.existsSync(), isTrue);
    expect(storagePaths.favoritesMetadataFile.existsSync(), isTrue);
    final verifyRepository = FavoritesCacheRepository(storagePaths, dio);
    final snapshot = verifyRepository.load();
    expect(snapshot?.folders.single.title, '默认收藏夹');
    expect(snapshot?.pages[100]?.items.single.title, '已缓存歌曲');
    expect(snapshot?.pages[100]?.items.single.audioPath, isNull);
    verifyRepository.dispose();
  });
}

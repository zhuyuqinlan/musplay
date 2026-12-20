import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/app_paths.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/models/audio_stream.dart';
import 'package:musplay/data/models/cache_task.dart';
import 'package:musplay/features/cache/application/cache_controller.dart';
import 'package:musplay/features/player/domain/playback_item.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  _FakeAdapter(this.payload);

  final List<int> payload;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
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
  }

  @override
  void close({bool force = false}) {}
}

PlaybackItem _item() => const PlaybackItem(
  id: 'BV1xx411c7mD:1001',
  title: '测试音频',
  author: 'UP 主',
  coverUrl: '',
  bvid: 'BV1xx411c7mD',
  aid: 170001,
  cid: 1001,
  duration: Duration(seconds: 242),
  favoriteFolderId: 100,
);

AudioStream _stream(String baseUrl) => AudioStream(
  id: 30280,
  qualityLabel: '192K',
  codecs: 'mp4a.40.2',
  mimeType: 'audio/mp4',
  bandwidth: 192000,
  baseUrl: baseUrl,
  backupUrls: const [],
  source: AudioSource.dash,
  headers: const {'Referer': 'https://www.bilibili.com/', 'User-Agent': 'test'},
);

Future<CacheTask> _waitCompleted(
  ProviderContainer container,
  String taskId,
) async {
  for (var i = 0; i < 200; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final tasks = container.read(cacheControllerProvider);
    final task = tasks.where((t) => t.id == taskId).firstOrNull;
    if (task == null) continue;
    if (task.status == CacheStatus.completed) return task;
    if (task.status == CacheStatus.failed) {
      fail('缓存失败：${task.errorMessage}');
    }
  }
  fail('等待缓存完成超时');
}

void main() {
  test('缓存收藏音频、写入文件并支持删除与清理全部', () async {
    final tempDirectory = await Directory.systemTemp.createTemp(
      'musplay-cache-',
    );
    addTearDown(() async {
      if (tempDirectory.existsSync()) {
        await tempDirectory.delete(recursive: true);
      }
    });

    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final payload = utf8.encode('fake-audio-bytes');
    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        dioProvider.overrideWithValue(
          createBilibiliDio(adapter: _FakeAdapter(payload)),
        ),
        appStoragePathsProvider.overrideWithValue(
          AppStoragePaths(tempDirectory),
        ),
      ],
    );
    addTearDown(container.dispose);

    final item = _item();
    final stream = _stream('https://cdn.example/audio.m4s');
    final controller = container.read(cacheControllerProvider.notifier);
    expect(await controller.enqueue(item, stream), isTrue);

    final tasks = container.read(cacheControllerProvider);
    expect(tasks, hasLength(1));
    final completed = await _waitCompleted(container, tasks.single.id);
    expect(completed.localPath, isNotNull);
    final file = File(completed.localPath!);
    expect(file.existsSync(), isTrue);
    expect(file.path, contains('favorites${Platform.pathSeparator}100'));
    expect(file.uri.pathSegments.last, startsWith('audio_'));
    expect(await file.readAsBytes(), payload);
    expect(completed.receivedBytes, payload.length);
    expect(completed.totalBytes, payload.length);

    // 相同曲目与音质不会重复创建缓存任务。
    expect(await controller.enqueue(item, stream), isFalse);

    final cached = controller.cachedTrackFor(bvid: 'BV1xx411c7mD', aid: 170001);
    expect(cached, isNotNull);
    expect(cached!.localPath, completed.localPath);

    await controller.deleteTask(completed.id);
    expect(container.read(cacheControllerProvider), isEmpty);
    expect(file.existsSync(), isFalse);
    expect(controller.cachedTrackFor(bvid: 'BV1xx411c7mD'), isNull);

    // 搜索结果等非收藏夹曲目不会自动缓存音频，也不会创建缓存任务。
    const searchItem = PlaybackItem(
      id: 'BV1search:1001',
      title: '搜索结果视频',
      author: 'UP 主',
      coverUrl: '',
      bvid: 'BV1search',
      aid: 170099,
      cid: 1001,
      duration: Duration(seconds: 120),
    );
    await controller.autoCachePlayed(searchItem);
    expect(container.read(cacheControllerProvider), isEmpty);
    expect(await controller.enqueue(searchItem, stream), isFalse);
    expect(container.read(cacheControllerProvider), isEmpty);

    // 再次缓存后清理全部缓存，记录与文件一并删除。
    expect(await controller.enqueue(item, stream), isTrue);
    final again = await _waitCompleted(
      container,
      container.read(cacheControllerProvider).single.id,
    );
    await controller.clearAll();
    expect(container.read(cacheControllerProvider), isEmpty);
    expect(File(again.localPath!).existsSync(), isFalse);
  });
}

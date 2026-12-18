import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/models/audio_stream.dart';
import 'package:musplay/data/models/download_task.dart';
import 'package:musplay/features/download/application/download_controller.dart';
import 'package:musplay/features/player/domain/playback_item.dart';
import 'package:musplay/features/playlist/application/local_library_controller.dart';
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

void main() {
  test('创建下载任务、写入文件并登记本地音乐', () async {
    final tempDirectory = await Directory.systemTemp.createTemp('musplay-dl-');
    addTearDown(() async {
      if (tempDirectory.existsSync()) {
        await tempDirectory.delete(recursive: true);
      }
    });

    SharedPreferences.setMockInitialValues({});
    final preferences = await SharedPreferences.getInstance();
    final payload = utf8.encode('fake-audio-bytes');
    final adapter = _FakeAdapter(payload);

    final container = ProviderContainer(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(preferences),
        secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
        dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
        downloadsDirectoryProvider.overrideWith(
          (ref) async => tempDirectory,
        ),
      ],
    );
    addTearDown(container.dispose);

    final item = PlaybackItem(
      id: 'BV1xx411c7mD:1001',
      title: '测试音频',
      author: 'UP 主',
      coverUrl: '',
      bvid: 'BV1xx411c7mD',
      aid: 170001,
      cid: 1001,
      duration: const Duration(seconds: 242),
    );
    final stream = AudioStream(
      id: 30280,
      qualityLabel: '192K',
      codecs: 'mp4a.40.2',
      mimeType: 'audio/mp4',
      bandwidth: 192000,
      baseUrl: 'https://cdn.example/audio.m4s',
      backupUrls: const [],
      source: AudioSource.dash,
      headers: const {
        'Referer': 'https://www.bilibili.com/',
        'User-Agent': 'test',
      },
    );

    final controller = container.read(downloadControllerProvider.notifier);
    final added = await controller.enqueue(item, stream);
    expect(added, isTrue);

    DownloadTask? completed;
    for (var i = 0; i < 200; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final tasks = container.read(downloadControllerProvider);
      if (tasks.isNotEmpty && tasks.first.status == DownloadStatus.completed) {
        completed = tasks.first;
        break;
      }
      if (tasks.isNotEmpty && tasks.first.status == DownloadStatus.failed) {
        fail('下载失败：${tasks.first.errorMessage}');
      }
    }
    expect(completed, isNotNull);
    expect(completed!.localPath, isNotNull);
    final file = File(completed.localPath!);
    expect(file.existsSync(), isTrue);
    expect(await file.readAsBytes(), payload);
    expect(completed.receivedBytes, payload.length);

    // 相同曲目和音质不会重复创建任务。
    expect(await controller.enqueue(item, stream), isFalse);

    final library = container.read(localLibraryControllerProvider);
    expect(library.localTracks, hasLength(1));
    expect(library.localTracks.single.localPath, completed.localPath);

    await controller.deleteTask(completed.id);
    expect(container.read(downloadControllerProvider), isEmpty);
    expect(file.existsSync(), isFalse);
    expect(
      container.read(localLibraryControllerProvider).localTracks,
      isEmpty,
    );
  });
}

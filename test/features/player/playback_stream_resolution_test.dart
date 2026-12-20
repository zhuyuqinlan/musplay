import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/cookie_store.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/models/audio_stream.dart';
import 'package:musplay/data/repositories/audio_stream_repository.dart';
import 'package:musplay/data/services/play_url_api.dart';
import 'package:musplay/features/player/application/player_providers.dart';
import 'package:musplay/features/player/domain/playback_item.dart';

class _FakeAdapter implements HttpClientAdapter {
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      '{"code":-404,"message":"not found"}',
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

const _item = PlaybackItem(
  id: 'BV1xx411c7mD:1001',
  title: '测试音频',
  author: 'UP 主',
  coverUrl: '',
  bvid: 'BV1xx411c7mD',
  aid: 170001,
  cid: 1001,
  duration: Duration(seconds: 120),
);

const _placeholder = PlaybackItem(
  id: 'BV1xx411c7mE:0',
  title: '未缓存音频',
  author: 'UP 主',
  coverUrl: '',
  bvid: 'BV1xx411c7mE',
  aid: 170002,
  cid: 0,
  duration: Duration(seconds: 120),
);

void main() {
  test('解析播放流时优先读取已缓存音频，不请求网络', () async {
    final directory = Directory.systemTemp.createTempSync('musplay-stream-');
    addTearDown(() {
      if (directory.existsSync()) directory.deleteSync(recursive: true);
    });
    final file = File('${directory.path}${Platform.pathSeparator}audio.m4s')
      ..writeAsBytesSync([1, 2, 3, 4]);
    final adapter = _FakeAdapter();
    final repository = AudioStreamRepository(
      api: PlayUrlApi(
        BilibiliApiClient(
          dio: createBilibiliDio(adapter: adapter),
          cookieStore: CookieStore(MemoryKeyValueStore()),
        ),
      ),
    );

    // 队列项未携带 localPath 时，通过缓存查找命中本地文件。
    final stream = await resolvePlaybackStream(
      repository,
      _item,
      localPathResolver: (_) async => file.path,
    );
    expect(stream, isNotNull);
    expect(stream!.source, AudioSource.dash);
    expect(stream.baseUrl, Uri.file(file.path).toString());
    expect(adapter.requests, isEmpty);

    // 队列项自带 localPath 时直接读取本地文件。
    final withLocal = await resolvePlaybackStream(
      repository,
      PlaybackItem(
        id: _item.id,
        title: _item.title,
        author: _item.author,
        coverUrl: _item.coverUrl,
        bvid: _item.bvid,
        aid: _item.aid,
        cid: _item.cid,
        duration: _item.duration,
        localPath: file.path,
      ),
    );
    expect(withLocal?.baseUrl, Uri.file(file.path).toString());
    expect(adapter.requests, isEmpty);

    // 未命中缓存且无法解析详情时返回 null，不请求播放地址。
    final missing = await resolvePlaybackStream(
      repository,
      _placeholder,
      localPathResolver: (_) async => null,
      detailResolver: (_) async => null,
    );
    expect(missing, isNull);
    expect(adapter.requests, isEmpty);
  });
}

import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/features/search/application/video_detail_providers.dart';

ResponseBody _json(Map<String, dynamic> body) => ResponseBody.fromString(
  jsonEncode(body), 200,
  headers: {Headers.contentTypeHeader: [Headers.jsonContentType]},
);

class _FakeAdapter implements HttpClientAdapter {
  final List<String> seen = [];
  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? s, Future<void>? c) async {
    seen.add(options.uri.path);
    if (options.uri.path.contains('nav')) {
      return _json({'code': -101, 'data': {'isLogin': false, 'wbi_img': {'img_url': 'https://i0.hdslb.com/bfs/wbi/7190851bc04699199583e26fe3b6b0b9.png', 'sub_url': 'https://i0.hdslb.com/bfs/wbi/49b1e7193ff1c8c2fa78ba079a0f8a4c.png'}}});
    }
    if (options.uri.path.contains('view')) {
      return _json({'code': 0, 'data': {'bvid': 'BV1xx411c7mD', 'aid': 170001, 'cid': 1001, 'title': 't', 'desc': '', 'pic': '', 'duration': 242, 'owner': {'mid': 1, 'name': 'u', 'face': ''}, 'stat': {'view': 1}, 'pages': [{'cid': 1001, 'page': 1, 'part': 'p1', 'duration': 242}]}});
    }
    if (options.uri.path.contains('playurl')) {
      return _json({'code': 0, 'data': {'dash': {'duration': 242, 'audio': [{'id': 30280, 'baseUrl': 'https://upos.example/1.m4s', 'bandwidth': 1, 'codecs': 'mp4a.40.2', 'mimeType': 'audio/mp4'}]}}});
    }
    return _json({'code': 0, 'data': {}});
  }
  @override
  void close({bool force = false}) {}
}

void main() {
  test('videoDetailProvider completes', () async {
    final adapter = _FakeAdapter();
    final container = ProviderContainer(overrides: [
      secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
      dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
    ]);
    addTearDown(container.dispose);
    final bundle = await container
        .read(
          videoDetailProvider(const VideoDetailQuery('BV1xx411c7mD')).future,
        )
        .timeout(const Duration(seconds: 5));
    expect(bundle.detail.bvid, 'BV1xx411c7mD');
    // ignore: avoid_print
    print('seen: ${adapter.seen}');
  });
}

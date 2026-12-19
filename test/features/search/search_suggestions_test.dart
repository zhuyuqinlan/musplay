import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/app/app.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/features/player/application/player_providers.dart';

import '../../helpers/test_playback.dart';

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

Future<Widget> _buildApp(_FakeAdapter adapter) async {
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
      playbackCoordinatorProvider.overrideWith((ref) {
        final coordinator = createTestPlaybackCoordinator();
        ref.onDispose(coordinator.dispose);
        return coordinator;
      }),
      dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
    ],
    child: const MusplayApp(),
  );
}

void main() {
  testWidgets('输入关键词展示候选词并点击候选词执行搜索', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/main/suggest') {
        return _json({
          'code': 0,
          'result': {
            'tag': [
              {
                'value': '周杰伦歌曲全集',
                'term': '周杰伦歌曲全集',
                'name': '<em class="suggest_high_light">周杰伦</em>歌曲全集',
              },
              {
                'value': '周杰伦演唱会',
                'term': '周杰伦演唱会',
                'name': '<em class="suggest_high_light">周杰伦</em>演唱会',
              },
            ],
          },
        });
      }
      if (path == '/x/frontend/finger/spi') {
        return _json({
          'code': 0,
          'data': {'b_3': 'buvid3-test', 'b_4': 'buvid4-test'},
        });
      }
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': -101,
          'message': '账号未登录',
          'data': {
            'isLogin': false,
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (path == '/x/web-interface/wbi/search/type') {
        final keyword = options.queryParameters['keyword'] as String? ?? '';
        return _json({
          'code': 0,
          'data': {
            'page': 1,
            'pagesize': 20,
            'numResults': 1,
            'numPages': 1,
            'result': [
              {
                'bvid': 'BV1xx411c7mD',
                'aid': 170001,
                'title': '<em class="keyword">$keyword</em> 合集',
                'author': '音乐 UP 主',
                'mid': 99,
                'pic': '',
                'duration': '4:02',
              },
            ],
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    await tester.pumpWidget(await _buildApp(adapter));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '周杰伦');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('周杰伦歌曲全集'), findsOneWidget);
    expect(find.text('周杰伦演唱会'), findsOneWidget);
    final suggestRequest = adapter.requests.firstWhere(
      (request) => request.uri.path == '/main/suggest',
    );
    expect(suggestRequest.uri.host, 's.search.bilibili.com');
    expect(suggestRequest.queryParameters['term'], '周杰伦');

    // 模拟真实点击：按下后经过一帧再抬起，验证面板不会因失焦提前消失。
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('周杰伦歌曲全集')),
    );
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(find.text('周杰伦歌曲全集 合集'), findsOneWidget);
    expect(find.textContaining('共 1 条结果'), findsOneWidget);
    expect(find.text('周杰伦演唱会'), findsNothing);
    final searchRequest = adapter.requests.lastWhere(
      (request) => request.uri.path == '/x/web-interface/wbi/search/type',
    );
    expect(searchRequest.queryParameters['keyword'], '周杰伦歌曲全集');
  });

  testWidgets('候选词面板支持 Tab 切换并按回车搜索当前候选词', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/main/suggest') {
        return _json({
          'code': 0,
          'result': {
            'tag': [
              {'value': '周杰伦歌曲全集', 'term': '周杰伦歌曲全集'},
              {'value': '周杰伦演唱会', 'term': '周杰伦演唱会'},
            ],
          },
        });
      }
      if (path == '/x/frontend/finger/spi') {
        return _json({
          'code': 0,
          'data': {'b_3': 'buvid3-test', 'b_4': 'buvid4-test'},
        });
      }
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': -101,
          'message': '账号未登录',
          'data': {
            'isLogin': false,
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      if (path == '/x/web-interface/wbi/search/type') {
        final keyword = options.queryParameters['keyword'] as String? ?? '';
        return _json({
          'code': 0,
          'data': {
            'page': 1,
            'pagesize': 20,
            'numResults': 1,
            'numPages': 1,
            'result': [
              {
                'bvid': 'BV1xx411c7mD',
                'aid': 170001,
                'title': '$keyword 合集',
                'author': '音乐 UP 主',
                'mid': 99,
                'pic': '',
                'duration': '4:02',
              },
            ],
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    await tester.pumpWidget(await _buildApp(adapter));
    await tester.pumpAndSettle();

    await tester.tap(find.byType(TextField));
    await tester.enterText(find.byType(TextField), '周杰伦');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.text('周杰伦歌曲全集'), findsOneWidget);
    expect(find.text('周杰伦演唱会'), findsOneWidget);

    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();

    expect(find.text('周杰伦演唱会'), findsOneWidget);
    expect(find.textContaining('共 1 条结果'), findsOneWidget);
    final searchRequest = adapter.requests.lastWhere(
      (request) => request.uri.path == '/x/web-interface/wbi/search/type',
    );
    expect(searchRequest.queryParameters['keyword'], '周杰伦演唱会');
  });
}

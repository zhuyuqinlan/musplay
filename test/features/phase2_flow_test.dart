import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/app/app.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/features/player/application/player_providers.dart';

import '../helpers/test_playback.dart';

import 'package:qr_flutter/qr_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _imgUrl =
    'https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png';
const _subUrl =
    'https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png';

ResponseBody _json(Map<String, dynamic> body) {
  return ResponseBody.fromString(
    jsonEncode(body),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );
}

Map<String, dynamic> _navData() => {
  'code': -101,
  'message': '账号未登录',
  'data': {
    'isLogin': false,
    'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
  },
};

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  final List<String> paths = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    paths.add(options.uri.path);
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

void _setDesktopSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1280, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets('搜索关键词并进入视频详情查看音频流', (tester) async {
    _setDesktopSize(tester);
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/frontend/finger/spi') {
        return _json({
          'code': 0,
          'data': {'b_3': 'buvid3-test', 'b_4': 'buvid4-test'},
        });
      }
      if (path == '/x/web-interface/nav') return _json(_navData());
      if (path == '/x/web-interface/wbi/search/type') {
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
                'title': '<em class="keyword">周杰伦</em> 晴天',
                'author': '音乐 UP 主',
                'mid': 99,
                'pic': '',
                'duration': '4:02',
              },
            ],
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
            'title': '周杰伦 晴天 完整版',
            'desc': '测试简介',
            'pic': '',
            'duration': 242,
            'owner': {'mid': 99, 'name': '音乐 UP 主', 'face': ''},
            'stat': {'view': 123456},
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
                  'id': 30232,
                  'baseUrl': 'https://upos.example/132.m4s',
                  'bandwidth': 130000,
                  'codecs': 'mp4a.40.2',
                  'mimeType': 'audio/mp4',
                },
                {
                  'id': 30280,
                  'baseUrl': 'https://upos.example/192.m4s',
                  'backupUrl': ['https://upos.example/192-backup.m4s'],
                  'bandwidth': 190000,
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
              'dolby': null,
            },
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    await tester.pumpWidget(await _buildApp(adapter));
    await tester.pumpAndSettle();

    await tester.tap(find.text('搜索').first);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '周杰伦');
    await tester.tap(find.widgetWithText(FilledButton, '搜索'));
    await tester.pumpAndSettle();

    expect(find.text('周杰伦 晴天'), findsOneWidget);
    expect(find.textContaining('共 1 条结果'), findsOneWidget);

    await tester.tap(find.text('周杰伦 晴天'));
    await tester.pumpAndSettle();

    expect(find.text('周杰伦 晴天 完整版'), findsOneWidget);
    expect(find.text('音频播放'), findsOneWidget);
    expect(find.text('默认选择最佳音质 · Hi-Res 无损'), findsOneWidget);
    expect(find.textContaining('Hi-Res 无损'), findsWidgets);
    expect(adapter.paths, contains('/x/player/wbi/playurl'));
  });

  testWidgets('设置页进入扫码登录并展示二维码弹窗', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    _setDesktopSize(tester);
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/passport-login/web/qrcode/generate') {
        return _json({
          'code': 0,
          'data': {
            'url':
                'https://account.bilibili.com/h5-app/passport/login/scan'
                '?navhide=1&qrcode_key=test-key',
            'qrcode_key': 'test-key',
          },
        });
      }
      if (path == '/x/passport-login/web/qrcode/poll') {
        return _json({
          'code': 0,
          'data': {
            'code': 86101,
            'message': '未扫码',
            'url': '',
            'refresh_token': '',
          },
        });
      }
      return _json(_navData());
    });

    await tester.pumpWidget(await _buildApp(adapter));
    await tester.pumpAndSettle();

    await tester.tap(find.text('设置').first);
    await tester.pumpAndSettle();

    expect(find.text('未登录'), findsWidgets);
    await tester.tap(find.widgetWithText(FilledButton, '扫码登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(Dialog), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(Dialog),
        matching: find.text('扫码登录'),
      ),
      findsOneWidget,
    );
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('密码登录'), findsNothing);
    expect(find.text('短信登录'), findsNothing);

    await tester.tap(find.byTooltip('关闭'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Dialog), findsNothing);
    expect(find.byType(QrImageView), findsNothing);
  });
}

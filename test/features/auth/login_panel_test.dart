import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/features/auth/presentation/login_page.dart';
import 'package:qr_flutter/qr_flutter.dart';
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

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

_FakeAdapter _baseAdapter() {
  return _FakeAdapter((options) {
    final path = options.uri.path;
    if (path == '/x/passport-login/web/qrcode/generate') {
      return _json({
        'code': 0,
        'data': {
          'url': 'https://account.bilibili.com/scan?qrcode_key=test-key',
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
    return _json({
      'code': -101,
      'data': {
        'isLogin': false,
        'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
      },
    });
  });
}

Future<ProviderContainer> _pumpLogin(
  WidgetTester tester, {
  required Widget home,
  Size size = const Size(1280, 800),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  SharedPreferences.setMockInitialValues({});
  final preferences = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(preferences),
      secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
      dioProvider.overrideWithValue(createBilibiliDio(adapter: _baseAdapter())),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(home: home),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
  return container;
}

void main() {
  testWidgets('登录页仅展示扫码登录二维码', (tester) async {
    await _pumpLogin(tester, home: const LoginPage());

    expect(find.text('扫码登录'), findsOneWidget);
    expect(find.text('使用哔哩哔哩客户端扫码登录'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.byType(TextField), findsNothing);
    for (final text in [
      '密码登录',
      '短信登录',
      '账号',
      '忘记密码？',
      '没有账号立即注册',
      '用户协议',
      '隐私政策',
      '扫码立即下载',
    ]) {
      expect(find.text(text), findsNothing, reason: text);
    }
  });

  testWidgets('窄屏扫码登录页不溢出', (tester) async {
    await _pumpLogin(
      tester,
      home: const LoginPage(),
      size: const Size(360, 720),
    );
    expect(find.text('扫码登录'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('桌面端点击登录弹出扫码登录弹窗', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.linux;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    await _pumpLogin(
      tester,
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: FilledButton(
              onPressed: () => openLogin(context),
              child: const Text('登录'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('扫码登录'), findsOneWidget);
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.text('密码登录'), findsNothing);
    expect(find.text('短信登录'), findsNothing);

    await tester.tap(find.byTooltip('关闭'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(Dialog), findsNothing);
  });
}

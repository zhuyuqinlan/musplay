import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/models/auth_state.dart';
import 'package:musplay/features/auth/application/auth_controller.dart';
import 'package:musplay/features/auth/application/qr_login_controller.dart';

const _imgUrl =
    'https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png';
const _subUrl =
    'https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png';

ResponseBody _json(
  Map<String, dynamic> body, {
  Map<String, List<String>>? headers,
}) {
  return ResponseBody.fromString(
    jsonEncode(body),
    200,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...?headers,
    },
  );
}

class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter(this.handler);

  final ResponseBody Function(RequestOptions options) handler;
  int pollCalls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    if (options.uri.path == '/x/passport-login/web/qrcode/poll') {
      pollCalls++;
    }
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

Widget _buildHarness(_FakeAdapter adapter) {
  return ProviderScope(
    overrides: [
      secureKeyValueStoreProvider.overrideWithValue(MemoryKeyValueStore()),
      dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
    ],
    child: MaterialApp(
      home: Consumer(
        builder: (context, ref, child) {
          final state = ref.watch(qrLoginControllerProvider);
          return Scaffold(
            body: Column(
              children: [
                Text('stage:${state.stage.name}'),
                TextButton(
                  onPressed: () =>
                      ref.read(qrLoginControllerProvider.notifier).start(),
                  child: const Text('start'),
                ),
              ],
            ),
          );
        },
      ),
    ),
  );
}

void main() {
  testWidgets('扫码轮询经历未扫码、已扫码并最终登录成功', (tester) async {
    late final _FakeAdapter adapter;
    adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/passport-login/web/qrcode/generate') {
        return _json({
          'code': 0,
          'data': {
            'url': 'https://account.bilibili.com/scan?qrcode_key=key',
            'qrcode_key': 'key',
          },
        });
      }
      if (path == '/x/passport-login/web/qrcode/poll') {
        if (adapter.pollCalls == 1) {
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
        if (adapter.pollCalls == 2) {
          return _json({
            'code': 0,
            'data': {
              'code': 86090,
              'message': '已扫码未确认',
              'url': '',
              'refresh_token': '',
            },
          });
        }
        return _json(
          {
            'code': 0,
            'data': {
              'code': 0,
              'message': '',
              'refresh_token': 'rt',
              'url': 'https://passport.biligame.com/crossDomain?SESSDATA=abc',
            },
          },
          headers: {
            'set-cookie': ['SESSDATA=abc; Domain=.bilibili.com; Path=/'],
          },
        );
      }
      if (path == '/x/frontend/finger/spi') {
        return _json({
          'code': 0,
          'data': {'b_3': 'b3', 'b_4': 'b4'},
        });
      }
      if (path == '/x/web-interface/nav') {
        return _json({
          'code': 0,
          'data': {
            'isLogin': true,
            'mid': 7,
            'uname': '扫码用户',
            'face': '',
            'level_info': {'current_level': 4},
            'wbi_img': {'img_url': _imgUrl, 'sub_url': _subUrl},
          },
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });

    await tester.pumpWidget(_buildHarness(adapter));
    await tester.tap(find.text('start'));
    await tester.pumpAndSettle();

    expect(find.text('stage:waiting'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('stage:waiting'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.text('stage:scanned'), findsOneWidget);

    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.text('stage:success'), findsOneWidget);

    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold)),
    );
    final auth = container.read(authControllerProvider).value;
    expect(auth, isA<AuthLoggedIn>());
    expect((auth as AuthLoggedIn).user.uname, '扫码用户');
    expect(adapter.pollCalls, 3);
  });

  testWidgets('页面销毁后停止轮询', (tester) async {
    final adapter = _FakeAdapter((options) {
      if (options.uri.path == '/x/passport-login/web/qrcode/generate') {
        return _json({
          'code': 0,
          'data': {
            'url': 'https://account.bilibili.com/scan?qrcode_key=key',
            'qrcode_key': 'key',
          },
        });
      }
      return _json({
        'code': 0,
        'data': {
          'code': 86101,
          'message': '未扫码',
          'url': '',
          'refresh_token': '',
        },
      });
    });

    await tester.pumpWidget(_buildHarness(adapter));
    await tester.tap(find.text('start'));
    await tester.pumpAndSettle();
    expect(find.text('stage:waiting'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 8));
    expect(adapter.pollCalls, 0);
  });
}

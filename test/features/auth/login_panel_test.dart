import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/network_providers.dart';
import 'package:musplay/core/storage/preferences.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/models/login_result.dart';
import 'package:musplay/features/auth/presentation/login_page.dart';
import 'package:musplay/platform/captcha_browser_solver.dart';
import 'package:musplay/platform/external_url_launcher.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _imgUrl =
    'https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png';
const _subUrl =
    'https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png';

const _publicKey = '''-----BEGIN PUBLIC KEY-----
MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDjb4V7EidX/ym28t2ybo0U6t0n
6p4ej8VjqKHg100va6jkNbNTrLQqMCQCAYtXMXXp2Fwkk6WR+12N9zknLjf+C9sx
/+l48mjUU8RqahiFD1XT/u2e0m2EN029OhCgkHx3Fc/KlFSIbak93EH/XlYis0w+
Xl69GV6klzgxW6d2xQIDAQAB
-----END PUBLIC KEY-----''';

ResponseBody _json(
  Map<String, dynamic> body, {
  Map<String, List<String>> headers = const {},
}) => ResponseBody.fromString(
  jsonEncode(body),
  200,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
    ...headers,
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

class _FakeUrlLauncher implements ExternalUrlLauncher {
  final List<String> urls = [];

  @override
  Future<bool> open(String url) async {
    urls.add(url);
    return true;
  }
}

class _FakeCaptchaSolver implements CaptchaBrowserSolver {
  final List<BilibiliCaptcha> captchas = [];
  BilibiliCaptchaSolution? solution = const BilibiliCaptchaSolution(
    token: 'captcha-token',
    challenge: 'challenge-value',
    validate: 'validate-value',
    seccode: 'validate-value|jordan',
  );

  @override
  Future<BilibiliCaptchaSolution?> solve(BilibiliCaptcha captcha) async {
    captchas.add(captcha);
    return solution;
  }
}

Map<String, String> _formFields(RequestOptions options) {
  final data = options.data;
  if (data is Map) {
    return data.map((key, value) => MapEntry('$key', '$value'));
  }
  if (data is String) {
    return Uri.splitQueryString(data);
  }
  return const {};
}

Future<ProviderContainer> _pumpLogin(
  WidgetTester tester, {
  required _FakeAdapter adapter,
  required _FakeUrlLauncher launcher,
  CaptchaBrowserSolver? solver,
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
      dioProvider.overrideWithValue(createBilibiliDio(adapter: adapter)),
      externalUrlLauncherProvider.overrideWithValue(launcher),
      captchaBrowserSolverProvider.overrideWithValue(
        solver ?? _FakeCaptchaSolver(),
      ),
    ],
  );
  addTearDown(container.dispose);
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: const MaterialApp(home: LoginPage()),
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 100));
  await tester.pump();
  return container;
}

_FakeAdapter _baseAdapter({
  Map<String, dynamic> Function(RequestOptions options)? onOAuth,
  Map<String, dynamic> Function(RequestOptions options)? onSmsSend,
  Map<String, dynamic> Function(RequestOptions options)? onSmsLogin,
}) {
  return _FakeAdapter((options) {
    final path = options.uri.path;
    if (path == '/x/passport-login/web/qrcode/generate') {
      return _json({
        'code': 0,
        'data': {
          'url':
              'https://passport.bilibili.com/h5-app/passport/login/scan'
              '?qrcode_key=test-key',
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
    if (path == '/x/passport-login/web/key') {
      return _json({
        'code': 0,
        'data': {'hash': '0123456789abcdef', 'key': _publicKey},
      });
    }
    if (path == '/x/passport-login/oauth2/login') {
      return _json(
        onOAuth?.call(options) ??
            {'code': -629, 'message': '用户名或密码错误', 'data': null},
      );
    }
    if (path == '/x/passport-login/captcha') {
      return _json({
        'code': 0,
        'data': {
          'type': 'geetest',
          'token': 'captcha-token',
          'geetest': {'gt': 'gt-value', 'challenge': 'challenge-value'},
        },
      });
    }
    if (path == '/x/passport-login/web/sms/send') {
      return _json(
        onSmsSend?.call(options) ??
            {
              'code': 0,
              'data': {'captcha_key': 'captcha-key'},
            },
      );
    }
    if (path == '/x/passport-login/web/login/sms') {
      return _json(
        onSmsLogin?.call(options) ??
            {'code': -400, 'message': '请求错误', 'data': null},
      );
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

void main() {
  testWidgets('登录面板复刻官网布局并支持页签切换与外部链接', (tester) async {
    final launcher = _FakeUrlLauncher();
    final adapter = _baseAdapter();
    await _pumpLogin(tester, adapter: adapter, launcher: launcher);

    for (final text in [
      '扫码登录',
      '哔哩哔哩客户端',
      '密码登录',
      '短信登录',
      '账号',
      '请输入账号',
      '密码',
      '请输入密码',
      '忘记密码？',
      '没有账号立即注册',
      '登录',
      '用户协议',
      '隐私政策',
    ]) {
      expect(find.text(text), findsOneWidget, reason: text);
    }
    expect(find.text('其他方式登录'), findsNothing);
    expect(find.text('微信登录'), findsNothing);
    expect(find.text('微博登录'), findsNothing);
    expect(find.text('QQ登录'), findsNothing);

    await tester.tap(find.text('短信登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('手机号'), findsOneWidget);
    expect(find.text('请输入手机号'), findsOneWidget);
    expect(find.text('验证码'), findsOneWidget);
    expect(find.text('获取验证码'), findsOneWidget);

    await tester.tap(find.text('密码登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.widgetWithText(TextField, '请输入密码'), 'secret');
    await tester.tap(find.byTooltip('显示密码'));
    await tester.pump();
    expect(find.byTooltip('隐藏密码'), findsOneWidget);

    await tester.tap(find.text('忘记密码？'));
    await tester.pump();
    expect(launcher.urls.last, contains('findPassword'));
    await tester.tap(find.text('没有账号立即注册'));
    await tester.pump();
    expect(launcher.urls.last, contains('register'));
    await tester.tap(find.text('用户协议'));
    await tester.pump();
    expect(launcher.urls.last, contains('licence'));
    await tester.tap(find.text('隐私政策'));
    await tester.pump();
    expect(launcher.urls.last, contains('privacy'));
  });

  testWidgets('窄屏登录面板布局不溢出', (tester) async {
    final launcher = _FakeUrlLauncher();
    await _pumpLogin(
      tester,
      adapter: _baseAdapter(),
      launcher: launcher,
      size: const Size(360, 720),
    );
    expect(find.text('扫码登录'), findsOneWidget);
    expect(find.text('密码登录'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('密码登录发送加密密码并在失败时展示错误', (tester) async {
    final launcher = _FakeUrlLauncher();
    final adapter = _baseAdapter();
    await _pumpLogin(tester, adapter: adapter, launcher: launcher);

    await tester.enterText(
      find.widgetWithText(TextField, '请输入账号'),
      'test_user',
    );
    await tester.enterText(
      find.widgetWithText(TextField, '请输入密码'),
      'secret-pass',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('用户名或密码错误'), findsOneWidget);
    final oauth = adapter.requests.last;
    expect(oauth.uri.path, '/x/passport-login/oauth2/login');
    final fields = _formFields(oauth);
    expect(fields['username'], 'test_user');
    expect(fields['appkey'], '783bbb7264451d82');
    expect(fields['password'], isNot('secret-pass'));
    expect(base64Decode(fields['password']!), hasLength(128));
    expect(fields['sign'], hasLength(32));
    expect(fields['csrf'], isNull);
  });

  testWidgets('短信登录支持 B 站人机验证、获取验证码倒计时与提交', (tester) async {
    final launcher = _FakeUrlLauncher();
    final adapter = _baseAdapter();
    final solver = _FakeCaptchaSolver();
    await _pumpLogin(
      tester,
      adapter: adapter,
      launcher: launcher,
      solver: solver,
    );

    await tester.tap(find.text('短信登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(
      find.widgetWithText(TextField, '请输入手机号'),
      '13800138000',
    );
    await tester.pump();
    await tester.tap(find.text('获取验证码'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(solver.captchas, hasLength(1));
    expect(solver.captchas.single.token, 'captcha-token');
    expect(solver.captchas.single.gt, 'gt-value');
    final send = adapter.requests.firstWhere(
      (request) => request.uri.path == '/x/passport-login/web/sms/send',
    );
    final sendFields = _formFields(send);
    expect(sendFields['tel'], '13800138000');
    expect(sendFields['cid'], '1');
    expect(sendFields['token'], 'captcha-token');
    expect(sendFields['challenge'], 'challenge-value');
    expect(sendFields['validate'], 'validate-value');
    expect(sendFields['seccode'], 'validate-value|jordan');
    expect(find.text('60s'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, '请输入验证码'), '123456');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '登录'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('请求错误'), findsOneWidget);
    final login = adapter.requests.last;
    expect(login.uri.path, '/x/passport-login/web/login/sms');
    final loginFields = _formFields(login);
    expect(loginFields['tel'], '13800138000');
    expect(loginFields['code'], '123456');
    expect(loginFields['captcha_key'], 'captcha-key');

    // 触发页面销毁，释放倒计时定时器。
    await tester.pumpWidget(const SizedBox());
    await tester.pump();
  });
}

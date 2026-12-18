import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_api_client.dart';
import 'package:musplay/core/network/bilibili_exception.dart';
import 'package:musplay/core/network/cookie_store.dart';
import 'package:musplay/core/storage/secure_store.dart';
import 'package:musplay/data/models/login_result.dart';
import 'package:musplay/data/repositories/auth_repository.dart';
import 'package:musplay/data/services/auth_api.dart';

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

Map<String, String> _formFields(RequestOptions options) {
  final data = options.data;
  if (data is Map) {
    return data.map((key, value) => MapEntry('$key', '$value'));
  }
  if (data is String) return Uri.splitQueryString(data);
  return const {};
}

void main() {
  test('密码登录走 App 接口并保存 Cookie 与 refresh_token', () async {
    final secureStore = MemoryKeyValueStore();
    final cookieStore = CookieStore(secureStore);
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
      if (path == '/x/passport-login/web/key') {
        return _json({
          'code': 0,
          'data': {'hash': '0123456789abcdef', 'key': _publicKey},
        });
      }
      if (path == '/x/passport-login/oauth2/login') {
        return _json({
          'code': 0,
          'data': {
            'status': 0,
            'token_info': {'refresh_token': 'refresh-123'},
            'cookie_info': {
              'cookies': [
                {'name': 'SESSDATA', 'value': 'sess-value'},
                {'name': 'bili_jct', 'value': 'csrf-value'},
                {'name': 'DedeUserID', 'value': '42'},
              ],
            },
          },
        });
      }
      if (path == '/x/frontend/finger/spi') {
        return _json({
          'code': 0,
          'data': {'b_3': 'buvid3-value', 'b_4': 'buvid4-value'},
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });
    final client = BilibiliApiClient(
      dio: createBilibiliDio(adapter: adapter),
      cookieStore: cookieStore,
    );
    final repository = AuthRepository(
      api: AuthApi(client),
      secureStore: secureStore,
    );

    await repository.loginWithPassword(
      username: ' test_user ',
      password: 'secret-pass',
    );

    expect(cookieStore.valueOf('SESSDATA'), 'sess-value');
    expect(cookieStore.valueOf('bili_jct'), 'csrf-value');
    expect(cookieStore.valueOf('buvid3'), 'buvid3-value');
    expect(await secureStore.read('bilibili.refresh_token'), 'refresh-123');

    final login = adapter.requests.firstWhere(
      (request) => request.uri.path == '/x/passport-login/oauth2/login',
    );
    final fields = _formFields(login);
    expect(fields['username'], 'test_user');
    expect(fields['appkey'], '783bbb7264451d82');
    expect(fields['password'], isNot('secret-pass'));
    expect(fields['password'], isNot(contains('secret-pass')));
    expect(base64Decode(fields['password']!), hasLength(128));
    expect(fields['sign'], hasLength(32));
    expect(fields['csrf'], isNull);
  });

  test('短信验证码发送与登录请求参数正确并保存 Cookie', () async {
    final secureStore = MemoryKeyValueStore();
    final cookieStore = CookieStore(secureStore);
    final adapter = _FakeAdapter((options) {
      final path = options.uri.path;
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
        return _json({
          'code': 0,
          'data': {'captcha_key': 'captcha-key'},
        });
      }
      if (path == '/x/passport-login/web/login/sms') {
        return _json(
          {
            'code': 0,
            'data': {'is_new': false, 'status': 0},
          },
          headers: {
            'set-cookie': [
              'SESSDATA=sms-sess; Path=/; Domain=.bilibili.com',
              'bili_jct=sms-csrf; Path=/; Domain=.bilibili.com',
            ],
          },
        );
      }
      if (path == '/x/frontend/finger/spi') {
        return _json({
          'code': 0,
          'data': {'b_3': 'buvid3-sms', 'b_4': 'buvid4-sms'},
        });
      }
      return _json({'code': -404, 'message': 'not found'});
    });
    final client = BilibiliApiClient(
      dio: createBilibiliDio(adapter: adapter),
      cookieStore: cookieStore,
    );
    final repository = AuthRepository(
      api: AuthApi(client),
      secureStore: secureStore,
    );

    final captcha = await repository.requestCaptcha();
    expect(captcha.token, 'captcha-token');
    expect(captcha.gt, 'gt-value');
    expect(captcha.challenge, 'challenge-value');
    final sms = await repository.sendSmsCode(
      '13800138000',
      const BilibiliCaptchaSolution(
        token: 'captcha-token',
        challenge: 'challenge-value',
        validate: 'validate-value',
        seccode: 'validate-value|jordan',
      ),
    );
    expect(sms.captchaKey, 'captcha-key');
    await repository.loginWithSms(
      phone: '13800138000',
      code: '123456',
      captchaKey: 'captcha-key',
    );

    expect(cookieStore.valueOf('SESSDATA'), 'sms-sess');
    expect(cookieStore.valueOf('bili_jct'), 'sms-csrf');
    expect(cookieStore.valueOf('buvid3'), 'buvid3-sms');

    final send = adapter.requests.firstWhere(
      (request) => request.uri.path == '/x/passport-login/web/sms/send',
    );
    expect(_formFields(send)['tel'], '13800138000');
    expect(_formFields(send)['cid'], '1');
    expect(_formFields(send)['source'], 'main_web');
    expect(_formFields(send)['token'], 'captcha-token');
    expect(_formFields(send)['challenge'], 'challenge-value');
    expect(_formFields(send)['validate'], 'validate-value');
    expect(_formFields(send)['seccode'], 'validate-value|jordan');

    final login = adapter.requests.firstWhere(
      (request) => request.uri.path == '/x/passport-login/web/login/sms',
    );
    final fields = _formFields(login);
    expect(fields['tel'], '13800138000');
    expect(fields['code'], '123456');
    expect(fields['captcha_key'], 'captcha-key');
    expect(fields['source'], 'main_web');
  });

  test('人机验证失败时给出明确提示', () async {
    final adapter = _FakeAdapter(
      (options) => _json({'code': -105, 'message': '验证码错误', 'data': null}),
    );
    final client = BilibiliApiClient(
      dio: createBilibiliDio(adapter: adapter),
      cookieStore: CookieStore(MemoryKeyValueStore()),
    );
    final api = AuthApi(client);

    await expectLater(
      api.sendSmsCode(
        '13800138000',
        const BilibiliCaptchaSolution(
          token: 'captcha-token',
          challenge: 'challenge',
          validate: 'validate',
          seccode: 'validate|jordan',
        ),
      ),
      throwsA(
        isA<BilibiliApiException>().having(
          (error) => error.message,
          'message',
          contains('人机验证失败'),
        ),
      ),
    );
  });
}

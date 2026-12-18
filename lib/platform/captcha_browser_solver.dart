import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/models/login_result.dart';
import 'external_url_launcher.dart';

/// 通过 Bilibili 极验完成人机验证并返回验证结果。
abstract interface class CaptchaBrowserSolver {
  Future<BilibiliCaptchaSolution?> solve(BilibiliCaptcha captcha);
}

/// 在系统浏览器中打开本地临时页面，加载 B 站使用的极验脚本完成验证。
///
/// 验证成功后页面把结果回传本机 HTTP 服务，应用继续调用 B 站短信接口；
/// 不集成第三方 SSO，也不绕过 B 站的人机验证。
class BrowserCaptchaSolver implements CaptchaBrowserSolver {
  const BrowserCaptchaSolver(this._launcher);

  final ExternalUrlLauncher _launcher;

  @override
  Future<BilibiliCaptchaSolution?> solve(BilibiliCaptcha captcha) async {
    final session = await _LocalCaptchaServer.start(captcha);
    try {
      final opened = await _launcher.open(session.url.toString());
      if (!opened) {
        throw StateError('无法打开系统浏览器进行人机验证');
      }
      return await session.result.timeout(
        const Duration(seconds: 180),
        onTimeout: () => null,
      );
    } finally {
      await session.close();
    }
  }
}

class _LocalCaptchaServer {
  _LocalCaptchaServer._(this._server, this._captcha);

  final HttpServer _server;
  final BilibiliCaptcha _captcha;
  final Completer<BilibiliCaptchaSolution?> _completer =
      Completer<BilibiliCaptchaSolution?>();

  Uri get url => Uri.parse('http://127.0.0.1:${_server.port}/');
  Future<BilibiliCaptchaSolution?> get result => _completer.future;

  static Future<_LocalCaptchaServer> start(BilibiliCaptcha captcha) async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final session = _LocalCaptchaServer._(server, captcha);
    unawaited(session._listen());
    return session;
  }

  Future<void> _listen() async {
    try {
      await for (final request in _server) {
        await _handle(request);
      }
    } catch (_) {
      // 服务关闭后停止监听
    }
  }

  Future<void> _handle(HttpRequest request) async {
    try {
      if (request.method == 'GET') {
        final response = request.response
          ..statusCode = HttpStatus.ok
          ..headers.contentType = ContentType('text', 'html', charset: 'utf-8')
          ..write(_captchaHtml);
        await response.close();
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/callback') {
        final body = await utf8.decoder.bind(request).join();
        final json = jsonDecode(body);
        final map = json is Map ? json : const <String, dynamic>{};
        final challenge = _string(map['geetest_challenge']);
        final validate = _string(map['geetest_validate']);
        final seccode = _string(map['geetest_seccode']);
        if (!_completer.isCompleted) {
          if (challenge.isNotEmpty &&
              validate.isNotEmpty &&
              seccode.isNotEmpty) {
            _completer.complete(
              BilibiliCaptchaSolution(
                token: _captcha.token,
                challenge: challenge,
                validate: validate,
                seccode: seccode,
              ),
            );
          } else {
            _completer.complete(null);
          }
        }
        request.response
          ..statusCode = HttpStatus.ok
          ..write('ok');
        await request.response.close();
        return;
      }
      if (request.method == 'POST' && request.uri.path == '/cancel') {
        if (!_completer.isCompleted) _completer.complete(null);
        request.response
          ..statusCode = HttpStatus.ok
          ..write('cancelled');
        await request.response.close();
        return;
      }
      request.response.statusCode = HttpStatus.notFound;
      await request.response.close();
    } catch (_) {
      try {
        request.response.statusCode = HttpStatus.badRequest;
        await request.response.close();
      } catch (_) {}
    }
  }

  String get _captchaHtml {
    final gt = jsonEncode(_captcha.gt);
    final challenge = jsonEncode(_captcha.challenge);
    return '''<!doctype html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Bilibili 安全验证</title>
<style>
  body { margin: 0; min-height: 100vh; display: flex; align-items: center; justify-content: center;
    background: #f6f7f8; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", "Microsoft YaHei", sans-serif; }
  .card { width: min(420px, calc(100vw - 32px)); box-sizing: border-box; padding: 28px 24px;
    background: #fff; border: 1px solid #e3e5e7; border-radius: 12px; text-align: center; }
  h1 { margin: 0 0 8px; font-size: 20px; color: #18191c; }
  p { margin: 0 0 20px; font-size: 13px; line-height: 1.6; color: #9499a0; }
  #captcha { display: flex; justify-content: center; min-height: 62px; }
  #done { color: #00a1d6; font-size: 15px; font-weight: 600; padding: 18px 0; }
</style>
</head>
<body>
<div class="card">
  <h1>安全验证</h1>
  <p>请完成 B 站极验人机验证，成功后会自动发送短信验证码，可返回 Musplay 继续登录。</p>
  <div id="captcha"></div>
  <div id="done" hidden>验证成功，请返回 Musplay 继续登录</div>
</div>
<script src="https://static.geetest.com/static/js/gt.0.4.9.js"></script>
<script>
  (function () {
    var captchaEl = document.getElementById('captcha');
    var doneEl = document.getElementById('done');
    function showError(message) {
      captchaEl.innerHTML = '<p style="color:#f25d8e">' + message + '</p>';
    }
    if (typeof initGeetest !== 'function') {
      showError('极验脚本加载失败，请检查网络后刷新重试');
      return;
    }
    initGeetest({
      gt: $gt,
      challenge: $challenge,
      offline: false,
      new_captcha: true,
      product: 'popup',
      lang: 'zh-cn'
    }, function (captchaObj) {
      captchaObj.appendTo('#captcha');
      captchaObj.onSuccess(function () {
        var result = captchaObj.getValidate();
        fetch('/callback', {
          method: 'POST',
          headers: { 'Content-Type': 'application/json' },
          body: JSON.stringify(result)
        });
        captchaEl.hidden = true;
        doneEl.hidden = false;
      });
      captchaObj.onError(function () {
        showError('验证失败，请刷新页面重试');
      });
      captchaObj.onClose(function () {
        fetch('/cancel', { method: 'POST' });
      });
    });
  })();
</script>
</body>
</html>''';
  }

  Future<void> close() async {
    if (!_completer.isCompleted) _completer.complete(null);
    await _server.close(force: true);
  }
}

String _string(dynamic value) => value is String ? value : '';

final captchaBrowserSolverProvider = Provider<CaptchaBrowserSolver>(
  (ref) => BrowserCaptchaSolver(ref.watch(externalUrlLauncherProvider)),
);

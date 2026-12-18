import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/data/models/login_result.dart';
import 'package:musplay/platform/captcha_browser_solver.dart';
import 'package:musplay/platform/external_url_launcher.dart';

class _LocalPageLauncher implements ExternalUrlLauncher {
  Uri? openedUri;
  String? pageHtml;

  @override
  Future<bool> open(String url) async {
    openedUri = Uri.parse(url);
    final client = HttpClient();
    try {
      final request = await client.getUrl(openedUri!);
      final response = await request.close();
      pageHtml = await response.transform(utf8.decoder).join();
      expect(response.statusCode, HttpStatus.ok);
      final callback = await client.postUrl(openedUri!.resolve('/callback'));
      callback.headers.contentType = ContentType.json;
      callback.write(
        jsonEncode({
          'geetest_challenge': 'server-challenge',
          'geetest_validate': 'server-validate',
          'geetest_seccode': 'server-validate|jordan',
        }),
      );
      final callbackResponse = await callback.close();
      expect(callbackResponse.statusCode, HttpStatus.ok);
      await callbackResponse.drain<void>();
      return true;
    } finally {
      client.close(force: true);
    }
  }
}

void main() {
  test('浏览器人机验证页加载 B 站极验脚本并回传验证结果', () async {
    final launcher = _LocalPageLauncher();
    final solver = BrowserCaptchaSolver(launcher);
    final solution = await solver.solve(
      const BilibiliCaptcha(
        token: 'captcha-token',
        gt: 'gt-value',
        challenge: 'challenge-value',
      ),
    );

    expect(launcher.openedUri?.host, '127.0.0.1');
    expect(
      launcher.pageHtml,
      contains('static.geetest.com/static/js/gt.0.4.9.js'),
    );
    expect(launcher.pageHtml, contains('"gt-value"'));
    expect(launcher.pageHtml, contains('"challenge-value"'));
    expect(solution, isNotNull);
    expect(solution!.token, 'captcha-token');
    expect(solution.challenge, 'server-challenge');
    expect(solution.validate, 'server-validate');
    expect(solution.seccode, 'server-validate|jordan');
  });
}

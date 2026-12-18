import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_exception.dart';

void main() {
  group('BilibiliException.fromApi', () {
    test('映射未登录、风控、权限与不存在错误', () {
      expect(
        BilibiliException.fromApi(-101, '账号未登录'),
        isA<BilibiliAuthException>(),
      );
      expect(
        BilibiliException.fromApi(-352, '风控校验失败'),
        isA<BilibiliRiskControlException>(),
      );
      expect(
        BilibiliException.fromApi(-412, '请求被拦截'),
        isA<BilibiliRiskControlException>(),
      );
      expect(
        BilibiliException.fromApi(-799, '请求过于频繁'),
        isA<BilibiliRiskControlException>(),
      );
      expect(
        BilibiliException.fromApi(-403, '访问权限不足'),
        isA<BilibiliPermissionException>(),
      );
      expect(
        BilibiliException.fromApi(-404, '啥都木有'),
        isA<BilibiliNotFoundException>(),
      );
      expect(
        BilibiliException.fromApi(62002, '稿件不可见'),
        isA<BilibiliNotFoundException>(),
      );
      expect(
        BilibiliException.fromApi(-400, '请求错误'),
        isA<BilibiliApiException>(),
      );
    });

    test('保留接口错误信息', () {
      final error = BilibiliException.fromApi(-400, '请求错误');
      expect(error.message, '请求错误');
      expect(error.code, -400);
    });
  });
}

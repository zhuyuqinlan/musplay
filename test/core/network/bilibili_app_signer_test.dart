import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/bilibili_app_signer.dart';

void main() {
  test('App 参数签名按 key 排序并做 URL 编码后 MD5', () {
    expect(
      signBilibiliAppParams({'b': '2', 'a': '1'}, 'secret'),
      '8d9f51949e440aa629fd1a035708473a',
    );
    expect(
      signBilibiliAppParams({
        'password': 'ab+/=cd',
        'appkey': '783bbb7264451d82',
        'ts': 1700,
      }, '2653583c8873dea268ab9386918b1d65'),
      'f6881a7e6f00fbf51eb28c87b706ba80',
    );
  });
}

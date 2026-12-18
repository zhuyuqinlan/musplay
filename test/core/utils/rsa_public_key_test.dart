import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/utils/rsa_public_key.dart';

const _publicKey = '''-----BEGIN PUBLIC KEY-----
MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDjb4V7EidX/ym28t2ybo0U6t0n
6p4ej8VjqKHg100va6jkNbNTrLQqMCQCAYtXMXXp2Fwkk6WR+12N9zknLjf+C9sx
/+l48mjUU8RqahiFD1XT/u2e0m2EN029OhCgkHx3Fc/KlFSIbak93EH/XlYis0w+
Xl69GV6klzgxW6d2xQIDAQAB
-----END PUBLIC KEY-----''';

void main() {
  test('RSA PKCS#1 v1.5 加密输出 1024 位 Base64 密文', () {
    final first = rsaEncryptPkcs1v15('salt-password', _publicKey);
    final second = rsaEncryptPkcs1v15('salt-password', _publicKey);
    expect(base64Decode(first), hasLength(128));
    expect(base64Decode(second), hasLength(128));
    // 随机填充使相同明文每次密文不同。
    expect(first, isNot(second));
  });

  test('RSA 公钥格式错误时抛出 FormatException', () {
    expect(
      () => rsaEncryptPkcs1v15('x', 'not-a-pem-key'),
      throwsA(isA<FormatException>()),
    );
  });
}

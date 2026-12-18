import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/wbi_signer.dart';

void main() {
  group('WbiSigner', () {
    test('mixinKey 符合文档验证向量', () {
      final mixin = WbiSigner.mixinKey(
        '7cd084941338484aae1ad9425b84077c',
        '4932caff0ff746eab6f01bf08b70ac45',
      );
      expect(mixin, 'ea1db124af3c7062474693fa704f4ff8');
    });

    test('parseKeys 从 URL 文件名提取 key', () {
      final keys = WbiSigner.parseKeys(
        'https://i0.hdslb.com/bfs/wbi/7cd084941338484aae1ad9425b84077c.png',
        'https://i0.hdslb.com/bfs/wbi/4932caff0ff746eab6f01bf08b70ac45.png',
      );
      expect(keys.imgKey, '7cd084941338484aae1ad9425b84077c');
      expect(keys.subKey, '4932caff0ff746eab6f01bf08b70ac45');
    });

    test('sign 生成与文档一致的 w_rid 并包含 wts', () {
      const keys = WbiKeys(
        imgKey: '7cd084941338484aae1ad9425b84077c',
        subKey: '4932caff0ff746eab6f01bf08b70ac45',
      );
      final signed = WbiSigner.sign(
        {'foo': 114, 'bar': 514, 'baz': 1919810},
        keys: keys,
        timestamp: 1702204169,
      );
      expect(signed['wts'], '1702204169');
      expect(signed['w_rid'], '6149fdadf571698ca7e6a567265cd0ee');
      expect(signed['foo'], '114');
      expect(signed['bar'], '514');
      expect(signed['baz'], '1919810');
    });

    test('sign 过滤敏感字符并跳过 null', () {
      const keys = WbiKeys(
        imgKey: '7cd084941338484aae1ad9425b84077c',
        subKey: '4932caff0ff746eab6f01bf08b70ac45',
      );
      final signed = WbiSigner.sign(
        {'keyword': "a!b'c(d)e*f", 'ignored': null},
        keys: keys,
        timestamp: 1702204169,
      );
      expect(signed['keyword'], 'abcdef');
      expect(signed.containsKey('ignored'), isFalse);
    });
  });
}

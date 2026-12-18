import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/network/cookie_store.dart';
import 'package:musplay/core/storage/secure_store.dart';

void main() {
  group('CookieStore', () {
    test('按域名作用域匹配请求地址', () async {
      final store = CookieStore(MemoryKeyValueStore());
      await store.updateFromSetCookieHeaders(
        [
          'SESSDATA=abc%2Cdef; Domain=.bilibili.com; Path=/; HttpOnly',
          'sid=passport-sid; Domain=passport.bilibili.com; Path=/',
          'host_only=1',
        ],
        requestUri: Uri.parse('https://api.bilibili.com/x/test'),
      );

      final apiHeader =
          store.cookieHeaderFor(Uri.parse('https://api.bilibili.com/x/a'));
      expect(apiHeader, contains('SESSDATA=abc%2Cdef'));
      expect(apiHeader, contains('host_only=1'));
      expect(apiHeader, isNot(contains('sid=')));

      final passportHeader = store
          .cookieHeaderFor(Uri.parse('https://passport.bilibili.com/x/poll'));
      expect(passportHeader, contains('SESSDATA=abc%2Cdef'));
      expect(passportHeader, contains('sid=passport-sid'));
      expect(passportHeader, isNot(contains('host_only=')));

      final otherHost = store.cookieHeaderFor(Uri.parse('https://example.com/'));
      expect(otherHost, isEmpty);
    });

    test('Max-Age=0 与过期时间会删除 Cookie', () async {
      final store = CookieStore(MemoryKeyValueStore());
      final uri = Uri.parse('https://api.bilibili.com/x/test');
      await store.updateFromSetCookieHeaders(
        ['SESSDATA=abc; Domain=.bilibili.com; Path=/'],
        requestUri: uri,
      );
      expect(store.hasSessionCookie, isTrue);

      await store.updateFromSetCookieHeaders(
        ['SESSDATA=; Domain=.bilibili.com; Path=/; Max-Age=0'],
        requestUri: uri,
      );
      expect(store.hasSessionCookie, isFalse);
      expect(store.cookieHeaderFor(uri), isEmpty);

      await store.updateFromSetCookieHeaders(
        [
          'SESSDATA=expired; Domain=.bilibili.com; Path=/; '
              'Expires=Thu, 01 Jan 1970 00:00:00 GMT',
        ],
        requestUri: uri,
      );
      expect(store.hasSessionCookie, isFalse);
    });

    test('Cookie 持久化到安全存储并可恢复', () async {
      final secureStore = MemoryKeyValueStore();
      final first = CookieStore(secureStore);
      await first.setCookie('SESSDATA', 'persisted');
      await first.setCookie('bili_jct', 'csrf', domain: 'bilibili.com');

      final second = CookieStore(secureStore);
      await second.ensureLoaded();
      expect(second.hasSessionCookie, isTrue);
      final header =
          second.cookieHeaderFor(Uri.parse('https://api.bilibili.com/x'));
      expect(header, contains('SESSDATA=persisted'));
      expect(header, contains('bili_jct=csrf'));

      await second.clear();
      final third = CookieStore(secureStore);
      await third.ensureLoaded();
      expect(third.hasSessionCookie, isFalse);
    });

    test('安全存储读写失败时降级为内存 Cookie', () async {
      final store = CookieStore(_FailingStore());
      await store.setCookie('SESSDATA', 'memory-only');
      expect(store.persistenceAvailable, isFalse);
      expect(store.hasSessionCookie, isTrue);
      expect(
        store.cookieHeaderFor(Uri.parse('https://api.bilibili.com/x')),
        contains('SESSDATA=memory-only'),
      );
    });

    test('applyLoginCookiesFromUrl 保留原始编码值', () async {
      final store = CookieStore(MemoryKeyValueStore());
      await store.applyLoginCookiesFromUrl(
        'https://passport.biligame.com/x/passport-login/web/crossDomain'
        '?DedeUserID=12345&DedeUserID__ckMd5=abc'
        '&SESSDATA=abc%2C1700000000%2Cdef*b1&bili_jct=csrf123&gourl=https%3A%2F%2Fwww.bilibili.com',
      );
      expect(store.hasSessionCookie, isTrue);
      expect(store.valueOf('SESSDATA'), 'abc%2C1700000000%2Cdef*b1');
      expect(store.valueOf('DedeUserID'), '12345');
      expect(store.valueOf('bili_jct'), 'csrf123');
    });
  });
}

class _FailingStore implements SecureKeyValueStore {
  @override
  Future<void> delete(String key) async => throw StateError('unavailable');

  @override
  Future<String?> read(String key) async => throw StateError('unavailable');

  @override
  Future<void> write(String key, String value) async =>
      throw StateError('unavailable');
}

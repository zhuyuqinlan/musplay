import 'dart:convert';
import 'dart:io' show HttpDate;

import '../storage/secure_store.dart';

/// 单条 Cookie，记录作用域与过期时间。
class StoredCookie {
  const StoredCookie({
    required this.name,
    required this.value,
    required this.domain,
    this.hostOnly = true,
    this.expiresAt,
  });

  final String name;
  final String value;
  final String domain;
  final bool hostOnly;
  final DateTime? expiresAt;

  bool get isExpired {
    final expires = expiresAt;
    return expires != null && !expires.isAfter(DateTime.now());
  }

  bool matches(Uri uri) {
    final host = uri.host.toLowerCase();
    final target = domain.toLowerCase().replaceFirst(RegExp(r'^\.'), '');
    if (target.isEmpty) return false;
    if (hostOnly) return host == target;
    return host == target || host.endsWith('.$target');
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'value': value,
    'domain': domain,
    'hostOnly': hostOnly,
    'expiresAt': expiresAt?.millisecondsSinceEpoch,
  };

  static StoredCookie? fromJson(dynamic json) {
    if (json is! Map) return null;
    final name = json['name'];
    final value = json['value'];
    final domain = json['domain'];
    if (name is! String || value is! String || domain is! String) return null;
    final expiresRaw = json['expiresAt'];
    return StoredCookie(
      name: name,
      value: value,
      domain: domain,
      hostOnly: json['hostOnly'] != false,
      expiresAt: expiresRaw is int
          ? DateTime.fromMillisecondsSinceEpoch(expiresRaw)
          : null,
    );
  }
}

/// Bilibili Cookie 存储：按域名匹配请求、处理过期与删除语义，并持久化到安全存储。
class CookieStore {
  CookieStore(this._secureStore);

  static const String _storageKey = 'bilibili.cookies';

  final SecureKeyValueStore _secureStore;
  final List<StoredCookie> _cookies = [];
  Future<void>? _loading;

  /// 安全存储是否可用；不可用时降级为内存 Cookie，登录态仅在本次会话有效。
  bool persistenceAvailable = true;

  Future<void> ensureLoaded() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final raw = await _secureStore.read(_storageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      _cookies
        ..clear()
        ..addAll(decoded.map(StoredCookie.fromJson).whereType<StoredCookie>());
      _pruneExpired();
    } catch (_) {
      persistenceAvailable = false;
    }
  }

  bool get hasSessionCookie => _cookies.any(
    (cookie) =>
        cookie.name == 'SESSDATA' &&
        cookie.value.isNotEmpty &&
        !cookie.isExpired,
  );

  String? valueOf(String name) {
    for (final cookie in _cookies.reversed) {
      if (cookie.name == name && !cookie.isExpired) return cookie.value;
    }
    return null;
  }

  /// 生成适用于目标地址的 Cookie 请求头。
  String cookieHeaderFor(Uri uri) {
    final now = DateTime.now();
    final parts = <String>[];
    for (final cookie in _cookies) {
      if (cookie.isExpired || !cookie.matches(uri)) continue;
      if (cookie.expiresAt != null && !cookie.expiresAt!.isAfter(now)) continue;
      parts.add('${cookie.name}=${cookie.value}');
    }
    return parts.join('; ');
  }

  Future<void> setCookie(
    String name,
    String value, {
    String domain = 'bilibili.com',
    bool hostOnly = false,
    DateTime? expiresAt,
  }) async {
    await ensureLoaded();
    _upsert(
      StoredCookie(
        name: name,
        value: value,
        domain: domain,
        hostOnly: hostOnly,
        expiresAt: expiresAt,
      ),
    );
    await _persist();
  }

  /// 解析响应的 `Set-Cookie` 头并更新 Cookie。
  Future<void> updateFromSetCookieHeaders(
    Iterable<String> headers, {
    required Uri requestUri,
  }) async {
    await ensureLoaded();
    var changed = false;
    for (final header in headers) {
      final parsed = _parseSetCookie(header, requestUri);
      if (parsed == null) continue;
      changed = true;
      if (parsed.isExpired || parsed.value.isEmpty) {
        _remove(parsed.name, parsed.domain, parsed.hostOnly);
      } else {
        _upsert(parsed);
      }
    }
    if (changed) await _persist();
  }

  /// 登录成功后的 `data.url` 中带有 Cookie 参数，作为 `Set-Cookie` 缺失时的兜底。
  Future<void> applyLoginCookiesFromUrl(String url) async {
    await ensureLoaded();
    final uri = Uri.tryParse(url);
    if (uri == null || uri.query.isEmpty) return;
    const names = {
      'SESSDATA',
      'bili_jct',
      'DedeUserID',
      'DedeUserID__ckMd5',
      'sid',
    };
    var changed = false;
    for (final pair in uri.query.split('&')) {
      final index = pair.indexOf('=');
      if (index <= 0) continue;
      final name = pair.substring(0, index);
      if (!names.contains(name)) continue;
      final value = pair.substring(index + 1);
      if (value.isEmpty) continue;
      _upsert(
        StoredCookie(
          name: name,
          value: value,
          domain: 'bilibili.com',
          hostOnly: false,
        ),
      );
      changed = true;
    }
    if (changed) await _persist();
  }

  Future<void> clear() async {
    await ensureLoaded();
    _cookies.clear();
    try {
      await _secureStore.delete(_storageKey);
    } catch (_) {
      persistenceAvailable = false;
    }
  }

  StoredCookie? _parseSetCookie(String header, Uri requestUri) {
    final segments = header.split(';');
    if (segments.isEmpty) return null;
    final first = segments.first.trim();
    final eq = first.indexOf('=');
    if (eq <= 0) return null;
    final name = first.substring(0, eq).trim();
    final value = first.substring(eq + 1).trim();
    if (name.isEmpty) return null;

    String domain = requestUri.host.toLowerCase();
    var hostOnly = true;
    DateTime? expiresAt;
    int? maxAge;

    for (final segment in segments.skip(1)) {
      final trimmed = segment.trim();
      if (trimmed.isEmpty) continue;
      final sep = trimmed.indexOf('=');
      final attrName = (sep < 0 ? trimmed : trimmed.substring(0, sep))
          .trim()
          .toLowerCase();
      final attrValue = sep < 0 ? '' : trimmed.substring(sep + 1).trim();
      switch (attrName) {
        case 'domain':
          if (attrValue.isNotEmpty) {
            domain = attrValue.toLowerCase().replaceFirst(RegExp(r'^\.'), '');
            hostOnly = false;
          }
        case 'max-age':
          maxAge = int.tryParse(attrValue);
        case 'expires':
          try {
            expiresAt = HttpDate.parse(attrValue);
          } catch (_) {
            // 忽略无法解析的 Expires
          }
      }
    }

    if (maxAge != null) {
      expiresAt = DateTime.now().add(Duration(seconds: maxAge));
    }

    return StoredCookie(
      name: name,
      value: value,
      domain: domain,
      hostOnly: hostOnly,
      expiresAt: expiresAt,
    );
  }

  void _upsert(StoredCookie cookie) {
    _remove(cookie.name, cookie.domain, cookie.hostOnly);
    _cookies.add(cookie);
  }

  void _remove(String name, String domain, bool hostOnly) {
    _cookies.removeWhere(
      (cookie) =>
          cookie.name == name &&
          cookie.domain == domain &&
          cookie.hostOnly == hostOnly,
    );
  }

  void _pruneExpired() {
    _cookies.removeWhere((cookie) => cookie.isExpired);
  }

  Future<void> _persist() async {
    _pruneExpired();
    try {
      await _secureStore.write(
        _storageKey,
        jsonEncode(_cookies.map((cookie) => cookie.toJson()).toList()),
      );
      persistenceAvailable = true;
    } catch (_) {
      persistenceAvailable = false;
    }
  }
}

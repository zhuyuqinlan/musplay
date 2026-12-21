import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../constants/bilibili_constants.dart';
import 'bilibili_api_client.dart';
import 'cookie_store.dart';

/// JSON 数值/字符串字段读取工具（与 data/models/json_utils 同语义的本地实现）。
String asString(dynamic value) => value is String ? value : '$value';

/// 设备身份与 bili_ticket 管理（防风控基础）。
///
/// 参考 bilibili-API-collect：
/// - 设备身份：buvid3 / buvid4 / b_nut / bili_ticket 等 Cookie 缺失时
///   Web 接口更容易触发 -352 / -412 风控；
/// - bili_ticket 为 3 天有效期的设备 JWT，通过 GenWebTicket 接口以
///   HMAC-SHA256("ts" + 时间戳, key: XgwSnGZ1p) 换取。
class BiliTicketService {
  BiliTicketService({required this.dio, required this.cookieStore});

  static const String _ticketKey = 'XgwSnGZ1p';
  static const String _ticketCookie = 'bili_ticket';
  static const Duration _ticketTtl = Duration(days: 2); // 提前于 3 天过期刷新

  final BilibiliApiClient dio;
  final CookieStore cookieStore;

  DateTime? _lastFetchedAt;
  Future<void>? _pending;

  /// 启动时调用：补齐设备 Cookie（buvid3/4、b_nut）并确保 bili_ticket 有效。
  /// 任何失败都不阻塞主流程，只影响风控概率。
  Future<void> ensureDeviceIdentity() {
    return _pending ??= _ensure().whenComplete(() => _pending = null);
  }

  Future<void> _ensure() async {
    await cookieStore.ensureLoaded();
    await _ensureBuvid();
    await _ensureBiliTicket();
  }

  /// 补齐 buvid3 / buvid4 / b_nut。
  Future<void> _ensureBuvid() async {
    final hasBuvid3 = (cookieStore.valueOf('buvid3') ?? '').isNotEmpty;
    final hasBuvid4 = (cookieStore.valueOf('buvid4') ?? '').isNotEmpty;
    final hasNut = (cookieStore.valueOf('b_nut') ?? '').isNotEmpty;
    if (hasBuvid3 && hasBuvid4 && hasNut) return;

    final expires = DateTime.now().add(const Duration(days: 365));
    if (!hasNut) {
      // b_nut 为时间戳标记，本地生成即可。
      await cookieStore.setCookie(
        'b_nut',
        '${DateTime.now().millisecondsSinceEpoch ~/ 1000}',
        expiresAt: expires,
      );
    }
    if (hasBuvid3 && hasBuvid4) return;
    try {
      final response = await dio.getRawJson(
        '${BilibiliConstants.apiBase}/x/frontend/finger/spi',
      );
      final data = response['data'];
      if (data is Map) {
        final b3 = asString(data['b_3']);
        final b4 = asString(data['b_4']);
        if (b3.isNotEmpty && !hasBuvid3) {
          await cookieStore.setCookie('buvid3', b3, expiresAt: expires);
        }
        if (b4.isNotEmpty && !hasBuvid4) {
          await cookieStore.setCookie('buvid4', b4, expiresAt: expires);
        }
      }
    } catch (_) {
      // 获取失败不阻塞主流程。
    }
  }

  /// bili_ticket 有效时跳过；否则通过 GenWebTicket 接口换取并写入 Cookie。
  ///
  /// 响应 data.nav 同时携带最新的 WBI img/sub key，顺带刷新客户端缓存。
  Future<void> _ensureBiliTicket() async {
    final existing = cookieStore.valueOf(_ticketCookie) ?? '';
    final fetchedAt = _lastFetchedAt;
    if (existing.isNotEmpty &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < _ticketTtl) {
      return;
    }
    final ts = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final hexsign = hmacSha256(_ticketKey, 'ts$ts');
    try {
      final response = await dio.postFormRawJson(
        '${BilibiliConstants.apiBase}/bapis/bilibili.api.ticket.v1.Ticket'
        '/GenWebTicket',
        data: {'key_id': 'ec02', 'hexsign': hexsign, 'context[ts]': '$ts'},
        includeCsrf: false,
        headers: {'User-Agent': BilibiliConstants.userAgent},
      );
      final data = response['data'];
      if (data is Map) {
        final ticket = asString(data['ticket']);
        if (ticket.isNotEmpty) {
          await cookieStore.setCookie(
            _ticketCookie,
            ticket,
            expiresAt: DateTime.now().add(const Duration(days: 3)),
          );
          _lastFetchedAt = DateTime.now();
        }
      }
    } catch (_) {
      // 换取失败不影响使用，仅保留原 Cookie。
    }
  }

  /// HMAC-SHA256 十六进制签名（GenWebTicket 要求）。
  static String hmacSha256(String key, String message) {
    final hmac = Hmac(sha256, utf8.encode(key));
    return hmac.convert(utf8.encode(message)).toString();
  }
}

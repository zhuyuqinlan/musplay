import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/secure_store.dart';
import 'bilibili_api_client.dart';
import 'bili_ticket_service.dart';
import 'cookie_store.dart';

/// 安全键值存储；测试中可覆盖为 `MemoryKeyValueStore`。
final secureKeyValueStoreProvider = Provider<SecureKeyValueStore>(
  (ref) => FlutterSecureKeyValueStore(),
);

/// Bilibili Cookie 存储。
final cookieStoreProvider = Provider<CookieStore>(
  (ref) => CookieStore(ref.watch(secureKeyValueStoreProvider)),
);

/// 全局 Dio 实例。
final dioProvider = Provider<Dio>((ref) => createBilibiliDio());

/// Bilibili API 客户端。
final bilibiliApiClientProvider = Provider<BilibiliApiClient>(
  (ref) => BilibiliApiClient(
    dio: ref.watch(dioProvider),
    cookieStore: ref.watch(cookieStoreProvider),
  ),
);

/// 设备身份与 bili_ticket 服务（防风控基础）。
final biliTicketServiceProvider = Provider<BiliTicketService>(
  (ref) => BiliTicketService(
    dio: ref.watch(bilibiliApiClientProvider),
    cookieStore: ref.watch(cookieStoreProvider),
  ),
);

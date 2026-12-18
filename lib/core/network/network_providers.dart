import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/secure_store.dart';
import 'bilibili_api_client.dart';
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

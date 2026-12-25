import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';

import '../../data/models/json_utils.dart';
import '../constants/bilibili_constants.dart';
import '../utils/network_toast.dart';
import 'bilibili_exception.dart';
import 'cookie_store.dart';
import 'wbi_signer.dart';

/// 统一 HTTP 请求超时时间（连接、发送、接收与单次请求整体上限）。
const Duration kHttpRequestTimeout = Duration(seconds: 10);

/// 创建 Bilibili 请求使用的 Dio 实例（统一 10 秒超时，断网/超时自动节流提示）。
Dio createBilibiliDio({HttpClientAdapter? adapter}) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: kHttpRequestTimeout,
      sendTimeout: kHttpRequestTimeout,
      receiveTimeout: kHttpRequestTimeout,
      responseType: ResponseType.json,
      headers: {
        'User-Agent': BilibiliConstants.userAgent,
        'Referer': BilibiliConstants.referer,
        'Origin': BilibiliConstants.origin,
        'Accept': 'application/json, text/plain, */*',
      },
    ),
  );
  if (adapter != null) dio.httpClientAdapter = adapter;
  attachOfflineToastInterceptor(dio);
  return dio;
}

/// 挂载断网 / 超时提示拦截器：非业务接口直用 Dio（如下载图片）超时也能统一提示。
///
/// 同一个请求只由拦截器或客户端捕获处提示一次（拦截器标记 `extra`）。
void attachOfflineToastInterceptor(Dio dio) {
  dio.interceptors.add(
    InterceptorsWrapper(
      onError: (error, handler) {
        // 经 BilibiliApiClient 发出的请求由 _guardOffline 统一提示，避免重复上报。
        if (error.requestOptions.extra[_apiClientRequestKey] == true) {
          handler.next(error);
          return;
        }
        if (error.type == DioExceptionType.connectionError ||
            error.type == DioExceptionType.connectionTimeout ||
            error.type == DioExceptionType.sendTimeout ||
            error.type == DioExceptionType.receiveTimeout) {
          final mapped = BilibiliException.fromDio(error);
          if (mapped is BilibiliOfflineException) {
            reportNetworkOffline(mapped);
          }
        }
        handler.next(error);
      },
    ),
  );
}

const String _apiClientRequestKey = 'musplay_api_client_request';

/// Bilibili API 客户端：统一处理 Cookie、WBI 签名、响应解析与错误映射。
class BilibiliApiClient {
  BilibiliApiClient({required this.dio, required this.cookieStore});

  static const Duration _wbiKeyTtl = Duration(hours: 6);

  final Dio dio;
  final CookieStore cookieStore;

  WbiKeys? _wbiKeys;
  DateTime? _wbiKeysFetchedAt;
  Future<WbiKeys>? _wbiLoading;

  /// 发送 GET 请求并返回完整响应 JSON，不检查业务 `code`。
  Future<Map<String, dynamic>> getRawJson(
    String url, {
    Map<String, dynamic>? query,
    bool wbi = false,
    bool retried = false,
  }) async {
    var params = <String, dynamic>{...?query};
    if (wbi) {
      final keys = await _ensureWbiKeys();
      params = WbiSigner.sign(params, keys: keys);
    }

    final response = await _send(url, params);
    if (wbi && asInt(response['code']) == -352 && !retried) {
      _invalidateWbiKeys();
      return getRawJson(url, query: query, wbi: true, retried: true);
    }
    return response;
  }

  /// 发送 GET 请求并返回 `data` 字段，业务 `code != 0` 时抛出 [BilibiliException]。
  Future<dynamic> getData(
    String url, {
    Map<String, dynamic>? query,
    bool wbi = false,
  }) async {
    final response = await getRawJson(url, query: query, wbi: wbi);
    final code = asInt(response['code']);
    if (code != 0) {
      throw BilibiliException.fromApi(code, asString(response['message']));
    }
    return response['data'];
  }

  /// 发送表单 POST 请求（自动附加 Cookie 与 `bili_jct` CSRF 参数）并返回完整 JSON。
  Future<Map<String, dynamic>> postFormRawJson(
    String url, {
    Map<String, dynamic>? data,
    bool includeCsrf = true,
    Map<String, String>? headers,
    Duration timeout = kHttpRequestTimeout,
  }) async {
    return _guardOffline(() async {
      await cookieStore.ensureLoaded();
      final requestUri = Uri.parse(url);
      final cookieHeader = cookieStore.cookieHeaderFor(requestUri);
      final csrf = cookieStore.valueOf('bili_jct') ?? '';
      final body = <String, dynamic>{
        ...?data,
        if (includeCsrf && csrf.isNotEmpty) 'csrf': csrf,
      };

      try {
        final response = await dio
            .post<dynamic>(
              url,
              data: body,
              options: Options(
                extra: const {_apiClientRequestKey: true},
                contentType: Headers.formUrlEncodedContentType,
                connectTimeout: timeout,
                sendTimeout: timeout,
                receiveTimeout: timeout,
                headers: {
                  if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader,
                  ...?headers,
                },
              ),
            )
            .timeout(timeout);
        final setCookies = response.headers.map['set-cookie'];
        if (setCookies != null && setCookies.isNotEmpty) {
          await cookieStore.updateFromSetCookieHeaders(
            setCookies,
            requestUri: requestUri,
          );
        }
        final raw = response.data;
        final decoded = raw is String ? jsonDecode(raw) : raw;
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
        throw const BilibiliParseException('接口返回格式异常');
      } on DioException catch (error) {
        throw BilibiliException.fromDio(error);
      } on TimeoutException {
        throw const BilibiliOfflineException(
          BilibiliOfflineException.timeoutMessage,
          isTimeout: true,
        );
      } on FormatException {
        throw const BilibiliParseException('接口返回数据解析失败');
      }
    });
  }

  /// 统一捕获断网 / 超时：未由拦截器提示过时触发全局节流提示，再原样抛出异常。
  Future<T> _guardOffline<T>(Future<T> Function() run) async {
    try {
      return await run();
    } on BilibiliOfflineException catch (error) {
      reportNetworkOffline(error);
      rethrow;
    }
  }

  /// 发送表单 POST 请求并校验业务 `code`，返回 `data` 字段。
  Future<dynamic> postFormData(String url, {Map<String, dynamic>? data}) async {
    final response = await postFormRawJson(url, data: data);
    final code = asInt(response['code']);
    if (code != 0) {
      throw BilibiliException.fromApi(code, asString(response['message']));
    }
    return response['data'];
  }

  /// 确保 Cookie 中包含 `buvid3` / `buvid4`（搜索等接口需要）。
  ///
  /// 断网 / 超时时直接抛出 [BilibiliOfflineException]，避免继续串行请求 WBI
  /// 密钥和业务接口把等待拉长到几十秒；非网络类异常仍容错不阻塞主流程。
  Future<void> ensureBuvid() async {
    await cookieStore.ensureLoaded();
    if ((cookieStore.valueOf('buvid3') ?? '').isNotEmpty) return;
    try {
      final response = await getRawJson(
        '${BilibiliConstants.apiBase}/x/frontend/finger/spi',
      );
      final data = response['data'];
      if (data is Map) {
        final b3 = asString(data['b_3']);
        final b4 = asString(data['b_4']);
        if (b3.isNotEmpty) {
          await cookieStore.setCookie('buvid3', b3);
        }
        if (b4.isNotEmpty) {
          await cookieStore.setCookie('buvid4', b4);
        }
      }
    } on BilibiliOfflineException {
      rethrow;
    } on BilibiliException {
      // 获取失败不阻塞主流程；搜索时由接口错误反馈
    }
  }

  /// 将登录成功 URL 中的 Cookie 参数写入 CookieStore。
  Future<void> applyLoginCookiesFromUrl(String url) =>
      cookieStore.applyLoginCookiesFromUrl(url);

  Future<Map<String, dynamic>> _send(
    String url,
    Map<String, dynamic> query, {
    Duration timeout = kHttpRequestTimeout,
  }) async {
    return _guardOffline(() async {
      await cookieStore.ensureLoaded();
      final requestUri = Uri.parse(url);
      final cookieHeader = cookieStore.cookieHeaderFor(requestUri);

      try {
        final response = await dio
            .get<dynamic>(
              url,
              queryParameters: query.isEmpty ? null : query,
              options: Options(
                extra: const {_apiClientRequestKey: true},
                connectTimeout: timeout,
                sendTimeout: timeout,
                receiveTimeout: timeout,
                headers: {if (cookieHeader.isNotEmpty) 'Cookie': cookieHeader},
              ),
            )
            .timeout(timeout);

        final setCookies = response.headers.map['set-cookie'];
        if (setCookies != null && setCookies.isNotEmpty) {
          await cookieStore.updateFromSetCookieHeaders(
            setCookies,
            requestUri: requestUri,
          );
        }

        final raw = response.data;
        final decoded = raw is String ? jsonDecode(raw) : raw;
        if (decoded is! Map) {
          throw const BilibiliParseException('接口返回格式异常');
        }
        return Map<String, dynamic>.from(decoded);
      } on DioException catch (error) {
        throw BilibiliException.fromDio(error);
      } on TimeoutException {
        throw const BilibiliOfflineException(
          BilibiliOfflineException.timeoutMessage,
          isTimeout: true,
        );
      } on FormatException {
        throw const BilibiliParseException('接口返回数据解析失败');
      }
    });
  }

  Future<WbiKeys> _ensureWbiKeys() async {
    final cached = _wbiKeys;
    final fetchedAt = _wbiKeysFetchedAt;
    if (cached != null &&
        fetchedAt != null &&
        DateTime.now().difference(fetchedAt) < _wbiKeyTtl) {
      return cached;
    }
    final pending = _wbiLoading ??= _loadWbiKeys();
    try {
      return await pending;
    } finally {
      if (identical(_wbiLoading, pending)) _wbiLoading = null;
    }
  }

  Future<WbiKeys> _loadWbiKeys() async {
    final response = await _send(
      '${BilibiliConstants.apiBase}/x/web-interface/nav',
      const {},
    );
    final data = response['data'];
    if (data is Map) {
      final wbiImg = data['wbi_img'];
      if (wbiImg is Map) {
        final keys = WbiSigner.parseKeys(
          asString(wbiImg['img_url']),
          asString(wbiImg['sub_url']),
        );
        if (keys.imgKey.isNotEmpty && keys.subKey.isNotEmpty) {
          _wbiKeys = keys;
          _wbiKeysFetchedAt = DateTime.now();
          return keys;
        }
      }
    }
    throw const BilibiliParseException('无法获取 WBI 签名密钥');
  }

  void _invalidateWbiKeys() {
    _wbiKeys = null;
    _wbiKeysFetchedAt = null;
  }
}

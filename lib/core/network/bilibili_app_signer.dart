import 'dart:convert';

import 'package:crypto/crypto.dart';

/// 计算 Bilibili App 请求签名：参数按 key 排序并 URL 编码后拼接 appSecret 取 MD5。
String signBilibiliAppParams(Map<String, Object?> params, String appSecret) {
  final entries =
      params.entries
          .map((entry) => MapEntry(entry.key, '${entry.value}'))
          .toList()
        ..sort((a, b) => a.key.compareTo(b.key));
  final query = entries
      .map(
        (entry) =>
            '${Uri.encodeQueryComponent(entry.key)}=${Uri.encodeQueryComponent(entry.value)}',
      )
      .join('&');
  return md5.convert(utf8.encode('$query$appSecret')).toString();
}

import 'package:flutter_riverpod/misc.dart' show ProviderException;

import '../network/bilibili_exception.dart';

/// 将异常转换为面向用户的错误提示（自动解包 Riverpod `ProviderException`）。
String errorMessageFor(Object error) {
  final unwrapped = _unwrap(error);
  if (unwrapped is BilibiliException) return unwrapped.message;
  return '操作失败，请稍后重试';
}

Object _unwrap(Object error) {
  var current = error;
  for (var i = 0; i < 5; i++) {
    switch (current) {
      case final ProviderException wrapped:
        current = wrapped.exception;
      default:
        return current;
    }
  }
  return current;
}

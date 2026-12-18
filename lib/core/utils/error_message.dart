import '../network/bilibili_exception.dart';

/// 将异常转换为面向用户的错误提示。
String errorMessageFor(Object error) {
  if (error is BilibiliException) return error.message;
  return '操作失败，请稍后重试';
}

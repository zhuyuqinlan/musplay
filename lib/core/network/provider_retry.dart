import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'bilibili_exception.dart';

/// 应用统一的 Provider 错误自动重试策略。
///
/// Riverpod 3 默认 `defaultRetry` 会对异常自动重试最多 10 次（200ms ~ 6.4s 退避），
/// 断网 / 超时时期间状态一直是 `loading`，导致页面一直转圈没有失败机制。
/// 这里对网络异常直接返回 null（不重试，立即进入 `AsyncError` 由页面展示重试按钮），
/// 非网络类异常最多自动重试 2 次。
Duration? appProviderRetry(int retryCount, Object error) {
  if (error is BilibiliNetworkException) return null;
  return ProviderContainer.defaultRetry(retryCount, error, maxRetries: 2);
}

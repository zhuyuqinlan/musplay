import 'package:dio/dio.dart';

/// Bilibili 请求异常基类。
sealed class BilibiliException implements Exception {
  const BilibiliException(this.message, {this.code});

  final String message;
  final int? code;

  @override
  String toString() => message;

  /// 将 Bilibili 接口 `code` 映射为领域异常。
  static BilibiliException fromApi(int code, String message) {
    final apiMessage = message.trim();
    switch (code) {
      case -101:
      case -658:
        return BilibiliAuthException(code: code);
      case -352:
        return BilibiliRiskControlException('请求校验失败，请稍后重试', code: code);
      case -412:
        return BilibiliRiskControlException(
          '请求被 Bilibili 风控拦截，请稍后重试',
          code: code,
        );
      case -799:
      case -509:
        return BilibiliRiskControlException('请求过于频繁，请稍后重试', code: code);
      case -403:
      case -689:
        return BilibiliPermissionException('没有访问权限，可能需要登录或相应会员权限', code: code);
      case -404:
      case 11010:
      case 62002:
      case 62004:
      case 62012:
      case 90003:
      case 7201006:
        return BilibiliNotFoundException(
          apiMessage.isEmpty ? '内容不存在或已失效' : apiMessage,
          code: code,
        );
      default:
        return BilibiliApiException(
          apiMessage.isEmpty ? '请求失败（code: $code）' : apiMessage,
          code: code,
        );
    }
  }

  /// 将 Dio 异常转换为领域异常。
  static BilibiliException fromDio(DioException error) {
    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const BilibiliOfflineException(
          BilibiliOfflineException.timeoutMessage,
          isTimeout: true,
        );
      case DioExceptionType.connectionError:
        return const BilibiliOfflineException(
          BilibiliOfflineException.offlineMessage,
        );
      case DioExceptionType.badResponse:
        final status = error.response?.statusCode;
        if (status == 412) {
          return const BilibiliRiskControlException(
            '请求被 Bilibili 风控拦截，请稍后重试',
            code: -412,
          );
        }
        if (status == 403) {
          return const BilibiliPermissionException(
            '请求被拒绝（HTTP 403）',
            code: -403,
          );
        }
        return BilibiliNetworkException('服务返回异常（HTTP ${status ?? '未知'}）');
      case DioExceptionType.cancel:
        return const BilibiliNetworkException('请求已取消');
      case DioExceptionType.badCertificate:
      case DioExceptionType.unknown:
        return const BilibiliNetworkException('网络请求失败，请检查网络后重试');
    }
  }
}

/// 账号未登录或登录已过期。
final class BilibiliAuthException extends BilibiliException {
  const BilibiliAuthException({super.code}) : super('登录已过期，请重新登录');
}

/// 风控拦截、请求校验失败或频率限制。
final class BilibiliRiskControlException extends BilibiliException {
  const BilibiliRiskControlException(super.message, {super.code});
}

/// 权限不足（可能需要登录或会员权限）。
final class BilibiliPermissionException extends BilibiliException {
  const BilibiliPermissionException(super.message, {super.code});
}

/// 内容不存在、不可见或已删除。
final class BilibiliNotFoundException extends BilibiliException {
  const BilibiliNotFoundException(super.message, {super.code});
}

/// 其他接口业务错误。
final class BilibiliApiException extends BilibiliException {
  const BilibiliApiException(super.message, {super.code});
}

/// 网络错误或服务异常。
class BilibiliNetworkException extends BilibiliException {
  const BilibiliNetworkException(super.message);
}

/// 断网或请求超时（无网络连接 / 连接超时 / 发送超时 / 接收超时）。
///
/// 属于 [BilibiliNetworkException] 子类，原有断网回退 `on BilibiliNetworkException`
/// 逻辑保持兼容；同时可单独识别以给出更明确的离线 / 超时提示。
final class BilibiliOfflineException extends BilibiliNetworkException {
  const BilibiliOfflineException(super.message, {this.isTimeout = false});

  /// 是否为超时（而非连接被拒绝等无网络错误）。
  final bool isTimeout;

  static const String offlineMessage = '当前无网络连接，请检查网络后重试';
  static const String timeoutMessage = '网络请求超时（10秒），请检查网络后重试';
}

/// 响应解析失败。
final class BilibiliParseException extends BilibiliException {
  const BilibiliParseException(super.message);
}

/// JSON 解析与展示格式化工具。
int asInt(dynamic value, {int fallback = 0}) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value.trim()) ?? fallback;
  return fallback;
}

String asString(dynamic value, {String fallback = ''}) {
  if (value == null) return fallback;
  return value.toString();
}

/// 规范化 Bilibili 图片 / 流地址：补全协议并优先使用 HTTPS。
String normalizeBilibiliUrl(String url) {
  var result = url.trim();
  if (result.isEmpty) return result;
  if (result.startsWith('//')) result = 'https:$result';
  if (result.startsWith('http://')) {
    result = 'https://${result.substring('http://'.length)}';
  }
  return result;
}

/// 去除搜索结果标题中的高亮标签。
String stripHtmlTags(String input) => input.replaceAll(RegExp(r'<[^>]*>'), '');

/// 解析搜索接口返回的时长文本（如 `4:02`、`1:02:03`）或数字秒数。
int parseDurationValue(dynamic value) {
  if (value is num) return value.toInt();
  if (value is! String) return 0;
  final text = value.trim();
  if (text.isEmpty) return 0;
  final direct = int.tryParse(text);
  if (direct != null) return direct;
  final parts = text
      .split(':')
      .map((part) => int.tryParse(part.trim()) ?? 0)
      .toList();
  if (parts.length == 2) return parts[0] * 60 + parts[1];
  if (parts.length == 3) return parts[0] * 3600 + parts[1] * 60 + parts[2];
  return 0;
}

/// 将秒数格式化为 `m:ss` 或 `h:mm:ss`。
String formatDuration(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final hours = safe ~/ 3600;
  final minutes = (safe % 3600) ~/ 60;
  final secs = safe % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  if (hours > 0) return '$hours:${two(minutes)}:${two(secs)}';
  return '$minutes:${two(secs)}';
}

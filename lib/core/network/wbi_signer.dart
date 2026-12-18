import 'dart:convert';

import 'package:crypto/crypto.dart';

/// WBI 签名所需的实时口令。
class WbiKeys {
  const WbiKeys({required this.imgKey, required this.subKey});

  final String imgKey;
  final String subKey;
}

/// Bilibili WBI 签名实现。
///
/// 算法参考 bilibili-API-collect `docs/misc/sign/wbi.md`：
/// 重排 img_key + sub_key 得到 mixin_key，参数加入 wts 后过滤、排序、编码并计算 MD5。
class WbiSigner {
  const WbiSigner._();

  static const List<int> _mixinKeyEncTab = [
    46, 47, 18, 2, 53, 8, 23, 32, 15, 50, 10, 31, 58, 3, 45, 35, //
    27, 43, 5, 49, 33, 9, 42, 19, 29, 28, 14, 39, 12, 38, 41, 13, //
    37, 48, 7, 16, 24, 55, 40, 61, 26, 17, 0, 1, 60, 51, 30, 4, //
    22, 25, 54, 21, 56, 59, 6, 63, 57, 62, 11, 36, 20, 34, 44, 52, //
  ];

  static final RegExp _filteredChars = RegExp(r"[!'()*]");

  /// 从 nav 接口返回的 `img_url` / `sub_url` 中提取 key。
  static WbiKeys parseKeys(String imgUrl, String subUrl) {
    String extract(String url) {
      final segments = Uri.tryParse(url)?.pathSegments ?? const <String>[];
      if (segments.isEmpty) return '';
      final fileName = segments.last;
      final dot = fileName.lastIndexOf('.');
      return dot > 0 ? fileName.substring(0, dot) : fileName;
    }

    return WbiKeys(imgKey: extract(imgUrl), subKey: extract(subUrl));
  }

  /// 计算 mixin_key。
  static String mixinKey(String imgKey, String subKey) {
    final raw = '$imgKey$subKey';
    final buffer = StringBuffer();
    for (final index in _mixinKeyEncTab) {
      if (index < raw.length) buffer.write(raw[index]);
    }
    final result = buffer.toString();
    return result.length > 32 ? result.substring(0, 32) : result;
  }

  /// 对参数签名，返回包含 `wts` 与 `w_rid` 的字符串参数表。
  static Map<String, String> sign(
    Map<String, dynamic> params, {
    required WbiKeys keys,
    int? timestamp,
  }) {
    final wts = (timestamp ?? DateTime.now().millisecondsSinceEpoch ~/ 1000)
        .toString();
    final entries = <String, String>{};
    params.forEach((key, value) {
      if (value == null) return;
      entries[key] = value.toString();
    });
    entries['wts'] = wts;

    final filtered = <String, String>{
      for (final entry in entries.entries)
        entry.key: entry.value.replaceAll(_filteredChars, ''),
    };

    final sortedKeys = filtered.keys.toList()..sort();
    final query = sortedKeys
        .map(
          (key) =>
              '${Uri.encodeComponent(key)}=${Uri.encodeComponent(filtered[key]!)}',
        )
        .join('&');

    final wRid = md5
        .convert(utf8.encode('$query${mixinKey(keys.imgKey, keys.subKey)}'))
        .toString();
    return {...filtered, 'w_rid': wRid};
  }
}

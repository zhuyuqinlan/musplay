/// 视频标识（BV 号或 AV 号）。
class VideoReference {
  const VideoReference({this.bvid, this.aid});

  final String? bvid;
  final int? aid;

  bool get isValid => (bvid != null && bvid!.isNotEmpty) || aid != null;

  String get routeId => bvid != null && bvid!.isNotEmpty ? bvid! : 'av$aid';
}

final RegExp _bvPattern = RegExp(r'[Bb][Vv]([0-9A-Za-z]{10})');
final RegExp _avPattern = RegExp(r'(?:^|[^0-9A-Za-z])[Aa][Vv](\d+)');
final RegExp _bareAvPattern = RegExp(r'^[Aa][Vv](\d+)$');

/// 从用户输入或链接中解析 BV 号 / AV 号；无法识别时返回 null。
VideoReference? parseVideoReference(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;

  final bvMatch = _bvPattern.firstMatch(text);
  if (bvMatch != null) {
    return VideoReference(bvid: 'BV${bvMatch.group(1)}');
  }

  final avMatch =
      _avPattern.firstMatch(text) ?? _bareAvPattern.firstMatch(text);
  if (avMatch != null) {
    final aid = int.tryParse(avMatch.group(1)!);
    if (aid != null && aid > 0) return VideoReference(aid: aid);
  }
  return null;
}

/// 从详情页路由参数解析视频标识，支持 `BV...` 与 `av123`。
VideoReference? parseVideoRouteId(String routeId) {
  final text = routeId.trim();
  if (text.isEmpty) return null;
  final bareBv = RegExp(r'^[Bb][Vv]([0-9A-Za-z]{10})$').firstMatch(text);
  if (bareBv != null) return VideoReference(bvid: 'BV${bareBv.group(1)}');
  final bareAv = RegExp(r'^[Aa][Vv](\d+)$').firstMatch(text);
  if (bareAv != null) {
    final aid = int.tryParse(bareAv.group(1)!);
    if (aid != null && aid > 0) return VideoReference(aid: aid);
  }
  return null;
}

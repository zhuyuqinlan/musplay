import 'json_utils.dart';

/// Bilibili 登录用户信息。
class BilibiliUser {
  const BilibiliUser({
    required this.mid,
    required this.uname,
    required this.face,
    required this.level,
    required this.vipStatus,
    required this.vipType,
  });

  final int mid;
  final String uname;
  final String face;
  final int level;
  final int vipStatus;
  final int vipType;

  bool get isVip => vipStatus == 1 || vipType > 0;

  Map<String, dynamic> toJson() => {
    'mid': mid,
    'uname': uname,
    'face': face,
    'level': level,
    'vipStatus': vipStatus,
    'vipType': vipType,
  };

  factory BilibiliUser.fromJson(Map<String, dynamic> json) {
    return BilibiliUser(
      mid: asInt(json['mid']),
      uname: asString(json['uname'], fallback: 'Bilibili 用户'),
      face: asString(json['face']),
      level: asInt(json['level']),
      vipStatus: asInt(json['vipStatus']),
      vipType: asInt(json['vipType']),
    );
  }

  factory BilibiliUser.fromNavData(Map<String, dynamic> data) {
    final levelInfo = data['level_info'];
    return BilibiliUser(
      mid: asInt(data['mid']),
      uname: asString(data['uname'], fallback: 'Bilibili 用户'),
      face: normalizeBilibiliUrl(asString(data['face'])),
      level: levelInfo is Map ? asInt(levelInfo['current_level']) : 0,
      vipStatus: asInt(data['vipStatus']),
      vipType: asInt(data['vipType']),
    );
  }
}

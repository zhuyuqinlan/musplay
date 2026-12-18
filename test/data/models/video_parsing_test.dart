import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/core/utils/video_reference.dart';
import 'package:musplay/data/models/json_utils.dart';
import 'package:musplay/data/models/video_detail.dart';
import 'package:musplay/data/models/video_search_result.dart';

void main() {
  group('parseVideoReference', () {
    test('识别 BV 号、AV 号与链接', () {
      expect(parseVideoReference('BV1xx411c7mD')?.bvid, 'BV1xx411c7mD');
      expect(parseVideoReference('bv1xx411c7mD')?.bvid, 'BV1xx411c7mD');
      expect(parseVideoReference('av170001')?.aid, 170001);
      expect(parseVideoReference('AV170001')?.aid, 170001);
      expect(
        parseVideoReference('https://www.bilibili.com/video/BV1xx411c7mD/?p=2')
            ?.bvid,
        'BV1xx411c7mD',
      );
      expect(parseVideoReference('普通搜索词'), isNull);
      expect(parseVideoReference(''), isNull);
      expect(parseVideoReference('save123'), isNull);
    });

    test('parseVideoRouteId 仅接受纯标识', () {
      expect(parseVideoRouteId('BV1xx411c7mD')?.bvid, 'BV1xx411c7mD');
      expect(parseVideoRouteId('av123')?.aid, 123);
      expect(parseVideoRouteId('https://example.com'), isNull);
    });
  });

  group('JSON 模型解析', () {
    test('搜索结果去除高亮标签并解析时长与封面', () {
      final data = jsonDecode('''
      {
        "page": 1,
        "pagesize": 20,
        "numResults": 42,
        "numPages": 3,
        "result": [
          {
            "bvid": "BV1xx411c7mD",
            "aid": 170001,
            "title": "<em class=\\"keyword\\">周杰伦</em> 晴天",
            "author": "UP 主",
            "mid": 99,
            "pic": "//i0.hdslb.com/bfs/archive/cover.jpg",
            "duration": "4:02",
            "description": "描述"
          }
        ]
      }
      ''') as Map<String, dynamic>;
      final result = VideoSearchResult.fromData(data);
      expect(result.total, 42);
      expect(result.numPages, 3);
      expect(result.hasMore, isTrue);
      expect(result.items.single.title, '周杰伦 晴天');
      expect(
        result.items.single.coverUrl,
        'https://i0.hdslb.com/bfs/archive/cover.jpg',
      );
      expect(result.items.single.durationSeconds, 242);
    });

    test('搜索无结果时返回空列表', () {
      final result = VideoSearchResult.fromData({
        'page': 1,
        'numResults': 0,
        'numPages': 0,
        'result': null,
      });
      expect(result.items, isEmpty);
      expect(result.hasMore, isFalse);
    });

    test('视频详情解析分 P 与 UP 主信息', () {
      final data = jsonDecode('''
      {
        "bvid": "BV1xx411c7mD",
        "aid": 170001,
        "cid": 1001,
        "title": "测试视频",
        "desc": "简介",
        "pic": "http://i0.hdslb.com/cover.jpg",
        "duration": 300,
        "pubdate": 1700000000,
        "owner": {"mid": 7, "name": "测试 UP", "face": "//i0.hdslb.com/face.jpg"},
        "stat": {"view": 12345},
        "pages": [
          {"cid": 1001, "page": 1, "part": "P1", "duration": 150},
          {"cid": 1002, "page": 2, "part": "P2", "duration": 150}
        ]
      }
      ''') as Map<String, dynamic>;
      final detail = VideoDetail.fromViewData(data);
      expect(detail.bvid, 'BV1xx411c7mD');
      expect(detail.coverUrl, 'https://i0.hdslb.com/cover.jpg');
      expect(detail.ownerName, '测试 UP');
      expect(detail.ownerFace, 'https://i0.hdslb.com/face.jpg');
      expect(detail.viewCount, 12345);
      expect(detail.pages.map((p) => p.cid).toList(), [1001, 1002]);
    });

    test('formatDuration 与 parseDurationValue', () {
      expect(formatDuration(0), '0:00');
      expect(formatDuration(242), '4:02');
      expect(formatDuration(3661), '1:01:01');
      expect(parseDurationValue('1:02:03'), 3723);
      expect(parseDurationValue(125), 125);
    });
  });
}

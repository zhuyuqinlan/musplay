import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:musplay/data/models/audio_stream.dart';

void main() {
  group('PlayUrlResult', () {
    test('合并 dash / dolby / flac 并按音质优先级排序', () {
      final data = jsonDecode('''
      {
        "dash": {
          "duration": 245,
          "audio": [
            {"id": 30216, "baseUrl": "http://upos.example/64.m4s", "backupUrl": ["//upos.example/64-backup.m4s"], "bandwidth": 64000, "codecs": "mp4a.40.5", "mimeType": "audio/mp4"},
            {"id": 30280, "base_url": "https://upos.example/192.m4s", "backup_url": ["https://upos.example/192-backup.m4s"], "bandwidth": 190000, "codecs": "mp4a.40.2", "mime_type": "audio/mp4"},
            {"id": 30232, "baseUrl": "https://upos.example/132-low.m4s", "bandwidth": 100000},
            {"id": 30232, "baseUrl": "https://upos.example/132-high.m4s", "bandwidth": 130000}
          ],
          "dolby": {
            "type": 1,
            "audio": [
              {"id": 30250, "baseUrl": "https://upos.example/dolby.m4s", "bandwidth": 448000, "codecs": "ec-3"}
            ]
          },
          "flac": {
            "display": true,
            "audio": {"id": 30251, "baseUrl": "https://upos.example/flac.m4s", "bandwidth": 900000, "codecs": "fLaC"}
          }
        }
      }
      ''') as Map<String, dynamic>;

      final result = PlayUrlResult.fromPlayUrlData(data);

      expect(result.durationSeconds, 245);
      expect(result.audioStreams.map((e) => e.id).toList(), [
        30251,
        30250,
        30280,
        30232,
        30232,
        30216,
      ]);
      expect(
        result.audioStreams[3].baseUrl,
        'https://upos.example/132-high.m4s',
      );
      expect(result.bestAudio?.qualityLabel, 'Hi-Res 无损');
      expect(result.bestAudio?.isLossless, isTrue);
      expect(result.audioStreams[2].qualityLabel, '192K');
      expect(result.audioStreams[2].candidates, [
        'https://upos.example/192.m4s',
        'https://upos.example/192-backup.m4s',
      ]);
      // http:// 会升级为 https://，// 会补全协议
      expect(result.audioStreams.last.baseUrl, 'https://upos.example/64.m4s');
      expect(result.audioStreams.last.backupUrls, [
        'https://upos.example/64-backup.m4s',
      ]);
      expect(result.bestAudio?.headers['Referer'], 'https://www.bilibili.com/');
      expect(result.bestAudio?.headers['User-Agent'], isNotEmpty);
      expect(result.expiresAt.isAfter(DateTime.now()), isTrue);
    });

    test('接口没有音频流时返回空列表', () {
      final result = PlayUrlResult.fromPlayUrlData({
        'dash': {'duration': 10, 'audio': null, 'dolby': null, 'flac': null},
      });
      expect(result.audioStreams, isEmpty);
      expect(result.bestAudio, isNull);
    });
  });
}

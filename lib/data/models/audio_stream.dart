import '../../core/constants/bilibili_constants.dart';
import 'json_utils.dart';

/// 音频流来源。
enum AudioSource { dash, dolby, flac }

/// 单条可用音频流（阶段 3 播放引擎的输入数据）。
class AudioStream {
  const AudioStream({
    required this.id,
    required this.qualityLabel,
    required this.codecs,
    required this.mimeType,
    required this.bandwidth,
    required this.baseUrl,
    required this.backupUrls,
    required this.source,
    required this.headers,
  });

  final int id;
  final String qualityLabel;
  final String codecs;
  final String mimeType;
  final int bandwidth;
  final String baseUrl;
  final List<String> backupUrls;
  final AudioSource source;

  /// 拉取 CDN 流时必须携带的请求头（Referer / User-Agent）。
  final Map<String, String> headers;

  /// 按优先级排列的候选地址（主地址在前，备用地址在后）。
  List<String> get candidates => [baseUrl, ...backupUrls];

  /// 本地音频文件（file:// 地址，无需 CDN 请求头）。
  factory AudioStream.local(String filePath, {String label = '本地文件'}) {
    final uri = Uri.file(filePath);
    return AudioStream(
      id: 0,
      qualityLabel: label,
      codecs: '',
      mimeType: '',
      bandwidth: 0,
      baseUrl: uri.toString(),
      backupUrls: const [],
      source: AudioSource.dash,
      headers: const {},
    );
  }

  bool get isLossless => id == 30251 || source == AudioSource.flac;

  static String qualityLabelFor(int id, AudioSource source) {
    if (source == AudioSource.flac || id == 30251) return 'Hi-Res 无损';
    if (source == AudioSource.dolby || id == 30250) return '杜比全景声';
    return switch (id) {
      30280 => '192K',
      30232 => '132K',
      30216 => '64K',
      _ => '音质 $id',
    };
  }

  static int priorityOf(int id, AudioSource source) {
    if (source == AudioSource.flac || id == 30251) return 5;
    if (source == AudioSource.dolby || id == 30250) return 4;
    return switch (id) {
      30280 => 3,
      30232 => 2,
      30216 => 1,
      _ => 0,
    };
  }

  factory AudioStream.fromJson(
    Map<String, dynamic> json, {
    AudioSource source = AudioSource.dash,
  }) {
    final id = asInt(json['id']);
    final rawBackups = json['backupUrl'] ?? json['backup_url'];
    final backups = <String>[];
    if (rawBackups is List) {
      for (final item in rawBackups) {
        final url = normalizeBilibiliUrl(asString(item));
        if (url.isNotEmpty) backups.add(url);
      }
    }
    return AudioStream(
      id: id,
      qualityLabel: qualityLabelFor(id, source),
      codecs: asString(json['codecs']),
      mimeType: asString(json['mimeType'] ?? json['mime_type']),
      bandwidth: asInt(json['bandwidth']),
      baseUrl: normalizeBilibiliUrl(
        asString(json['baseUrl'] ?? json['base_url']),
      ),
      backupUrls: List.unmodifiable(backups),
      source: source,
      headers: Map.unmodifiable(BilibiliConstants.streamHeaders),
    );
  }
}

/// playurl 接口解析结果，包含按推荐顺序排列的音频流。
class PlayUrlResult {
  const PlayUrlResult({
    required this.durationSeconds,
    required this.audioStreams,
    required this.expiresAt,
  });

  final int durationSeconds;
  final List<AudioStream> audioStreams;

  /// 播放地址预计过期时间（接口地址有效期约 120 分钟，这里预留 10 分钟余量）。
  final DateTime expiresAt;

  AudioStream? get bestAudio =>
      audioStreams.isEmpty ? null : audioStreams.first;

  bool get isExpired => !expiresAt.isAfter(DateTime.now());

  factory PlayUrlResult.fromPlayUrlData(
    Map<String, dynamic> data, {
    DateTime? now,
  }) {
    final dash = data['dash'];
    final streams = <AudioStream>[];
    if (dash is Map) {
      void addList(dynamic raw, AudioSource source) {
        if (raw is! List) return;
        for (final item in raw) {
          if (item is! Map) continue;
          final stream = AudioStream.fromJson(
            Map<String, dynamic>.from(item),
            source: source,
          );
          if (stream.baseUrl.isNotEmpty) streams.add(stream);
        }
      }

      addList(dash['audio'], AudioSource.dash);

      final dolby = dash['dolby'];
      if (dolby is Map) addList(dolby['audio'], AudioSource.dolby);

      final flac = dash['flac'];
      if (flac is Map) {
        final audio = flac['audio'];
        if (audio is Map) {
          final stream = AudioStream.fromJson(
            Map<String, dynamic>.from(audio),
            source: AudioSource.flac,
          );
          if (stream.baseUrl.isNotEmpty) streams.add(stream);
        }
      }
    }

    streams.sort((a, b) {
      final priority = AudioStream.priorityOf(
        b.id,
        b.source,
      ).compareTo(AudioStream.priorityOf(a.id, a.source));
      if (priority != 0) return priority;
      return b.bandwidth.compareTo(a.bandwidth);
    });

    final baseTime = now ?? DateTime.now();
    return PlayUrlResult(
      durationSeconds: dash is Map
          ? asInt(dash['duration'])
          : asInt(data['timelength']) ~/ 1000,
      audioStreams: List.unmodifiable(streams),
      expiresAt: baseTime.add(const Duration(minutes: 110)),
    );
  }
}

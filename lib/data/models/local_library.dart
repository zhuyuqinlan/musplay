import 'audio_stream.dart';

/// 本地存储使用的曲目快照（播放列表、收藏、最近播放、本地音乐共用）。
///
/// 不保存会过期的音频流地址，只保存视频引用与音质偏好；
/// 本地文件通过 [localPath] 直接播放。
class StoredTrack {
  const StoredTrack({
    required this.id,
    required this.title,
    required this.author,
    required this.coverUrl,
    required this.bvid,
    required this.aid,
    required this.cid,
    required this.durationMs,
    this.preferredStreamId,
    this.preferredSource,
    this.preferredQualityLabel,
    this.localPath,
  });

  final String id;
  final String title;
  final String author;
  final String coverUrl;
  final String bvid;
  final int aid;
  final int cid;
  final int durationMs;
  final int? preferredStreamId;
  final AudioSource? preferredSource;
  final String? preferredQualityLabel;
  final String? localPath;

  bool get isLocal => localPath != null && localPath!.isNotEmpty;

  Duration get duration => Duration(milliseconds: durationMs);

  String get qualityLabel => preferredQualityLabel ?? '自动音质';

  StoredTrack copyWith({
    String? title,
    String? author,
    String? coverUrl,
    String? localPath,
  }) {
    return StoredTrack(
      id: id,
      title: title ?? this.title,
      author: author ?? this.author,
      coverUrl: coverUrl ?? this.coverUrl,
      bvid: bvid,
      aid: aid,
      cid: cid,
      durationMs: durationMs,
      preferredStreamId: preferredStreamId,
      preferredSource: preferredSource,
      preferredQualityLabel: preferredQualityLabel,
      localPath: localPath ?? this.localPath,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'author': author,
    'coverUrl': coverUrl,
    'bvid': bvid,
    'aid': aid,
    'cid': cid,
    'durationMs': durationMs,
    'preferredStreamId': preferredStreamId,
    'preferredSource': preferredSource?.name,
    'preferredQualityLabel': preferredQualityLabel,
    'localPath': localPath,
  };

  static StoredTrack? fromJson(dynamic json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    final sourceName = json['preferredSource'];
    AudioSource? source;
    for (final value in AudioSource.values) {
      if (value.name == sourceName) source = value;
    }
    return StoredTrack(
      id: id,
      title: json['title'] is String ? json['title'] as String : '未知曲目',
      author: json['author'] is String ? json['author'] as String : '',
      coverUrl: json['coverUrl'] is String ? json['coverUrl'] as String : '',
      bvid: json['bvid'] is String ? json['bvid'] as String : '',
      aid: json['aid'] is int ? json['aid'] as int : 0,
      cid: json['cid'] is int ? json['cid'] as int : 0,
      durationMs: json['durationMs'] is int ? json['durationMs'] as int : 0,
      preferredStreamId: json['preferredStreamId'] is int
          ? json['preferredStreamId'] as int
          : null,
      preferredSource: source,
      preferredQualityLabel: json['preferredQualityLabel'] is String
          ? json['preferredQualityLabel'] as String
          : null,
      localPath: json['localPath'] is String ? json['localPath'] as String : null,
    );
  }
}

/// 本地播放列表。
class LocalPlaylist {
  const LocalPlaylist({
    required this.id,
    required this.name,
    required this.createdAtMs,
    required this.updatedAtMs,
    required this.tracks,
  });

  final String id;
  final String name;
  final int createdAtMs;
  final int updatedAtMs;
  final List<StoredTrack> tracks;

  LocalPlaylist copyWith({
    String? name,
    int? updatedAtMs,
    List<StoredTrack>? tracks,
  }) {
    return LocalPlaylist(
      id: id,
      name: name ?? this.name,
      createdAtMs: createdAtMs,
      updatedAtMs: updatedAtMs ?? this.updatedAtMs,
      tracks: tracks ?? this.tracks,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'createdAtMs': createdAtMs,
    'updatedAtMs': updatedAtMs,
    'tracks': tracks.map((track) => track.toJson()).toList(),
  };

  static LocalPlaylist? fromJson(dynamic json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    final rawTracks = json['tracks'];
    final tracks = <StoredTrack>[];
    if (rawTracks is List) {
      for (final item in rawTracks) {
        final track = StoredTrack.fromJson(item);
        if (track != null) tracks.add(track);
      }
    }
    return LocalPlaylist(
      id: id,
      name: json['name'] is String ? json['name'] as String : '未命名歌单',
      createdAtMs: json['createdAtMs'] is int ? json['createdAtMs'] as int : 0,
      updatedAtMs: json['updatedAtMs'] is int ? json['updatedAtMs'] as int : 0,
      tracks: List.unmodifiable(tracks),
    );
  }
}

/// 最近播放记录。
class RecentPlay {
  const RecentPlay({required this.track, required this.playedAtMs});

  final StoredTrack track;
  final int playedAtMs;

  Map<String, dynamic> toJson() => {
    'track': track.toJson(),
    'playedAtMs': playedAtMs,
  };

  static RecentPlay? fromJson(dynamic json) {
    if (json is! Map) return null;
    final track = StoredTrack.fromJson(json['track']);
    if (track == null) return null;
    return RecentPlay(
      track: track,
      playedAtMs: json['playedAtMs'] is int ? json['playedAtMs'] as int : 0,
    );
  }
}

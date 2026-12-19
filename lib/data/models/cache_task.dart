import 'local_library.dart';

/// 缓存任务状态。
enum CacheStatus { queued, caching, paused, completed, failed }

/// 收藏夹音频缓存任务。
class CacheTask {
  const CacheTask({
    required this.id,
    required this.track,
    required this.streamId,
    required this.qualityLabel,
    required this.status,
    required this.receivedBytes,
    required this.totalBytes,
    required this.createdAtMs,
    this.localPath,
    this.errorMessage,
  });

  final String id;
  final StoredTrack track;
  final int streamId;
  final String qualityLabel;
  final CacheStatus status;
  final int receivedBytes;
  final int totalBytes;
  final int createdAtMs;
  final String? localPath;
  final String? errorMessage;

  bool get isActive =>
      status == CacheStatus.queued ||
      status == CacheStatus.caching ||
      status == CacheStatus.paused;

  /// 0..1；未知总大小时返回 null。
  double? get progress {
    if (status == CacheStatus.completed) return 1;
    if (totalBytes <= 0) return null;
    return (receivedBytes / totalBytes).clamp(0.0, 1.0);
  }

  CacheTask copyWith({
    CacheStatus? status,
    int? receivedBytes,
    int? totalBytes,
    String? localPath,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CacheTask(
      id: id,
      track: track,
      streamId: streamId,
      qualityLabel: qualityLabel,
      status: status ?? this.status,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      createdAtMs: createdAtMs,
      localPath: localPath ?? this.localPath,
      errorMessage: clearError ? null : errorMessage ?? this.errorMessage,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'track': track.toJson(),
    'streamId': streamId,
    'qualityLabel': qualityLabel,
    'status': status.name,
    'receivedBytes': receivedBytes,
    'totalBytes': totalBytes,
    'createdAtMs': createdAtMs,
    'localPath': localPath,
    'errorMessage': errorMessage,
  };

  static CacheTask? fromJson(dynamic json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    final track = StoredTrack.fromJson(json['track']);
    if (track == null) return null;
    var status = CacheStatus.paused;
    for (final value in CacheStatus.values) {
      if (value.name == json['status']) status = value;
    }
    return CacheTask(
      id: id,
      track: track,
      streamId: json['streamId'] is int ? json['streamId'] as int : 0,
      qualityLabel: json['qualityLabel'] is String
          ? json['qualityLabel'] as String
          : track.qualityLabel,
      status: status,
      receivedBytes: json['receivedBytes'] is int
          ? json['receivedBytes'] as int
          : 0,
      totalBytes: json['totalBytes'] is int ? json['totalBytes'] as int : 0,
      createdAtMs: json['createdAtMs'] is int ? json['createdAtMs'] as int : 0,
      localPath: json['localPath'] is String
          ? json['localPath'] as String
          : null,
      errorMessage: json['errorMessage'] is String
          ? json['errorMessage'] as String
          : null,
    );
  }
}

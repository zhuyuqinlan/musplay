import 'local_library.dart';

/// 下载任务状态。
enum DownloadStatus { queued, downloading, paused, completed, failed }

/// 音频下载任务。
class DownloadTask {
  const DownloadTask({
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
  final DownloadStatus status;
  final int receivedBytes;
  final int totalBytes;
  final int createdAtMs;
  final String? localPath;
  final String? errorMessage;

  bool get isActive =>
      status == DownloadStatus.queued ||
      status == DownloadStatus.downloading ||
      status == DownloadStatus.paused;

  /// 0..1；未知总大小时返回 null。
  double? get progress {
    if (status == DownloadStatus.completed) return 1;
    if (totalBytes <= 0) return null;
    return (receivedBytes / totalBytes).clamp(0.0, 1.0);
  }

  DownloadTask copyWith({
    DownloadStatus? status,
    int? receivedBytes,
    int? totalBytes,
    String? localPath,
    String? errorMessage,
    bool clearError = false,
  }) {
    return DownloadTask(
      id: id,
      track: track,
      streamId: streamId,
      qualityLabel: qualityLabel,
      status: status ?? this.status,
      receivedBytes: receivedBytes ?? this.receivedBytes,
      totalBytes: totalBytes ?? this.totalBytes,
      createdAtMs: createdAtMs,
      localPath: localPath ?? this.localPath,
      errorMessage: clearError
          ? null
          : errorMessage ?? this.errorMessage,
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

  static DownloadTask? fromJson(dynamic json) {
    if (json is! Map) return null;
    final id = json['id'];
    if (id is! String || id.isEmpty) return null;
    final track = StoredTrack.fromJson(json['track']);
    if (track == null) return null;
    var status = DownloadStatus.paused;
    for (final value in DownloadStatus.values) {
      if (value.name == json['status']) status = value;
    }
    return DownloadTask(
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
      createdAtMs: json['createdAtMs'] is int
          ? json['createdAtMs'] as int
          : 0,
      localPath: json['localPath'] is String
          ? json['localPath'] as String
          : null,
      errorMessage: json['errorMessage'] is String
          ? json['errorMessage'] as String
          : null,
    );
  }
}

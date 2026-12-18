import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import '../../../data/models/local_library.dart';
import '../../library/application/library_actions_controller.dart';
import '../../playlist/application/local_library_controller.dart';
import 'download_naming.dart';

const _audioExtensions = [
  'mp3',
  'm4a',
  'aac',
  'flac',
  'wav',
  'ogg',
  'opus',
  'm4s',
];

/// 选择本地音频文件并复制到应用私有目录，加入「本地音乐」。
Future<ActionResult?> importLocalAudioFiles(WidgetRef ref) async {
  final files = await openFiles(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: '音频文件',
        extensions: _audioExtensions,
        mimeTypes: ['audio/*'],
      ),
    ],
    confirmButtonText: '导入',
  );
  if (files.isEmpty) return null;

  try {
    final base = await getApplicationSupportDirectory();
    final imported = Directory(
      '${base.path}${Platform.pathSeparator}imported',
    );
    if (!imported.existsSync()) {
      await imported.create(recursive: true);
    }
    final library = ref.read(localLibraryControllerProvider.notifier);
    var count = 0;
    for (var i = 0; i < files.length; i++) {
      final file = files[i];
      final rawName = file.name.trim();
      final name = rawName.isEmpty ? 'local_$i' : rawName;
      final sanitized = sanitizeFileName(name);
      var target =
          '${imported.path}${Platform.pathSeparator}$sanitized';
      if (File(target).existsSync()) {
        final stamp = DateTime.now().microsecondsSinceEpoch;
        target =
            '${imported.path}${Platform.pathSeparator}$stamp-$sanitized';
      }
      await file.saveTo(target);
      final dot = name.lastIndexOf('.');
      final title = dot > 0 ? name.substring(0, dot) : name;
      await library.addLocalTrack(
        StoredTrack(
          id: 'local:import:${DateTime.now().microsecondsSinceEpoch}:$i',
          title: title.isEmpty ? '本地音频' : title,
          author: '本地音乐',
          coverUrl: '',
          bvid: '',
          aid: 0,
          cid: 0,
          durationMs: 0,
          preferredQualityLabel: '本地文件',
          localPath: target,
        ),
      );
      count++;
    }
    return ActionResult.success('已导入 $count 个本地音频');
  } catch (_) {
    return const ActionResult.failure('导入本地音频失败，请检查文件权限后重试');
  }
}

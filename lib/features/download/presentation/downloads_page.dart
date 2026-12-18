import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../core/widgets/page_scaffold.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/download_task.dart';
import '../../../data/models/local_library.dart';
import '../../library/application/library_actions_controller.dart';
import '../../library/presentation/add_to_playlist_dialog.dart';
import '../../library/presentation/library_widgets.dart';
import '../../playlist/application/local_library_controller.dart';
import '../application/download_controller.dart';
import '../application/local_import.dart';

/// 下载页：下载任务管理与本地音乐。
class DownloadsPage extends ConsumerStatefulWidget {
  const DownloadsPage({super.key});

  @override
  ConsumerState<DownloadsPage> createState() => _DownloadsPageState();
}

class _DownloadsPageState extends ConsumerState<DownloadsPage> {
  Future<void> _import() async {
    final result = await importLocalAudioFiles(ref);
    if (result != null && mounted) showActionResult(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(downloadControllerProvider);
    final library = ref.watch(localLibraryControllerProvider);
    final theme = Theme.of(context);

    return PageScaffold(
      title: '下载',
      subtitle: '音频下载任务与本地音乐',
      trailing: OutlinedButton.icon(
        onPressed: _import,
        icon: const Icon(Icons.file_open_outlined, size: 18),
        label: const Text('导入本地音频'),
      ),
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppTokens.space8),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '下载任务 · ${tasks.length}',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (tasks.any(
                (task) => task.status == DownloadStatus.completed,
              ))
                TextButton(
                  onPressed: () => ref
                      .read(downloadControllerProvider.notifier)
                      .clearCompleted(),
                  child: const Text('清除已完成'),
                ),
            ],
          ),
          const SizedBox(height: AppTokens.space3),
          if (tasks.isEmpty)
            const EmptyStateView(
              icon: Icons.download_outlined,
              title: '还没有下载任务',
              message: '在视频详情页选择音频流后点击「下载」，下载完成后即可离线播放。',
            )
          else
            for (final task in tasks) _DownloadTaskCard(task: task),
          const SizedBox(height: AppTokens.space8),
          Text(
            '本地音乐 · ${library.localTracks.length}',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppTokens.space3),
          if (library.localTracks.isEmpty)
            EmptyStateView(
              icon: Icons.library_music_outlined,
              title: '还没有本地音乐',
              message: '下载完成的音频与手动导入的本地文件都会出现在这里，可直接离线播放。',
              actionLabel: '导入本地音频',
              onAction: _import,
            )
          else
            for (final track in library.localTracks)
              _LocalTrackTile(track: track),
        ],
      ),
    );
  }
}

class _DownloadTaskCard extends ConsumerWidget {
  const _DownloadTaskCard({required this.task});

  final DownloadTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final controller = ref.read(downloadControllerProvider.notifier);
    final actions = ref.read(libraryActionsProvider);
    final progress = task.progress;
    final statusText = switch (task.status) {
      DownloadStatus.queued => '排队中',
      DownloadStatus.downloading => '下载中',
      DownloadStatus.paused => '已暂停',
      DownloadStatus.failed => '下载失败',
      DownloadStatus.completed => '已完成',
    };
    final sizeText = _formatBytes(task.receivedBytes, task.totalBytes);
    final errorText =
        task.status == DownloadStatus.failed && task.errorMessage != null
        ? ' · ${task.errorMessage}'
        : '';

    return Card(
      margin: const EdgeInsets.only(bottom: AppTokens.space2),
      child: Padding(
        padding: const EdgeInsets.all(AppTokens.space3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LibraryCover(url: task.track.coverUrl, width: 72, height: 42),
                const SizedBox(width: AppTokens.space3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        task.track.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${task.qualityLabel} · $statusText · $sizeText$errorText',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: task.status == DownloadStatus.failed
                              ? colorScheme.error
                              : colorScheme.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
                _TaskActions(task: task),
              ],
            ),
            const SizedBox(height: AppTokens.space3),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppTokens.radiusXs),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                backgroundColor: colorScheme.surfaceContainerHighest,
              ),
            ),
            if (task.status == DownloadStatus.completed) ...[
              const SizedBox(height: AppTokens.space2),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: () async {
                    final localPath = task.localPath;
                    if (localPath == null || !File(localPath).existsSync()) {
                      showActionResult(
                        context,
                        const ActionResult.failure('本地文件不存在，请重新下载'),
                      );
                      return;
                    }
                    final track = task.track.copyWith(localPath: localPath);
                    final result = await actions.playStoredTrack(track);
                    if (context.mounted) showActionResult(context, result);
                  },
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('播放'),
                ),
              ),
            ],
            if (task.status == DownloadStatus.paused ||
                task.status == DownloadStatus.queued) ...[
              const SizedBox(height: AppTokens.space2),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: () => controller.resume(task.id),
                  icon: const Icon(Icons.play_arrow_rounded, size: 18),
                  label: const Text('继续下载'),
                ),
              ),
            ],
            if (task.status == DownloadStatus.failed) ...[
              const SizedBox(height: AppTokens.space2),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: () => controller.retry(task.id),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('重试'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TaskActions extends ConsumerWidget {
  const _TaskActions({required this.task});

  final DownloadTask task;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final controller = ref.read(downloadControllerProvider.notifier);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (task.status == DownloadStatus.downloading)
          IconButton(
            tooltip: '暂停',
            onPressed: () => controller.pause(task.id),
            icon: const Icon(Icons.pause_rounded),
          ),
        if (task.status == DownloadStatus.paused ||
            task.status == DownloadStatus.failed)
          IconButton(
            tooltip: task.status == DownloadStatus.failed ? '重试' : '继续下载',
            onPressed: () => task.status == DownloadStatus.failed
                ? controller.retry(task.id)
                : controller.resume(task.id),
            icon: const Icon(Icons.play_arrow_rounded),
          ),
        IconButton(
          tooltip: '删除任务',
          onPressed: () => controller.deleteTask(task.id),
          icon: const Icon(Icons.delete_outline_rounded),
        ),
      ],
    );
  }
}

class _LocalTrackTile extends ConsumerWidget {
  const _LocalTrackTile({required this.track});

  final StoredTrack track;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(libraryActionsProvider);
    final library = ref.read(localLibraryControllerProvider);
    return LibraryListTile(
      coverUrl: track.coverUrl,
      leadingIcon: Icons.library_music_outlined,
      title: track.title,
      subtitle:
          '${track.author.isEmpty ? '本地音乐' : track.author} · ${track.qualityLabel}',
      onTap: () async {
        final result = await actions.playStoredTrack(track);
        if (context.mounted) showActionResult(context, result);
      },
      trailing: PopupMenuButton<String>(
        tooltip: '更多操作',
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: (value) async {
          ActionResult result;
          switch (value) {
            case 'queue':
              result = await actions.enqueueStoredTrack(track);
            case 'favorite':
              result = await actions.toggleFavoriteTrack(track);
            case 'playlist':
              await showAddToPlaylistDialog(context, ref, track);
              return;
            case 'remove':
              await ref
                  .read(localLibraryControllerProvider.notifier)
                  .removeLocalTrack(track.id);
              result = const ActionResult.success('已从本地音乐移除');
            default:
              return;
          }
          if (context.mounted) showActionResult(context, result);
        },
        itemBuilder: (context) => [
          const PopupMenuItem(value: 'queue', child: Text('加入队列')),
          PopupMenuItem(
            value: 'favorite',
            child: Text(library.isFavorite(track.id) ? '取消本地收藏' : '收藏到本地'),
          ),
          const PopupMenuItem(value: 'playlist', child: Text('添加到歌单')),
          const PopupMenuItem(value: 'remove', child: Text('从本地音乐移除')),
        ],
      ),
    );
  }
}

String _formatBytes(int received, int total) {
  String format(int bytes) {
    if (bytes >= 1024 * 1024 * 1024) {
      return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
    }
    if (bytes >= 1024 * 1024) {
      return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
    }
    if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '$bytes B';
  }

  if (total <= 0) return received > 0 ? format(received) : '等待开始';
  return '${format(received)} / ${format(total)}';
}

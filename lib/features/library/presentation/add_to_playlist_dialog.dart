import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../data/models/local_library.dart';
import '../../playlist/application/local_library_controller.dart';
import '../application/library_actions_controller.dart';
import 'library_widgets.dart';

/// 选择本地歌单并把曲目添加进去；没有歌单时给出明确提示。
Future<void> showAddToPlaylistDialog(
  BuildContext context,
  WidgetRef ref,
  StoredTrack track, {
  String? initialPlaylistId,
}) async {
  final library = ref.read(localLibraryControllerProvider);
  if (library.playlists.isEmpty) {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('添加到歌单'),
        content: const Text('还没有本地歌单，请先到「歌单」页创建一个歌单。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了'),
          ),
        ],
      ),
    );
    return;
  }

  final selectedId = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: const Text('添加到歌单'),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: SizedBox(
            width: 360,
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final playlist in library.playlists)
                  ListTile(
                    leading: const Icon(Icons.queue_music_rounded),
                    title: Text(
                      playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text('${playlist.tracks.length} 首'),
                    selected: playlist.id == initialPlaylistId,
                    onTap: () => Navigator.of(context).pop(playlist.id),
                  ),
              ],
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.only(right: AppTokens.space4),
            child: TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('取消'),
            ),
          ),
        ),
      ],
    ),
  );
  if (selectedId == null || !context.mounted) return;
  LocalPlaylist? target;
  for (final playlist in library.playlists) {
    if (playlist.id == selectedId) target = playlist;
  }
  if (target == null) return;
  final result = await ref
      .read(libraryActionsProvider)
      .addEntryToPlaylist(
        target.id,
        track: track,
        playlistName: target.name,
      );
  if (context.mounted) showActionResult(context, result);
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/utils/error_message.dart';
import '../../../data/models/auth_state.dart';
import '../../../data/models/user_content.dart';
import '../../auth/application/auth_controller.dart';
import '../../library/application/library_actions_controller.dart';
import '../../library/presentation/library_widgets.dart';
import '../application/favorite_visibility_controller.dart';
import '../application/favorites_controller.dart';

/// 选择收藏夹并把当前视频加入其中；只列出设置中开启展示的收藏夹。
Future<void> showAddToFavoritesDialog(
  BuildContext context,
  WidgetRef ref, {
  required int aid,
}) async {
  final AuthState auth;
  try {
    auth = await ref.read(authControllerProvider.future);
  } catch (error) {
    if (context.mounted) {
      showActionResult(
        context,
        ActionResult.failure(errorMessageFor(error)),
      );
    }
    return;
  }
  if (!context.mounted) return;
  if (auth is! AuthLoggedIn) {
    showActionResult(
      context,
      const ActionResult.failure('请先登录 Bilibili 账号后加入收藏夹'),
    );
    return;
  }

  final selected = await showDialog<FavoriteFolder>(
    context: context,
    builder: (context) => const _AddToFavoritesDialog(),
  );
  if (selected == null || !context.mounted) return;

  final result = await ref
      .read(libraryActionsProvider)
      .addEntryToFavorites(
        aid: aid,
        mediaId: selected.mediaId,
        folderTitle: selected.title,
      );
  if (context.mounted) showActionResult(context, result);
}

class _AddToFavoritesDialog extends ConsumerWidget {
  const _AddToFavoritesDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final foldersAsync = ref.watch(favoriteFoldersProvider);
    final hiddenFolderIds = ref.watch(favoriteVisibilityProvider);
    return AlertDialog(
      title: const Text('加入收藏夹'),
      content: SizedBox(
        width: double.maxFinite,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 360),
          child: foldersAsync.when(
            loading: () => const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(
                child: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ),
            ),
            error: (error, stackTrace) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text('无法加载收藏夹：${errorMessageFor(error)}'),
            ),
            data: (folders) {
              final visibleFolders = folders
                  .where((folder) => !hiddenFolderIds.contains(folder.mediaId))
                  .toList(growable: false);
              if (visibleFolders.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(
                    folders.isEmpty
                        ? '还没有 Bilibili 收藏夹，请先在 Bilibili 创建收藏夹。'
                        : '设置中未开启任何收藏夹，请前往「设置 → 主界面收藏夹」开启。',
                  ),
                );
              }
              return ListView.separated(
                shrinkWrap: true,
                itemCount: visibleFolders.length,
                separatorBuilder: (context, index) =>
                    const Divider(height: 1),
                itemBuilder: (context, index) {
                  final folder = visibleFolders[index];
                  return ListTile(
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(
                      folder.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text('${folder.mediaCount} 个视频'),
                    onTap: () => Navigator.of(context).pop(folder),
                  );
                },
              );
            },
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
      ],
    );
  }
}

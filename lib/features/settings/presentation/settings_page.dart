import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/constants/bilibili_constants.dart';
import '../../../core/storage/preferences.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/page_scaffold.dart';
import '../../../data/data_providers.dart';
import '../../../data/models/auth_state.dart';
import '../../../data/models/cache_task.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/presentation/login_page.dart';
import '../../auth/presentation/logout_confirm.dart';
import '../../cache/application/cache_controller.dart';
import '../../favorites/application/favorite_visibility_controller.dart';
import '../../favorites/application/favorites_controller.dart';
import '../application/theme_mode_controller.dart';
import 'global_hotkey_section.dart';

/// 设置页：主题模式切换与关于信息。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final themeMode = ref.watch(themeModeProvider);
    final authAsync = ref.watch(authControllerProvider);
    final store = ref.watch(settingsStoreProvider);
    final isDesktopPlatform =
        !kIsWeb && (Platform.isLinux || Platform.isWindows);
    final persistenceAvailable = ref
        .watch(authRepositoryProvider)
        .persistenceAvailable;
    final isLoggedIn = authAsync.value is AuthLoggedIn;
    final foldersAsync = isLoggedIn ? ref.watch(favoriteFoldersProvider) : null;
    final hiddenFolders = ref.watch(favoriteVisibilityProvider);
    final cacheTasks = ref.watch(cacheControllerProvider);
    final cachedCount = cacheTasks
        .where((task) => task.status == CacheStatus.completed)
        .length;
    final hasCacheTasks = cacheTasks.isNotEmpty;

    return PageScaffold(
      title: '设置',
      subtitle: '账号、外观、关于与开源许可',
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
          Text(
            '账号',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            clipBehavior: Clip.antiAlias,
            child: authAsync.when(
              loading: () => const ListTile(
                leading: SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                title: Text('正在检查登录状态…'),
              ),
              error: (error, stackTrace) => ListTile(
                leading: Icon(
                  Icons.error_outline_rounded,
                  color: theme.colorScheme.error,
                ),
                title: const Text('无法获取登录状态'),
                subtitle: Text(errorMessageFor(error)),
                trailing: TextButton(
                  onPressed: () =>
                      ref.read(authControllerProvider.notifier).refresh(),
                  child: const Text('重试'),
                ),
              ),
              data: (auth) => switch (auth) {
                AuthLoggedIn(:final user) => Column(
                  children: [
                    ListTile(
                      leading: ClipOval(
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: user.face.isEmpty
                              ? Container(
                                  color: theme.colorScheme.secondaryContainer,
                                  child: Icon(
                                    Icons.person_rounded,
                                    color:
                                        theme.colorScheme.onSecondaryContainer,
                                  ),
                                )
                              : Image.network(
                                  user.face,
                                  fit: BoxFit.cover,
                                  headers: BilibiliConstants.streamHeaders,
                                  errorBuilder: (context, error, stackTrace) =>
                                      Container(
                                        color: theme
                                            .colorScheme
                                            .secondaryContainer,
                                        child: Icon(
                                          Icons.person_rounded,
                                          color: theme
                                              .colorScheme
                                              .onSecondaryContainer,
                                        ),
                                      ),
                                ),
                        ),
                      ),
                      title: Text(
                        user.uname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        'UID ${user.mid} · Lv.${user.level}'
                        '${user.isVip ? ' · 大会员' : ''}',
                      ),
                    ),
                    const Divider(indent: 72),
                    ListTile(
                      leading: const Icon(Icons.logout_rounded),
                      title: const Text('退出登录'),
                      subtitle: const Text('清除本机保存的登录 Cookie'),
                      onTap: () => confirmLogoutDialog(context, ref),
                    ),
                  ],
                ),
                AuthExpired() => ListTile(
                  leading: const Icon(Icons.lock_clock_outlined),
                  title: const Text('登录已过期'),
                  subtitle: const Text('请重新扫码登录以继续访问账号内容'),
                  trailing: FilledButton.tonal(
                    onPressed: () => openLogin(context),
                    child: const Text('重新登录'),
                  ),
                ),
                AuthUnknown() || AuthLoggedOut() => ListTile(
                  leading: const Icon(Icons.account_circle_outlined),
                  title: const Text('未登录'),
                  subtitle: const Text('登录后可访问收藏夹与历史记录'),
                  trailing: FilledButton.tonal(
                    onPressed: () => openLogin(context),
                    child: const Text('扫码登录'),
                  ),
                ),
              },
            ),
          ),
          if (isLoggedIn && foldersAsync != null) ...[
            const SizedBox(height: 28),
            Card(
              clipBehavior: Clip.antiAlias,
              child: ExpansionTile(
                key: const PageStorageKey('settings.favorite_folders'),
                tilePadding: const EdgeInsets.symmetric(horizontal: 20),
                childrenPadding: const EdgeInsets.only(bottom: 8),
                title: Text(
                  '主界面收藏夹',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  '开启的收藏夹会作为歌单显示在主界面，关闭后隐藏。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                children: [
                  Align(
                    alignment: Alignment.centerRight,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Wrap(
                        spacing: 8,
                        children: [
                          foldersAsync.maybeWhen(
                            data: (folders) => folders.isEmpty
                                ? const SizedBox.shrink()
                                : TextButton.icon(
                                    onPressed: () => ref
                                        .read(
                                          favoriteVisibilityProvider.notifier,
                                        )
                                        .setAllVisible([
                                          for (final f in folders) f.mediaId,
                                        ], visible: hiddenFolders.isNotEmpty),
                                    icon: Icon(
                                      hiddenFolders.isNotEmpty
                                          ? Icons.visibility_rounded
                                          : Icons.visibility_off_rounded,
                                      size: 18,
                                    ),
                                    label: Text(
                                      hiddenFolders.isNotEmpty
                                          ? '全部展示'
                                          : '全部隐藏',
                                    ),
                                  ),
                            orElse: () => const SizedBox.shrink(),
                          ),
                          TextButton.icon(
                            onPressed: () =>
                                ref.invalidate(favoriteFoldersProvider),
                            icon: const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('刷新收藏夹'),
                          ),
                        ],
                      ),
                    ),
                  ),
                  foldersAsync.when(
                    loading: () => const ListTile(
                      leading: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                      title: Text('正在加载收藏夹…'),
                    ),
                    error: (error, stackTrace) => ListTile(
                      leading: Icon(
                        Icons.error_outline_rounded,
                        color: theme.colorScheme.error,
                      ),
                      title: const Text('无法加载收藏夹'),
                      subtitle: Text(errorMessageFor(error)),
                      trailing: TextButton(
                        onPressed: () =>
                            ref.invalidate(favoriteFoldersProvider),
                        child: const Text('重试'),
                      ),
                    ),
                    data: (folders) {
                      if (folders.isEmpty) {
                        return const ListTile(
                          leading: Icon(Icons.folder_open_rounded),
                          title: Text('还没有 Bilibili 收藏夹'),
                          subtitle: Text('在 Bilibili 收藏视频后，会显示在这里。'),
                        );
                      }
                      return Column(
                        children: [
                          for (var i = 0; i < folders.length; i++) ...[
                            if (i > 0) const Divider(indent: 20, endIndent: 20),
                            SwitchListTile(
                              title: Text(
                                folders[i].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              subtitle: Text(
                                '${folders[i].mediaCount} 个视频 · '
                                '${hiddenFolders.contains(folders[i].mediaId) ? '已隐藏' : '在主界面展示'}',
                              ),
                              value: !hiddenFolders.contains(
                                folders[i].mediaId,
                              ),
                              onChanged: (visible) => ref
                                  .read(favoriteVisibilityProvider.notifier)
                                  .setFolderVisible(
                                    folders[i].mediaId,
                                    visible,
                                  ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ],
          if (!persistenceAvailable) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 16,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '系统密钥环不可用，登录状态仅保存在本次会话中，重启后需要重新登录。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 28),
          Text(
            '外观',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '主题模式',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '选择 Musplay 的外观，设置会自动保存并在下次启动时恢复。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<ThemeMode>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(
                          value: ThemeMode.system,
                          label: Text('跟随系统'),
                        ),
                        ButtonSegment(
                          value: ThemeMode.light,
                          label: Text('浅色'),
                        ),
                        ButtonSegment(value: ThemeMode.dark, label: Text('深色')),
                      ],
                      selected: {themeMode},
                      onSelectionChanged: (selection) {
                        ref
                            .read(themeModeProvider.notifier)
                            .setThemeMode(selection.first);
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isDesktopPlatform) ...[
            const SizedBox(height: 28),
            Text(
              '桌面',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: SwitchListTile(
                title: const Text('关闭窗口时最小化到托盘'),
                subtitle: const Text('点击窗口关闭按钮时隐藏到系统托盘，继续后台播放'),
                value: store.readCloseToTray(),
                onChanged: (value) async {
                  await store.writeCloseToTray(value);
                  if (context.mounted) {
                    // 触发重建以反映开关状态
                    ref.invalidate(settingsStoreProvider);
                  }
                },
              ),
            ),
            const SizedBox(height: 12),
            const GlobalHotkeySection(),
          ],
          const SizedBox(height: 28),
          Text(
            '离线缓存',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    cachedCount > 0
                        ? '已缓存 $cachedCount 首音频'
                        : hasCacheTasks
                        ? '有 ${cacheTasks.length} 个缓存任务未完成'
                        : '暂无离线缓存',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (cachedCount > 0)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        '占用 ${_formatCacheSize(ref.read(cacheControllerProvider.notifier).totalCachedBytes())}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    '播放收藏夹歌曲时会自动缓存音频。清理会删除全部离线音频文件，不会影响收藏夹列表、缩略图与设置。',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: hasCacheTasks
                          ? () => _confirmClearCache(context, ref)
                          : null,
                      icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                      label: const Text('清理所有缓存'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 28),
          Text(
            '关于',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.info_outline_rounded),
                  title: const Text('版本'),
                  trailing: Text(
                    AppConstants.appVersion,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const Divider(indent: 56),
                ListTile(
                  leading: const Icon(Icons.description_outlined),
                  title: const Text('开源许可'),
                  subtitle: const Text('MIT License 与第三方依赖许可'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => showLicensePage(
                    context: context,
                    applicationName: AppConstants.appName,
                    applicationVersion: AppConstants.appVersion,
                    applicationLegalese:
                        'MIT License · Copyright (c) ${AppConstants.copyrightYear} ${AppConstants.copyrightHolder}',
                  ),
                ),
                const Divider(indent: 56),
                ListTile(
                  leading: const Icon(Icons.favorite_outline_rounded),
                  title: const Text('致谢与声明'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => _showAcknowledgements(context),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmClearCache(BuildContext context, WidgetRef ref) async {
    final sizeText = _formatCacheSize(
      ref.read(cacheControllerProvider.notifier).totalCachedBytes(),
    );
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('清理所有缓存？'),
        content: Text(
          '将删除全部已缓存的离线音频文件（共 $sizeText），收藏夹列表不会被清除。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('清理'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(cacheControllerProvider.notifier).clearAll();
  }

  Future<void> _showAcknowledgements(BuildContext context) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('致谢与声明'),
        content: const SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Text(
              'Musplay 使用 Flutter 与 Dart 独立实现。\n\n'
              '产品功能与设计思路参考了 wood3n/biu'
              '（https://github.com/wood3n/biu），该项目采用 '
              'PolyForm Noncommercial License 1.0.0。\n\n'
              'Musplay 不复制、不包含 Biu 的源代码或受版权保护的素材，'
              '仅作为产品与设计灵感的致谢参考。\n\n'
              'Musplay 是独立的非官方第三方应用，与 Bilibili 无关联，'
              '也未获得 Bilibili 的认可或背书。\n\n'
              'Musplay 原创代码采用 MIT License 开源；第三方依赖与资源'
              '仍受各自许可证约束。\n\n'
              '桌面端音频播放使用 libmpv（LGPL-3.0-or-later），'
              '其许可证与源码信息见「开源许可」。',
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}

/// 缓存体积格式化：小于 1 MB 显示 KB，小于 1 GB 显示 MB，否则 GB。
String _formatCacheSize(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(kb < 10 ? 1 : 0)} KB';
  final mb = kb / 1024;
  if (mb < 1024) return '${mb.toStringAsFixed(mb < 10 ? 1 : 0)} MB';
  final gb = mb / 1024;
  return '${gb.toStringAsFixed(gb < 10 ? 2 : 1)} GB';
}

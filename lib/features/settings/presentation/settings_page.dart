import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/constants/app_constants.dart';
import '../../../core/widgets/page_scaffold.dart';
import '../application/theme_mode_controller.dart';

/// 设置页：主题模式切换与关于信息。
class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final themeMode = ref.watch(themeModeProvider);

    return PageScaffold(
      title: '设置',
      subtitle: '外观、关于与开源许可',
      child: ListView(
        padding: const EdgeInsets.only(bottom: 32),
        children: [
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
                        ButtonSegment(
                          value: ThemeMode.dark,
                          label: Text('深色'),
                        ),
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
                    '${AppConstants.appVersion} · 阶段 1',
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
              '仍受各自许可证约束。',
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

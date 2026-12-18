import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/navigation/app_destination.dart';
import '../../../core/constants/app_constants.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/widgets/page_scaffold.dart';

/// 首页：展示项目概览、当前阶段进度与各功能模块入口。
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final modules = AppDestination.values
        .where((destination) => destination != AppDestination.home)
        .toList(growable: false);

    return PageScaffold(
      title: '首页',
      subtitle: '${AppConstants.appName} · ${AppConstants.appDescription}',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppTokens.space8),
        children: [
          const _HeroCard(),
          const SizedBox(height: AppTokens.space8),
          Text(
            '功能模块',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppTokens.space3),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 380,
              mainAxisExtent: 124,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
            ),
            itemCount: modules.length,
            itemBuilder: (context, index) =>
                _ModuleCard(destination: modules[index]),
          ),
          const SizedBox(height: AppTokens.space8),
          Text(
            '开发进度',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppTokens.space3),
          const _ProgressCard(),
        ],
      ),
    );
  }
}

class _HeroCard extends StatelessWidget {
  const _HeroCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final appColors = context.appColors;

    // 主视觉：单色实底 + 右侧低对比度波形装饰，不使用渐变堆砌。
    return Container(
      padding: const EdgeInsets.all(AppTokens.space6),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppTokens.radiusXl),
        color: appColors.accent,
      ),
      child: Stack(
        children: [
          Positioned(
            right: -8,
            bottom: -16,
            child: Icon(
              Icons.graphic_eq_rounded,
              size: 128,
              color: appColors.onAccent.withValues(alpha: 0.14),
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space2 + 2,
                  vertical: AppTokens.space1,
                ),
                decoration: BoxDecoration(
                  color: appColors.onAccent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(AppTokens.radiusFull),
                ),
                child: Text(
                  '阶段 3 · 播放器',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: appColors.onAccent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: AppTokens.space2 + 2),
              Text(
                '把 Bilibili 的声音，留在 Musplay。',
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: appColors.onAccent,
                ),
              ),
              const SizedBox(height: AppTokens.space2),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: Text(
                  '基于 Flutter 构建的跨平台 Bilibili 音频播放器，目标平台为 Windows、Linux 与 Android。',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: appColors.onAccent.withValues(alpha: 0.82),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({required this.destination});

  final AppDestination destination;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go(destination.route),
        child: Padding(
          padding: const EdgeInsets.all(AppTokens.space4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: colorScheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(AppTokens.radiusSm),
                ),
                child: Icon(
                  destination.icon,
                  size: 22,
                  color: colorScheme.onSecondaryContainer,
                ),
              ),
              const SizedBox(width: AppTokens.space3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            destination.label,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          '阶段 ${destination.phase}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      destination.summary,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard();

  static const List<(int, String, String)> _phases = [
    (1, '项目基础', '已完成：工程初始化、依赖、目录结构、主题、响应式布局与导航'),
    (2, 'Bilibili API', '已完成：网络层、WBI 签名、扫码登录、用户信息、搜索、视频信息与音频流解析'),
    (3, '播放器', '已完成：统一播放接口、队列、循环/随机、进度/音量/倍速、错误恢复与断点恢复、后台播放与系统媒体控制'),
    (4, '音乐管理', '计划中：收藏夹、播放列表、历史记录、稍后再看与本地音乐'),
    (5, '平台适配', '计划中：系统托盘、Linux Wayland / MPRIS、Android 后台播放与 Mini Player'),
    (6, '打包与发布', '计划中：Windows 安装包、Linux AppImage / DEB、Android APK'),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            for (var i = 0; i < _phases.length; i++) ...[
              if (i > 0) const Divider(indent: 20, endIndent: 20),
              ListTile(
                leading: Icon(
                  i <= 2
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  color: i <= 2
                      ? colorScheme.primary
                      : colorScheme.onSurfaceVariant,
                ),
                title: Text(
                  '阶段 ${_phases[i].$1} · ${_phases[i].$2}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  _phases[i].$3,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

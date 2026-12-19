import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/navigation/app_destination.dart';
import '../../../app/theme/app_tokens.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/breakpoints.dart';
import '../../../core/widgets/page_scaffold.dart';
import '../../../app/theme/app_colors.dart';

/// 首页：产品主视觉、使用提示与移动端隐藏模块入口。
class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final compact = AppBreakpoints.isCompact(MediaQuery.sizeOf(context).width);
    final extraDestinations = AppDestination.values
        .where(
          (destination) =>
              destination != AppDestination.home && !destination.primary,
        )
        .toList(growable: false);

    return PageScaffold(
      title: '首页',
      subtitle: '${AppConstants.appName} · ${AppConstants.appDescription}',
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppTokens.space8),
        children: [
          const _HeroCard(),
          if (compact && extraDestinations.isNotEmpty) ...[
            const SizedBox(height: AppTokens.space8),
            Text(
              '更多入口',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: AppTokens.space3),
            for (final destination in extraDestinations)
              Padding(
                padding: const EdgeInsets.only(bottom: AppTokens.space2),
                child: _DestinationCard(destination: destination),
              ),
          ],
          const SizedBox(height: AppTokens.space8),
          Text(
            '使用提示',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: AppTokens.space3),
          const _TipsCard(),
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
                  '跨平台 Bilibili 音频播放器，支持 Windows、Linux 与 Android；收藏夹即歌单，支持缓存离线播放。',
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

class _DestinationCard extends StatelessWidget {
  const _DestinationCard({required this.destination});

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
                    Text(
                      destination.label,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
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
              Icon(
                Icons.chevron_right_rounded,
                color: colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TipsCard extends StatelessWidget {
  const _TipsCard();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final tips = <(IconData, String)>[
      (Icons.search_rounded, '在搜索页输入关键词、BV / AV 号或视频链接即可播放。'),
      (Icons.bookmarks_rounded, 'Bilibili 收藏夹就是歌单，可直接播放或全部加入队列。'),
      (Icons.download_for_offline_outlined, '播放收藏夹歌曲时会自动缓存到对应收藏夹文件夹，也可点击右侧缓存按钮手动缓存。'),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            for (var i = 0; i < tips.length; i++) ...[
              if (i > 0) const Divider(indent: 20, endIndent: 20),
              ListTile(
                leading: Icon(tips[i].$1, color: colorScheme.primary),
                title: Text(
                  tips[i].$2,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

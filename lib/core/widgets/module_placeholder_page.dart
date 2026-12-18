import 'package:material_ui/material_ui.dart';

import '../../app/navigation/app_destination.dart';
import '../../app/theme/app_tokens.dart';
import 'page_scaffold.dart';

/// 尚未实现模块的说明页。
///
/// 明确展示目标阶段与计划能力，不提供任何虚假功能或无效按钮。
class ModulePlaceholderPage extends StatelessWidget {
  const ModulePlaceholderPage({
    super.key,
    required this.destination,
    required this.features,
  });

  final AppDestination destination;
  final List<String> features;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return PageScaffold(
      title: destination.label,
      subtitle: destination.summary,
      child: ListView(
        padding: const EdgeInsets.only(bottom: AppTokens.space8),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(AppTokens.space6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      // 模块图标：强调色浅底，与侧边栏选中态呼应。
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusLg,
                          ),
                        ),
                        child: Icon(
                          destination.icon,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: AppTokens.space4),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${destination.label}模块',
                              style: theme.textTheme.titleLarge,
                            ),
                            const SizedBox(height: AppTokens.space1),
                            Text(
                              '计划于第 ${destination.phase} 阶段实现',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppTokens.space3,
                          vertical: AppTokens.space2,
                        ),
                        decoration: BoxDecoration(
                          color: colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(
                            AppTokens.radiusFull,
                          ),
                        ),
                        child: Text(
                          '阶段 ${destination.phase}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colorScheme.onSecondaryContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppTokens.space5),
                  Text(
                    '当前版本已完成导航与布局基础，该模块的业务功能尚未接入。',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: AppTokens.space5),
                  Text('计划能力', style: theme.textTheme.titleSmall),
                  const SizedBox(height: AppTokens.space3),
                  for (final feature in features)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppTokens.space3),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.check_circle_outline_rounded,
                              size: 18,
                              color: colorScheme.primary,
                            ),
                          ),
                          const SizedBox(width: AppTokens.space2),
                          Expanded(
                            child: Text(
                              feature,
                              style: theme.textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

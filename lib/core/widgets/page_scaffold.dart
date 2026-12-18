import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_tokens.dart';
import '../utils/breakpoints.dart';

/// 页面通用骨架：统一内边距、标题区与内容最大宽度。
class PageScaffold extends StatelessWidget {
  const PageScaffold({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    required this.child,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final compact = AppBreakpoints.isCompact(MediaQuery.sizeOf(context).width);
    final pagePadding = compact
        ? AppTokens.pagePaddingCompact
        : AppTokens.pagePaddingWide;

    return SafeArea(
      bottom: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppBreakpoints.contentMaxWidth,
          ),
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              pagePadding,
              compact ? AppTokens.space5 : AppTokens.space8,
              pagePadding,
              0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: theme.textTheme.headlineMedium,
                          ),
                          if (subtitle != null) ...[
                            const SizedBox(height: AppTokens.space1),
                            Text(
                              subtitle!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: AppTokens.space4),
                      trailing!,
                    ],
                  ],
                ),
                const SizedBox(height: AppTokens.space6),
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

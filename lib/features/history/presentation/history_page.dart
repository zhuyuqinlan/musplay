import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../core/utils/error_message.dart';
import '../../../core/widgets/page_scaffold.dart';
import '../../../core/widgets/state_views.dart';
import '../../../data/models/auth_state.dart';
import '../../../data/models/user_content.dart';
import '../../auth/application/auth_controller.dart';
import '../../auth/presentation/login_page.dart';
import '../../library/application/library_actions_controller.dart';
import '../../library/presentation/library_widgets.dart';
import '../application/history_controller.dart';

/// 历史页：只展示 Bilibili 观看历史，不在本地记录播放历史。
class HistoryPage extends ConsumerWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return PageScaffold(
      title: '历史',
      subtitle: 'Bilibili 观看历史',
      trailing: IconButton(
        tooltip: '刷新',
        onPressed: () => ref.read(historyControllerProvider.notifier).refresh(),
        icon: const Icon(Icons.refresh_rounded),
      ),
      child: const _BilibiliHistoryView(),
    );
  }
}

class _BilibiliHistoryView extends ConsumerWidget {
  const _BilibiliHistoryView();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authAsync = ref.watch(authControllerProvider);
    return authAsync.when(
      loading: () => const LoadingStateView(label: '正在检查登录状态…'),
      error: (error, stackTrace) => ErrorStateView(
        message: errorMessageFor(error),
        onRetry: () => ref.read(authControllerProvider.notifier).refresh(),
      ),
      data: (auth) {
        if (auth is AuthExpired) {
          return EmptyStateView(
            icon: Icons.lock_clock_outlined,
            title: '登录已过期',
            message: 'Bilibili 登录状态已失效，请重新扫码登录后查看历史记录。',
            actionLabel: '重新登录',
            onAction: () => openLogin(context),
          );
        }
        if (auth is! AuthLoggedIn) {
          return EmptyStateView(
            icon: Icons.history_rounded,
            title: '登录后查看 Bilibili 观看历史',
            message: '登录 Bilibili 账号后，可以同步最近的观看记录并继续播放。',
            actionLabel: '登录 Bilibili',
            onAction: () => openLogin(context),
          );
        }
        final async = ref.watch(historyControllerProvider);
        return async.when(
          loading: () => const LoadingStateView(label: '正在加载观看历史…'),
          error: (error, stackTrace) => ErrorStateView(
            message: errorMessageFor(error),
            onRetry: () => ref.invalidate(historyControllerProvider),
          ),
          data: (state) {
            if (state.items.isEmpty) {
              return const EmptyStateView(
                icon: Icons.history_rounded,
                title: '暂无观看历史',
                message: '在 Bilibili 观看视频后，会同步显示在这里。',
              );
            }
            return ListView.builder(
              itemCount:
                  state.items.length +
                  (state.hasMore || state.loadMoreError != null ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= state.items.length) {
                  return _HistoryLoadMoreFooter(
                    loading: state.loadingMore,
                    errorMessage: state.loadMoreError,
                    onTap: () =>
                        ref.read(historyControllerProvider.notifier).loadMore(),
                  );
                }
                return _HistoryTile(item: state.items[index]);
              },
            );
          },
        );
      },
    );
  }
}

class _HistoryTile extends ConsumerWidget {
  const _HistoryTile({required this.item});

  final BilibiliHistoryItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final actions = ref.read(libraryActionsProvider);
    final routeId = item.bvid.isNotEmpty ? item.bvid : 'av${item.aid}';
    final progress = item.progressSeconds > 0
        ? '（看到${_formatSeconds(item.progressSeconds)}）'
        : '';
    return LibraryListTile(
      coverUrl: item.coverUrl,
      title: item.title.isEmpty ? '未命名视频' : item.title,
      subtitle:
          '${item.author} · ${_formatSeconds(item.durationSeconds)}$progress'
          ' · ${_formatViewedAt(item.viewedAtSeconds)}',
      onTap: () => context.push('/video/$routeId'),
      trailing: PopupMenuButton<String>(
        tooltip: '更多操作',
        icon: const Icon(Icons.more_vert_rounded),
        onSelected: (value) async {
          switch (value) {
            case 'play':
              await actions.playEntry(
                bvid: item.bvid,
                aid: item.aid,
                cid: item.cid,
              );
            case 'next':
              await actions.enqueueEntry(
                bvid: item.bvid,
                aid: item.aid,
                cid: item.cid,
                playNext: true,
              );
            case 'queue':
              await actions.enqueueEntry(
                bvid: item.bvid,
                aid: item.aid,
                cid: item.cid,
              );
            default:
              return;
          }
        },
        itemBuilder: (context) => const [
          PopupMenuItem(value: 'play', child: Text('立即播放')),
          PopupMenuItem(value: 'next', child: Text('下一首播放')),
          PopupMenuItem(value: 'queue', child: Text('加入队列')),
        ],
      ),
    );
  }
}

class _HistoryLoadMoreFooter extends StatelessWidget {
  const _HistoryLoadMoreFooter({
    required this.loading,
    required this.onTap,
    this.errorMessage,
  });

  final bool loading;
  final VoidCallback onTap;
  final String? errorMessage;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppTokens.space4),
      child: Center(
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (errorMessage != null) ...[
                    Text(
                      errorMessage!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: AppTokens.space1),
                  ],
                  TextButton(
                    onPressed: onTap,
                    child: Text(errorMessage == null ? '加载更多' : '重试'),
                  ),
                ],
              ),
      ),
    );
  }
}

String _formatSeconds(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final minutes = safe ~/ 60;
  final secs = (safe % 60).toString().padLeft(2, '0');
  if (minutes >= 60) {
    final hours = minutes ~/ 60;
    final remainder = (minutes % 60).toString().padLeft(2, '0');
    return '$hours:$remainder:$secs';
  }
  return '$minutes:$secs';
}

String _formatPlayedAt(int milliseconds) {
  final time = DateTime.fromMillisecondsSinceEpoch(milliseconds);
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(time.month)}-${two(time.day)} ${two(time.hour)}:${two(time.minute)}';
}

String _formatViewedAt(int seconds) {
  if (seconds <= 0) return '未知时间';
  return _formatPlayedAt(seconds * 1000);
}

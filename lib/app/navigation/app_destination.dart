import 'package:material_ui/material_ui.dart';

/// 侧边栏与移动端底部导航共用的导航目标定义。
///
/// 枚举顺序与 `StatefulShellRoute` 的 branch 顺序保持一致。
enum AppDestination {
  home(
    label: '首页',
    route: '/home',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
    phase: 1,
    summary: '项目概览与各功能模块入口',
    primary: true,
  ),
  search(
    label: '搜索',
    route: '/search',
    icon: Icons.search_outlined,
    selectedIcon: Icons.search_rounded,
    phase: 2,
    summary: '搜索 Bilibili 视频，支持 BV / AV 号解析',
    primary: true,
  ),
  favorites(
    label: '收藏夹',
    route: '/favorites',
    icon: Icons.bookmark_border_rounded,
    selectedIcon: Icons.bookmark_rounded,
    phase: 4,
    summary: '浏览 Bilibili 收藏夹与收藏的视频',
    primary: true,
  ),
  history(
    label: '历史',
    route: '/history',
    icon: Icons.history_rounded,
    selectedIcon: Icons.history_rounded,
    phase: 4,
    summary: 'Bilibili 历史记录与本地最近播放',
    primary: false,
  ),
  playlists(
    label: '歌单',
    route: '/playlists',
    icon: Icons.queue_music_outlined,
    selectedIcon: Icons.queue_music_rounded,
    phase: 4,
    summary: '本地播放列表、稍后再看与队列管理',
    primary: true,
  ),
  downloads(
    label: '下载',
    route: '/downloads',
    icon: Icons.download_outlined,
    selectedIcon: Icons.download_rounded,
    phase: 4,
    summary: '下载任务管理与本地音频播放',
    primary: false,
  ),
  settings(
    label: '设置',
    route: '/settings',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
    phase: 1,
    summary: '主题外观、关于信息与开源许可',
    primary: true,
  );

  const AppDestination({
    required this.label,
    required this.route,
    required this.icon,
    required this.selectedIcon,
    required this.phase,
    required this.summary,
    required this.primary,
  });

  final String label;
  final String route;
  final IconData icon;
  final IconData selectedIcon;

  /// 该模块计划实现的阶段。
  final int phase;
  final String summary;

  /// 是否显示在移动端底部导航栏中，其余模块可从首页入口进入。
  final bool primary;

  static List<AppDestination> get primaryDestinations => values
      .where((destination) => destination.primary)
      .toList(growable: false);
}

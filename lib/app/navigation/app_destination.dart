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
    summary: '快捷入口与使用提示',
    primary: true,
  ),
  search(
    label: '搜索',
    route: '/search',
    icon: Icons.search_outlined,
    selectedIcon: Icons.search_rounded,
    summary: '搜索 Bilibili 视频，支持 BV / AV 号解析',
    primary: true,
  ),
  favorites(
    label: '收藏夹',
    route: '/favorites',
    icon: Icons.bookmark_border_rounded,
    selectedIcon: Icons.bookmark_rounded,
    summary: 'Bilibili 收藏夹（即歌单）',
    primary: true,
  ),
  history(
    label: '历史',
    route: '/history',
    icon: Icons.history_rounded,
    selectedIcon: Icons.history_rounded,
    summary: '最近播放与 Bilibili 观看历史',
    primary: false,
  ),
  downloads(
    label: '下载',
    route: '/downloads',
    icon: Icons.download_outlined,
    selectedIcon: Icons.download_rounded,
    summary: '音频下载任务与本地音乐',
    primary: true,
  ),
  settings(
    label: '设置',
    route: '/settings',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
    summary: '主题外观、关于信息与开源许可',
    primary: true,
  );

  const AppDestination({
    required this.label,
    required this.route,
    required this.icon,
    required this.selectedIcon,
    required this.summary,
    required this.primary,
  });

  final String label;
  final String route;
  final IconData icon;
  final IconData selectedIcon;
  final String summary;

  /// 是否显示在移动端底部导航栏中，其余模块可从首页入口进入。
  final bool primary;

  static List<AppDestination> get primaryDestinations => values
      .where((destination) => destination.primary)
      .toList(growable: false);
}

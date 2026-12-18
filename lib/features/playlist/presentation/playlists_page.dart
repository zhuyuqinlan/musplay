import 'package:material_ui/material_ui.dart';

import '../../../app/navigation/app_destination.dart';
import '../../../core/widgets/module_placeholder_page.dart';

class PlaylistsPage extends StatelessWidget {
  const PlaylistsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ModulePlaceholderPage(
      destination: AppDestination.playlists,
      features: [
        '创建、重命名与删除本地播放列表',
        '添加、移除与批量添加歌曲',
        '浏览稍后再看列表',
        '管理播放队列与循环、随机模式',
      ],
    );
  }
}

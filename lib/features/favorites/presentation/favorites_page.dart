import 'package:material_ui/material_ui.dart';

import '../../../app/navigation/app_destination.dart';
import '../../../core/widgets/module_placeholder_page.dart';

class FavoritesPage extends StatelessWidget {
  const FavoritesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ModulePlaceholderPage(
      destination: AppDestination.favorites,
      features: [
        '读取 Bilibili 用户收藏夹列表',
        '浏览收藏夹内的视频并批量加入播放队列',
        '收藏本地歌曲',
        '登录过期时提示重新登录',
      ],
    );
  }
}

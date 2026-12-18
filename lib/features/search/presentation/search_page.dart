import 'package:material_ui/material_ui.dart';

import '../../../app/navigation/app_destination.dart';
import '../../../core/widgets/module_placeholder_page.dart';

class SearchPage extends StatelessWidget {
  const SearchPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ModulePlaceholderPage(
      destination: AppDestination.search,
      features: [
        '关键词搜索 Bilibili 视频（WBI 签名）',
        '通过 BV 号或 AV 号直接解析视频',
        '展示封面、标题、UP 主与时长',
        '选择音频流并加入播放队列',
      ],
    );
  }
}

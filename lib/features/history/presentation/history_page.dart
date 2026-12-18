import 'package:material_ui/material_ui.dart';

import '../../../app/navigation/app_destination.dart';
import '../../../core/widgets/module_placeholder_page.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ModulePlaceholderPage(
      destination: AppDestination.history,
      features: [
        '同步 Bilibili 历史播放记录',
        '记录本地最近播放',
        '从历史记录继续播放',
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../../../app/navigation/app_destination.dart';
import '../../../core/widgets/module_placeholder_page.dart';

class DownloadsPage extends StatelessWidget {
  const DownloadsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ModulePlaceholderPage(
      destination: AppDestination.downloads,
      features: [
        '下载合法可访问的音频资源',
        '任务管理、进度展示、暂停与继续',
        '本地音频管理与离线播放',
      ],
    );
  }
}

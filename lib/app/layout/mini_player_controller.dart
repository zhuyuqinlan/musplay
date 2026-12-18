import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../platform/desktop/desktop_integration.dart';

/// Mini Player 是否启用（桌面端小窗口模式）。
class MiniPlayerController extends Notifier<bool> {
  @override
  bool build() => false;

  void toggle() {
    final next = !state;
    state = next;
    unawaited(DesktopIntegration.instance.setMiniPlayer(next));
  }

  void setEnabled(bool enabled) {
    if (state == enabled) return;
    state = enabled;
    unawaited(DesktopIntegration.instance.setMiniPlayer(enabled));
  }
}

final miniPlayerEnabledProvider =
    NotifierProvider<MiniPlayerController, bool>(MiniPlayerController.new);

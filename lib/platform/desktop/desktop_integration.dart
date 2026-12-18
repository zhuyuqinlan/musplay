import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:window_manager/window_manager.dart';

import '../../features/player/application/playback_coordinator.dart';
import '../../features/player/domain/player_state.dart';
import 'desktop_notifier.dart';

/// 桌面平台集成：窗口尺寸记忆、系统托盘、关闭到托盘、桌面通知与 Mini Player。
///
/// 仅在 Linux / Windows 的 `main()` 中初始化；测试与移动端不会触发平台插件。
class DesktopIntegration {
  DesktopIntegration._();

  static final DesktopIntegration instance = DesktopIntegration._();

  static const _kTrayIconAsset = 'assets/icons/tray_icon.png';
  static const _kMinimumSize = Size(960, 640);
  static const _kMiniSize = Size(420, 200);
  static const _kMiniMinimumSize = Size(360, 180);

  bool _initialized = false;
  bool _mini = false;
  bool _quitting = false;
  SharedPreferences? _preferences;
  PlaybackCoordinator? _coordinator;
  Window? _window;
  TrayIcon? _trayIcon;
  Menu? _menu;
  final List<MenuItem> _menuItems = [];
  Rect? _miniRestoreBounds;
  StreamSubscription<PlayerState>? _playerSubscription;
  Timer? _saveBoundsTimer;
  String? _lastNotifiedItemId;

  Future<void> initialize({
    required SharedPreferences preferences,
    required PlaybackCoordinator coordinator,
  }) async {
    if (_initialized) return;
    if (!Platform.isLinux && !Platform.isWindows) return;
    _initialized = true;
    _preferences = preferences;
    _coordinator = coordinator;

    // 等待 Flutter 首帧与插件注册完成，再访问原生窗口 / 托盘。
    await Future<void>.delayed(const Duration(milliseconds: 80));
    _window = _resolveWindow();
    _setupWindow();
    _setupTray();
    _playerSubscription = coordinator.stateStream.listen(_onPlayerState);
  }

  Window? _resolveWindow() {
    final current = WindowManager.instance.getCurrent();
    if (current != null) return current;
    final all = WindowManager.instance.getAll();
    return all.isEmpty ? null : all.first;
  }

  void _setupWindow() {
    final window = _window;
    if (window == null) return;
    try {
      window.title = 'Musplay';
      window.minimumSize = _kMinimumSize.toNative();
      _restoreBounds();
      window.addListener(_onWindowEvent);
    } catch (_) {
      // 桌面窗口能力不可用时忽略
    }
  }

  void _restoreBounds() {
    final window = _window;
    final prefs = _preferences;
    if (window == null || prefs == null) return;
    final width = prefs.getDouble('window.width');
    final height = prefs.getDouble('window.height');
    final x = prefs.getDouble('window.x');
    final y = prefs.getDouble('window.y');
    if (width == null || height == null) return;
    if (width < _kMinimumSize.width || height < _kMinimumSize.height) return;
    final rect = Rect.fromLTWH(x ?? 0, y ?? 0, width, height);
    try {
      window.bounds = rect.toNative();
    } catch (_) {
      // 窗口尺寸恢复失败时保持默认尺寸
    }
  }

  void _onWindowEvent(WindowEvent event) {
    if (event is WindowCloseRequestedEvent) {
      if (!_quitting && (_preferences?.getBool('settings.close_to_tray') ?? true)) {
        event.request.cancel();
        _window?.hide();
      }
      return;
    }
    if (event is WindowMovedEvent || event is WindowResizedEvent) {
      if (_mini) return;
      _scheduleSaveBounds();
    }
  }

  void _scheduleSaveBounds() {
    _saveBoundsTimer?.cancel();
    _saveBoundsTimer = Timer(const Duration(milliseconds: 400), _saveBounds);
  }

  void _saveBounds() {
    final window = _window;
    final prefs = _preferences;
    if (window == null || prefs == null || _mini) return;
    try {
      final rect = window.bounds.toRect();
      if (rect.width < _kMinimumSize.width ||
          rect.height < _kMinimumSize.height) {
        return;
      }
      unawaited(prefs.setDouble('window.width', rect.width));
      unawaited(prefs.setDouble('window.height', rect.height));
      unawaited(prefs.setDouble('window.x', rect.left));
      unawaited(prefs.setDouble('window.y', rect.top));
    } catch (_) {
      // 忽略窗口尺寸保存失败
    }
  }

  void _setupTray() {
    try {
      final tray = TrayIcon.create();
      if (tray == null) return;
      _trayIcon = tray;
      final icon = ImageAsset.fromAsset(_kTrayIconAsset);
      if (icon != null) tray.icon = icon;
      tray.setTooltip('Musplay');
      tray.setVisible(true);

      final menu = Menu.create();
      if (menu != null) {
        _menu = menu;
        _addMenuItem(menu, '显示 / 隐藏窗口', _toggleWindow);
        menu.addSeparator();
        _addMenuItem(menu, '播放 / 暂停', () => _coordinator?.togglePlayPause());
        _addMenuItem(menu, '上一首', () => _coordinator?.previous());
        _addMenuItem(menu, '下一首', () => _coordinator?.next());
        menu.addSeparator();
        _addMenuItem(menu, '退出 Musplay', _quit);
        tray.setContextMenu(menu);
        tray.setContextMenuTrigger(ContextMenuTrigger.rightClicked);
      }

      tray.addListener((event) {
        if (event is TrayIconClickedEvent ||
            event is TrayIconDoubleClickedEvent) {
          showWindow();
        }
      });
    } catch (_) {
      // 托盘不可用（例如没有 StatusNotifierItem 面板）时静默降级
    }
  }

  void _addMenuItem(Menu menu, String label, void Function() onTap) {
    final item = MenuItem.createWithLabelAndType(label, MenuItemType.normal);
    if (item == null) return;
    _menuItems.add(item);
    item.addListener((event) {
      if (event is MenuItemClickedEvent) onTap();
    });
    menu.addItem(item);
  }

  void _onPlayerState(PlayerState state) {
    final item = state.currentItem;
    if (item == null || item.id == _lastNotifiedItemId) return;
    _lastNotifiedItemId = item.id;
    try {
      _trayIcon?.setTooltip('Musplay · ${item.title}');
    } catch (_) {}
    if (_preferences?.getBool('settings.desktop_notifications') ?? true) {
      final author = item.author.isEmpty ? '未知 UP 主' : item.author;
      unawaited(
        DesktopNotifier.show(
          title: '正在播放 · ${item.title}',
          body: '$author · ${item.qualityLabel}',
        ),
      );
    }
  }

  void showWindow() {
    final window = _window;
    if (window == null) return;
    try {
      if (window.isMinimized) window.restore();
      window.show();
      window.focus();
    } catch (_) {}
  }

  void _toggleWindow() {
    final window = _window;
    if (window == null) return;
    try {
      if (window.isVisible && !window.isMinimized) {
        window.hide();
      } else {
        showWindow();
      }
    } catch (_) {
      showWindow();
    }
  }

  void _quit() {
    _quitting = true;
    _saveBoundsTimer?.cancel();
    _saveBounds();
    try {
      _trayIcon?.dispose();
      _menu?.dispose();
      for (final item in _menuItems) {
        item.dispose();
      }
    } catch (_) {}
    final closed = _window?.close() ?? false;
    if (!closed) exit(0);
  }

  /// 进入 / 退出 Mini Player 窗口模式。
  Future<void> setMiniPlayer(bool enabled) async {
    if (!_initialized || _mini == enabled) return;
    final window = _window;
    if (window == null) return;
    _mini = enabled;
    try {
      if (enabled) {
        _saveBoundsTimer?.cancel();
        _miniRestoreBounds = window.bounds.toRect();
        window.minimumSize = _kMiniMinimumSize.toNative();
        final position = window.position.toOffset();
        window.bounds =
            Rect.fromLTWH(position.dx, position.dy, _kMiniSize.width, _kMiniSize.height)
                .toNative();
        window.isAlwaysOnTop = true;
        window.show();
        window.focus();
      } else {
        window.isAlwaysOnTop = false;
        window.minimumSize = _kMinimumSize.toNative();
        final restore = _miniRestoreBounds;
        if (restore != null) {
          window.bounds = restore.toNative();
          _miniRestoreBounds = null;
        }
        window.show();
        window.focus();
        _scheduleSaveBounds();
      }
    } catch (_) {
      // 窗口模式切换失败时不影响应用内状态
    }
  }

  Future<void> dispose() async {
    _saveBoundsTimer?.cancel();
    await _playerSubscription?.cancel();
    _saveBounds();
  }
}

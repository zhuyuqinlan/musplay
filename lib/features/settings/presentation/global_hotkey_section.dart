import 'dart:io' show Platform;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/app_tokens.dart';
import '../../../platform/desktop/global_hotkey.dart';
import '../application/global_hotkeys_controller.dart';

/// 设置页「桌面」分组中的全局快捷键配置卡片。
class GlobalHotkeySection extends ConsumerWidget {
  const GlobalHotkeySection({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final state = ref.watch(globalHotkeysControllerProvider);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.space5,
              AppTokens.space5,
              AppTokens.space5,
              AppTokens.space3,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '全局快捷键',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: AppTokens.space1),
                Text(
                  '在 Musplay 未聚焦或其他应用位于前台时控制播放；三项初始均未设置，按需添加。',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          for (final action in GlobalHotkeyAction.values) ...[
            const Divider(height: 1, indent: 20, endIndent: 20),
            _GlobalHotkeyRow(action: action, state: state),
          ],
          const Divider(height: 1, indent: 20, endIndent: 20),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppTokens.space5,
              AppTokens.space3,
              AppTokens.space5,
              AppTokens.space5,
            ),
            child: Text(
              _platformNote(),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                height: 1.45,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _platformNote() {
    if (Platform.isLinux) {
      return 'Linux X11 桌面使用 X11 全局抓键；Wayland 桌面通过 XDG GlobalShortcuts Portal 注册'
          '（KDE Plasma、GNOME 48+、Hyprland 等支持，首次设置时桌面可能弹出确认窗口，'
          '最终按键由桌面环境管理）。Sway / Niri 等不提供该 Portal 的环境暂不支持全局快捷键。';
    }
    if (Platform.isWindows) {
      return 'Windows 使用系统全局热键，Musplay 在后台或未聚焦时同样生效。';
    }
    return '全局快捷键仅在桌面端生效。';
  }
}

class _GlobalHotkeyRow extends ConsumerWidget {
  const _GlobalHotkeyRow({required this.action, required this.state});

  final GlobalHotkeyAction action;
  final GlobalHotkeysState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final chord = state.chords[action];
    final status = state.statusOf(action);
    final message = state.messageOf(action);
    final busy = status == GlobalHotkeyStatus.registering;
    final isError =
        status == GlobalHotkeyStatus.failed ||
        (status == GlobalHotkeyStatus.unset && message != null);
    final statusText = switch (status) {
      GlobalHotkeyStatus.registering => '等待桌面环境确认…',
      GlobalHotkeyStatus.active => '已生效',
      GlobalHotkeyStatus.inactive => '将在应用启动时自动注册',
      GlobalHotkeyStatus.failed => message ?? '注册失败',
      GlobalHotkeyStatus.unset => message ?? action.description,
    };

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      leading: Icon(_iconFor(action)),
      title: Text(action.label),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 2),
          Text(
            chord?.label ?? '未设置',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: isError ? theme.colorScheme.error : null,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            statusText,
            style: theme.textTheme.bodySmall?.copyWith(
              color: isError
                  ? theme.colorScheme.error
                  : theme.colorScheme.onSurfaceVariant,
              height: 1.35,
            ),
          ),
        ],
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (busy)
            const Padding(
              padding: EdgeInsets.only(right: AppTokens.space2),
              child: SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            ),
          if (chord != null)
            IconButton(
              tooltip: '清除快捷键',
              onPressed: busy
                  ? null
                  : () => ref
                        .read(globalHotkeysControllerProvider.notifier)
                        .clearChord(action),
              icon: const Icon(Icons.close_rounded, size: 20),
            ),
          TextButton(
            onPressed: busy
                ? null
                : () => _openRecorder(context, ref),
            child: Text(chord == null ? '设置' : '更改'),
          ),
        ],
      ),
    );
  }

  IconData _iconFor(GlobalHotkeyAction action) {
    return switch (action) {
      GlobalHotkeyAction.togglePlayPause => Icons.play_circle_outline_rounded,
      GlobalHotkeyAction.previous => Icons.skip_previous_rounded,
      GlobalHotkeyAction.next => Icons.skip_next_rounded,
    };
  }

  Future<void> _openRecorder(BuildContext context, WidgetRef ref) {
    final controller = ref.read(globalHotkeysControllerProvider.notifier);
    return showDialog<void>(
      context: context,
      builder: (_) => GlobalHotkeyRecorderDialog(
        action: action,
        onSubmit: (chord) => controller.setChord(action, chord),
      ),
    );
  }
}

/// 录制全局快捷键的弹窗：按下组合键后立即提交注册。
class GlobalHotkeyRecorderDialog extends StatefulWidget {
  const GlobalHotkeyRecorderDialog({
    super.key,
    required this.action,
    required this.onSubmit,
  });

  final GlobalHotkeyAction action;

  /// 返回 null 表示注册成功，否则返回可读错误并停留在弹窗中重新录制。
  final Future<String?> Function(GlobalHotkeyChord chord) onSubmit;

  @override
  State<GlobalHotkeyRecorderDialog> createState() =>
      _GlobalHotkeyRecorderDialogState();
}

class _GlobalHotkeyRecorderDialogState
    extends State<GlobalHotkeyRecorderDialog> {
  final FocusNode _focusNode = FocusNode(debugLabel: 'global-hotkey-recorder');
  bool _submitting = false;
  String? _error;
  GlobalHotkeyChord? _recordedChord;
  Set<GlobalHotkeyModifier> _pressedModifiers = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  Set<GlobalHotkeyModifier> _readModifiers() {
    final keyboard = HardwareKeyboard.instance;
    return {
      if (keyboard.isControlPressed) GlobalHotkeyModifier.control,
      if (keyboard.isAltPressed) GlobalHotkeyModifier.alt,
      if (keyboard.isShiftPressed) GlobalHotkeyModifier.shift,
      if (keyboard.isMetaPressed) GlobalHotkeyModifier.meta,
    };
  }

  Set<GlobalHotkeyModifier> _modifiersIncludingEvent(
    KeyEvent event,
    Set<GlobalHotkeyModifier> modifiers,
  ) {
    final physical = event.physicalKey;
    if (event is! KeyDownEvent) return modifiers;
    if (physical == PhysicalKeyboardKey.controlLeft ||
        physical == PhysicalKeyboardKey.controlRight) {
      modifiers.add(GlobalHotkeyModifier.control);
    } else if (physical == PhysicalKeyboardKey.altLeft ||
        physical == PhysicalKeyboardKey.altRight) {
      modifiers.add(GlobalHotkeyModifier.alt);
    } else if (physical == PhysicalKeyboardKey.shiftLeft ||
        physical == PhysicalKeyboardKey.shiftRight) {
      modifiers.add(GlobalHotkeyModifier.shift);
    } else if (physical == PhysicalKeyboardKey.metaLeft ||
        physical == PhysicalKeyboardKey.metaRight) {
      modifiers.add(GlobalHotkeyModifier.meta);
    }
    return modifiers;
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) {
      if (!_submitting) {
        setState(() {
          _pressedModifiers = _readModifiers();
        });
      }
      return KeyEventResult.handled;
    }
    if (event is! KeyDownEvent || _submitting) return KeyEventResult.handled;

    final physical = event.physicalKey;
    final modifiers = _modifiersIncludingEvent(event, _readModifiers());
    if (isModifierPhysicalKey(physical)) {
      setState(() {
        _pressedModifiers = modifiers;
        _error = null;
      });
      return KeyEventResult.handled;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape && modifiers.isEmpty) {
      Navigator.of(context).pop();
      return KeyEventResult.handled;
    }

    final chord = GlobalHotkeyChord(
      physicalKey: physical,
      modifiers: modifiers,
    );
    if (!chord.isValid) {
      setState(() {
        _pressedModifiers = modifiers;
        _error = '请按住 Ctrl / Alt / Shift / Super 之一，或使用 F1–F24 / 媒体键。';
      });
      return KeyEventResult.handled;
    }
    _submit(chord);
    return KeyEventResult.handled;
  }

  Future<void> _submit(GlobalHotkeyChord chord) async {
    setState(() {
      _submitting = true;
      _error = null;
      _recordedChord = chord;
    });
    final error = await widget.onSubmit(chord);
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _submitting = false;
      _error = error;
      _recordedChord = null;
      _pressedModifiers = _readModifiers();
    });
    _focusNode.requestFocus();
  }

  String _previewText() {
    final recorded = _recordedChord;
    if (recorded != null) return recorded.label;
    if (_pressedModifiers.isEmpty) return '请按下组合键…';
    return '${formatGlobalHotkeyModifiers(_pressedModifiers)} + …';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Focus(
      focusNode: _focusNode,
      autofocus: true,
      onKeyEvent: _onKeyEvent,
      child: AlertDialog(
        title: Text('设置全局快捷键 · ${widget.action.label}'),
        content: SizedBox(
          width: 360,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '按下组合键录制快捷键；按 Esc 取消。最终生效的组合键以桌面环境为准。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
              const SizedBox(height: AppTokens.space4),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTokens.space4,
                  vertical: AppTokens.space5,
                ),
                decoration: BoxDecoration(
                  color: theme.colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(AppTokens.radiusMd),
                  border: Border.all(color: theme.colorScheme.outlineVariant),
                ),
                child: Center(
                  child: _submitting
                      ? Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: AppTokens.space3),
                            Flexible(
                              child: Text(
                                '${_recordedChord?.label ?? ''} · 正在注册快捷键…',
                                style: theme.textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        )
                      : Text(
                          _previewText(),
                          textAlign: TextAlign.center,
                          style: theme.textTheme.titleMedium,
                        ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: AppTokens.space3),
                Text(
                  _error!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.error,
                    height: 1.4,
                  ),
                ),
              ],
              const SizedBox(height: AppTokens.space3),
              Text(
                '建议同时按住 Ctrl / Alt / Shift / Super，并避免与内置快捷键（Ctrl+Space、Ctrl+←/→）或其他程序冲突。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _submitting
                ? null
                : () => Navigator.of(context).pop(),
            child: const Text('取消'),
          ),
        ],
      ),
    );
  }
}

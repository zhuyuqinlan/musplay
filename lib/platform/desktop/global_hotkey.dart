import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// 全局桌面快捷键对应的控制动作。
///
/// 仅提供上一首、下一首与播放 / 暂停三个动作，初始均未绑定。
enum GlobalHotkeyAction {
  togglePlayPause('toggle_play_pause', '播放 / 暂停', '播放或暂停当前歌曲'),
  previous('previous', '上一首', '播放队列中的上一首歌曲'),
  next('next', '下一首', '播放队列中的下一首歌曲');

  const GlobalHotkeyAction(this.id, this.label, this.description);

  final String id;
  final String label;
  final String description;

  static GlobalHotkeyAction? fromId(String id) {
    for (final action in values) {
      if (action.id == id) return action;
    }
    return null;
  }
}

/// 全局快捷键允许使用的修饰键。
enum GlobalHotkeyModifier {
  control('Ctrl'),
  alt('Alt'),
  shift('Shift'),
  meta('Super');

  const GlobalHotkeyModifier(this._label);

  final String _label;

  String get label {
    if (this == GlobalHotkeyModifier.meta &&
        defaultTargetPlatform == TargetPlatform.windows) {
      return 'Win';
    }
    return _label;
  }
}

const List<GlobalHotkeyModifier> _modifierOrder = [
  GlobalHotkeyModifier.control,
  GlobalHotkeyModifier.alt,
  GlobalHotkeyModifier.shift,
  GlobalHotkeyModifier.meta,
];

final Set<PhysicalKeyboardKey> _modifierKeys = {
  PhysicalKeyboardKey.controlLeft,
  PhysicalKeyboardKey.controlRight,
  PhysicalKeyboardKey.shiftLeft,
  PhysicalKeyboardKey.shiftRight,
  PhysicalKeyboardKey.altLeft,
  PhysicalKeyboardKey.altRight,
  PhysicalKeyboardKey.metaLeft,
  PhysicalKeyboardKey.metaRight,
  PhysicalKeyboardKey.capsLock,
  PhysicalKeyboardKey.fn,
};

final Set<PhysicalKeyboardKey> _standaloneKeys = {
  PhysicalKeyboardKey.mediaPlayPause,
  PhysicalKeyboardKey.mediaStop,
  PhysicalKeyboardKey.mediaTrackNext,
  PhysicalKeyboardKey.mediaTrackPrevious,
};

final Map<PhysicalKeyboardKey, String> _specialKeyLabels = {
  PhysicalKeyboardKey.space: 'Space',
  PhysicalKeyboardKey.enter: 'Enter',
  PhysicalKeyboardKey.escape: 'Esc',
  PhysicalKeyboardKey.backspace: 'Backspace',
  PhysicalKeyboardKey.tab: 'Tab',
  PhysicalKeyboardKey.delete: 'Delete',
  PhysicalKeyboardKey.insert: 'Insert',
  PhysicalKeyboardKey.home: 'Home',
  PhysicalKeyboardKey.end: 'End',
  PhysicalKeyboardKey.pageUp: 'PageUp',
  PhysicalKeyboardKey.pageDown: 'PageDown',
  PhysicalKeyboardKey.arrowUp: '↑',
  PhysicalKeyboardKey.arrowDown: '↓',
  PhysicalKeyboardKey.arrowLeft: '←',
  PhysicalKeyboardKey.arrowRight: '→',
  PhysicalKeyboardKey.minus: '-',
  PhysicalKeyboardKey.equal: '=',
  PhysicalKeyboardKey.bracketLeft: '[',
  PhysicalKeyboardKey.bracketRight: ']',
  PhysicalKeyboardKey.backslash: '\\',
  PhysicalKeyboardKey.semicolon: ';',
  PhysicalKeyboardKey.quote: "'",
  PhysicalKeyboardKey.backquote: '`',
  PhysicalKeyboardKey.comma: ',',
  PhysicalKeyboardKey.period: '.',
  PhysicalKeyboardKey.slash: '/',
  PhysicalKeyboardKey.printScreen: 'PrintScreen',
  PhysicalKeyboardKey.scrollLock: 'ScrollLock',
  PhysicalKeyboardKey.pause: 'Pause',
  PhysicalKeyboardKey.numLock: 'NumLock',
  PhysicalKeyboardKey.numpad0: 'Num 0',
  PhysicalKeyboardKey.numpad1: 'Num 1',
  PhysicalKeyboardKey.numpad2: 'Num 2',
  PhysicalKeyboardKey.numpad3: 'Num 3',
  PhysicalKeyboardKey.numpad4: 'Num 4',
  PhysicalKeyboardKey.numpad5: 'Num 5',
  PhysicalKeyboardKey.numpad6: 'Num 6',
  PhysicalKeyboardKey.numpad7: 'Num 7',
  PhysicalKeyboardKey.numpad8: 'Num 8',
  PhysicalKeyboardKey.numpad9: 'Num 9',
  PhysicalKeyboardKey.numpadEnter: 'Num Enter',
  PhysicalKeyboardKey.numpadDecimal: 'Num .',
  PhysicalKeyboardKey.numpadDivide: 'Num /',
  PhysicalKeyboardKey.numpadMultiply: 'Num *',
  PhysicalKeyboardKey.numpadSubtract: 'Num -',
  PhysicalKeyboardKey.numpadAdd: 'Num +',
  PhysicalKeyboardKey.mediaPlayPause: '播放 / 暂停键',
  PhysicalKeyboardKey.mediaStop: '停止键',
  PhysicalKeyboardKey.mediaTrackNext: '下一曲键',
  PhysicalKeyboardKey.mediaTrackPrevious: '上一曲键',
};

bool isModifierPhysicalKey(PhysicalKeyboardKey key) =>
    _modifierKeys.contains(key);

/// 功能键（F1–F24）与媒体键可以不带修饰键单独注册。
bool isStandaloneGlobalHotkeyKey(PhysicalKeyboardKey key) {
  if (_standaloneKeys.contains(key)) return true;
  final usage = key.usbHidUsage;
  return (usage >= 0x0007003a && usage <= 0x00070045) ||
      (usage >= 0x00070068 && usage <= 0x00070073);
}

/// 按键在界面中的可读名称。
String globalHotkeyKeyLabel(PhysicalKeyboardKey key) {
  final special = _specialKeyLabels[key];
  if (special != null) return special;
  final usage = key.usbHidUsage;
  if (usage >= 0x00070004 && usage <= 0x0007001d) {
    return String.fromCharCode(0x41 + usage - 0x00070004);
  }
  if (usage >= 0x0007001e && usage <= 0x00070026) {
    return String.fromCharCode(0x31 + usage - 0x0007001e);
  }
  if (usage == 0x00070027) return '0';
  if (usage >= 0x0007003a && usage <= 0x00070045) {
    return 'F${usage - 0x00070039}';
  }
  if (usage >= 0x00070068 && usage <= 0x00070073) {
    return 'F${usage - 0x00070055}';
  }
  return '按键 0x${usage.toRadixString(16).padLeft(6, '0')}';
}

/// 按固定顺序排列修饰键，保证快捷键比较与展示稳定。
List<GlobalHotkeyModifier> sortedGlobalHotkeyModifiers(
  Set<GlobalHotkeyModifier> modifiers,
) => [
  for (final modifier in _modifierOrder)
    if (modifiers.contains(modifier)) modifier,
];

String formatGlobalHotkeyModifiers(Set<GlobalHotkeyModifier> modifiers) =>
    sortedGlobalHotkeyModifiers(
      modifiers,
    ).map((modifier) => modifier.label).join(' + ');

/// 用户配置的全局快捷键组合。
class GlobalHotkeyChord {
  GlobalHotkeyChord({
    required this.physicalKey,
    required Set<GlobalHotkeyModifier> modifiers,
  }) : modifiers = Set.unmodifiable(modifiers);

  final PhysicalKeyboardKey physicalKey;
  final Set<GlobalHotkeyModifier> modifiers;

  /// 是否可用于注册：至少包含一个修饰键，或为功能键 / 媒体键。
  bool get isValid =>
      !isModifierPhysicalKey(physicalKey) &&
      (modifiers.isNotEmpty || isStandaloneGlobalHotkeyKey(physicalKey));

  /// 用于冲突检测与持久化的稳定标识。
  String get canonicalKey {
    final modifierKeys = sortedGlobalHotkeyModifiers(
      modifiers,
    ).map((modifier) => modifier.name).join('+');
    return '$modifierKeys|${physicalKey.usbHidUsage}';
  }

  String get label {
    final parts = [
      for (final modifier in sortedGlobalHotkeyModifiers(modifiers))
        modifier.label,
      globalHotkeyKeyLabel(physicalKey),
    ];
    return parts.join(' + ');
  }

  Map<String, Object?> toJson() => {
    'key': physicalKey.usbHidUsage,
    'modifiers': [
      for (final modifier in sortedGlobalHotkeyModifiers(modifiers))
        modifier.name,
    ],
  };

  static GlobalHotkeyChord? fromJson(Object? json) {
    if (json is! Map) return null;
    final rawKey = json['key'];
    final usage = rawKey is int ? rawKey : int.tryParse('$rawKey');
    if (usage == null) return null;
    final physicalKey = PhysicalKeyboardKey.findKeyByCode(usage);
    if (physicalKey == null) return null;
    final modifiers = <GlobalHotkeyModifier>{};
    final rawModifiers = json['modifiers'];
    if (rawModifiers is List) {
      for (final raw in rawModifiers) {
        for (final modifier in GlobalHotkeyModifier.values) {
          if (modifier.name == raw) {
            modifiers.add(modifier);
            break;
          }
        }
      }
    }
    final chord = GlobalHotkeyChord(
      physicalKey: physicalKey,
      modifiers: modifiers,
    );
    return chord.isValid ? chord : null;
  }

  @override
  bool operator ==(Object other) =>
      other is GlobalHotkeyChord &&
      other.physicalKey == physicalKey &&
      other.modifiers.length == modifiers.length &&
      other.modifiers.containsAll(modifiers);

  @override
  int get hashCode => Object.hash(
    physicalKey,
    Object.hashAll(sortedGlobalHotkeyModifiers(modifiers)),
  );

  @override
  String toString() => label;
}

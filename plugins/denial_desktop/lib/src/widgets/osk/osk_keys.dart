import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/localization.dart';

/// Shift: off, on for the next letter, or locked on.
enum OskShift { off, once, locked }

enum OskLayer { letters, numbers, symbols }

enum OskControl {
  shift,
  symbols,
  extraSymbols,
  letters,
  space,
  backspace,
  enter,
  escape,
  tab,
  ctrl,
  alt,
  superKey,
  deleteKey,
  homeKey,
  endKey,
  pageUpKey,
  pageDownKey,
  functionKey,
  arrowUp,
  arrowDown,
  arrowLeft,
  arrowRight,
  language,

  /// The split keyboard's cluster: the next preset, or a list of them.
  clusterSwitch,
  cut,
  copy,
  paste,
  undo,
  redo,
  selectAll,
}

class OskRowData {
  const OskRowData(
    this.keys, {
    this.sideInset = 0,
    this.sideKeys = 0,
    this.columns = 0,
  });

  final List<OskKeySpec> keys;
  final double sideInset;

  /// With [columns], the row is as wide as that many letters, and leaves
  /// [sideKeys] letters of space at each side: its keys line up with a
  /// longer row's.
  final double sideKeys;
  final int columns;
}

@immutable
class OskKeySpec {
  const OskKeySpec.text(
    this.value, {
    this.flex = 10,
    this.capital,
    this.copy = 0,
  }) : control = null,
       icon = null;

  const OskKeySpec.control(
    this.control, {
    this.icon,
    this.flex = 14,
    this.copy = 0,
  }) : value = null,
       capital = null;

  const OskKeySpec.functionKey(this.value)
    : control = OskControl.functionKey,
      icon = null,
      flex = 10,
      capital = null,
      copy = 0;

  final String? value;
  final OskControl? control;
  final IconData? icon;
  final int flex;

  /// The capital where it is not the letter's `toUpperCase`.
  final String? capital;

  /// Tells apart two keys that act alike on screen at once, such as a
  /// split keyboard's two space bars, or a digit in the rows and in the
  /// cluster's number pad: each lights and pops up on its own.
  final int copy;

  /// A letter of a script with capitals.
  bool get isLetter {
    final text = value;
    return text != null &&
        text.length == 1 &&
        text.toUpperCase() != text.toLowerCase();
  }

  bool get showsPopup => control == null;

  /// Acts as the finger lands and again and again while it stays.
  bool get repeats => switch (control) {
    OskControl.backspace ||
    OskControl.deleteKey ||
    OskControl.arrowUp ||
    OskControl.arrowDown ||
    OskControl.arrowLeft ||
    OskControl.arrowRight => true,
    _ => false,
  };

  /// One of the shortcut keys, smaller than the letters.
  bool get isShortcut => switch (control) {
    OskControl.escape ||
    OskControl.tab ||
    OskControl.ctrl ||
    OskControl.alt ||
    OskControl.superKey ||
    OskControl.deleteKey ||
    OskControl.homeKey ||
    OskControl.endKey ||
    OskControl.pageUpKey ||
    OskControl.pageDownKey ||
    OskControl.functionKey ||
    OskControl.arrowUp ||
    OskControl.arrowDown ||
    OskControl.arrowLeft ||
    OskControl.arrowRight ||
    OskControl.cut ||
    OskControl.copy ||
    OskControl.paste ||
    OskControl.undo ||
    OskControl.redo ||
    OskControl.selectAll => true,
    _ => false,
  };

  /// Types when the next finger lands, without waiting for its own lift.
  bool get rollsOver => control == null || control == OskControl.space;

  String outputText({required bool capital}) {
    final text = value ?? '';
    return capital && isLetter ? this.capital ?? text.toUpperCase() : text;
  }

  String labelText({
    required bool capital,
    required bool ctrlArmed,
    required AppLocalizations l10n,
  }) {
    if (control == OskControl.symbols && ctrlArmed) {
      return l10n.oskControlKey;
    }
    if (control == OskControl.symbols) {
      return l10n.oskNumbersAndSymbolsKey;
    }
    if (control == OskControl.extraSymbols) {
      return l10n.oskMoreSymbolsKey;
    }
    if (control == OskControl.letters) {
      return l10n.oskLettersKey;
    }
    switch (control) {
      case OskControl.escape:
        return l10n.oskEscapeKey;
      case OskControl.tab:
        return l10n.oskTabKey;
      case OskControl.ctrl:
        return l10n.oskControlKey;
      case OskControl.alt:
        return l10n.oskAltKey;
      case OskControl.superKey:
        return 'SUPER';
      case OskControl.deleteKey:
        return 'DEL';
      case OskControl.homeKey:
        return 'HOME';
      case OskControl.endKey:
        return 'END';
      case OskControl.pageUpKey:
        return 'PGUP';
      case OskControl.pageDownKey:
        return 'PGDN';
      case OskControl.functionKey:
        return value ?? '';
      case OskControl.cut:
        return 'CUT';
      case OskControl.copy:
        return 'COPY';
      case OskControl.paste:
        return 'PASTE';
      case OskControl.undo:
        return 'UNDO';
      case OskControl.redo:
        return 'REDO';
      case OskControl.selectAll:
        return 'ALL';
      case OskControl.clusterSwitch:
        return '';
      default:
        break;
    }
    return outputText(capital: capital);
  }

  String semanticLabel({
    required OskShift shift,
    required AppLocalizations l10n,
  }) {
    return switch (control) {
      OskControl.shift =>
        shift == OskShift.locked ? l10n.oskCapsLock : l10n.oskShift,
      OskControl.symbols => l10n.oskNumbersAndSymbols,
      OskControl.extraSymbols => l10n.oskMoreSymbols,
      OskControl.letters => l10n.oskLetters,
      OskControl.space => l10n.oskSpace,
      OskControl.backspace => l10n.oskBackspace,
      OskControl.enter => l10n.oskEnter,
      OskControl.escape => l10n.oskEscape,
      OskControl.tab => l10n.oskTab,
      OskControl.ctrl => l10n.oskControl,
      OskControl.alt => l10n.oskAlt,
      OskControl.superKey => 'Super',
      OskControl.deleteKey => 'Delete',
      OskControl.homeKey => 'Home',
      OskControl.endKey => 'End',
      OskControl.pageUpKey => 'Page Up',
      OskControl.pageDownKey => 'Page Down',
      OskControl.functionKey => value ?? '',
      OskControl.arrowUp => l10n.oskArrowUp,
      OskControl.arrowDown => l10n.oskArrowDown,
      OskControl.arrowLeft => l10n.oskArrowLeft,
      OskControl.arrowRight => l10n.oskArrowRight,
      OskControl.language => l10n.settingsShortcutActionNextKeyboardLayout,
      OskControl.clusterSwitch => 'Cluster',
      OskControl.cut => 'Cut',
      OskControl.copy => 'Copy',
      OskControl.paste => 'Paste',
      OskControl.undo => 'Undo',
      OskControl.redo => 'Redo',
      OskControl.selectAll => 'Select all',
      null => labelText(
        capital: shift != OskShift.off,
        ctrlArmed: false,
        l10n: l10n,
      ),
    };
  }

  String? namedKey({required bool capital}) {
    final control = this.control;
    if (control != null) {
      return switch (control) {
        OskControl.space => 'space',
        OskControl.backspace => 'BackSpace',
        OskControl.enter => 'Return',
        OskControl.escape => 'Escape',
        OskControl.tab => 'Tab',
        OskControl.deleteKey => 'Delete',
        OskControl.homeKey => 'Home',
        OskControl.endKey => 'End',
        OskControl.pageUpKey => 'PageUp',
        OskControl.pageDownKey => 'PageDown',
        OskControl.functionKey => value,
        OskControl.arrowUp => 'Up',
        OskControl.arrowDown => 'Down',
        OskControl.arrowLeft => 'Left',
        OskControl.arrowRight => 'Right',
        _ => null,
      };
    }

    final text = value;
    if (text == null || text.isEmpty) {
      return null;
    }
    if (isLetter) {
      // A capital is the letter with Shift.
      return outputText(capital: capital);
    }
    return switch (text) {
      ',' => 'comma',
      '.' => 'period',
      '/' => 'slash',
      r'\' => 'backslash',
      '-' => 'minus',
      '=' => 'equal',
      "'" => 'apostrophe',
      ';' => 'semicolon',
      ':' => 'colon',
      '[' => 'bracketleft',
      ']' => 'bracketright',
      _ => capital ? outputText(capital: true) : text,
    };
  }

  bool isSelected({
    required OskShift shift,
    required bool ctrlArmed,
    required bool altArmed,
    required bool superHeld,
    required bool ctrlOnSymbols,
  }) {
    return switch (control) {
      OskControl.shift => shift != OskShift.off,
      OskControl.symbols => ctrlArmed && ctrlOnSymbols,
      OskControl.ctrl => ctrlArmed,
      OskControl.alt => altArmed,
      OskControl.superKey => superHeld,
      _ => false,
    };
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is OskKeySpec &&
          other.value == value &&
          other.control == control &&
          other.icon == icon &&
          other.flex == flex &&
          other.capital == capital &&
          other.copy == copy;

  @override
  int get hashCode => Object.hash(value, control, icon, flex, capital, copy);
}

import 'dart:math' as math;

import 'package:flutter/material.dart' show Icons;

import 'package:denial_desktop/src/widgets/osk/osk_keys.dart';
import 'package:denial_desktop/src/widgets/osk/osk_layouts.dart';

/// The letters layer: [layout]'s three rows, every letter as wide as in
/// its longest row, and the bottom row, with the language key when
/// [languageKey].
List<OskRowData> oskLetterRows(
  OskLetterLayout layout, {
  required bool languageKey,
}) {
  final rows = layout.keys;
  final third = rows[2].length;
  // Shift and Backspace take at least a letter's width each.
  final columns = math.max(math.max(rows[0].length, rows[1].length), third + 2);
  List<OskKeySpec> letters(List<String> keys) => [
    for (final key in keys) OskKeySpec.text(key, capital: layout.capitals[key]),
  ];
  OskRowData row(List<String> keys) => OskRowData(
    letters(keys),
    sideKeys: (columns - keys.length) / 2,
    columns: columns,
  );
  final edge = (columns - third) * 5;
  return [
    row(rows[0]),
    row(rows[1]),
    OskRowData([
      OskKeySpec.control(
        OskControl.shift,
        icon: Icons.keyboard_arrow_up_rounded,
        flex: edge,
      ),
      ...letters(rows[2]),
      OskKeySpec.control(
        OskControl.backspace,
        icon: Icons.backspace_rounded,
        flex: edge,
      ),
    ]),
    languageKey ? OskRows.languageBottom : OskRows.letterBottom,
  ];
}

/// The keys that stand outside the letter rows.
abstract final class OskKeys {
  static const escape = OskKeySpec.control(OskControl.escape, flex: 10);
  static const tab = OskKeySpec.control(OskControl.tab, flex: 10);
  static const ctrl = OskKeySpec.control(OskControl.ctrl, flex: 10);
  static const alt = OskKeySpec.control(OskControl.alt, flex: 10);
  static const superKey = OskKeySpec.control(
    OskControl.superKey,
    icon: Icons.apps_rounded,
    flex: 10,
  );
  static const delete = OskKeySpec.control(OskControl.deleteKey, flex: 10);
  static const home = OskKeySpec.control(OskControl.homeKey, flex: 10);
  static const end = OskKeySpec.control(OskControl.endKey, flex: 10);
  static const pageUp = OskKeySpec.control(OskControl.pageUpKey, flex: 10);
  static const pageDown = OskKeySpec.control(OskControl.pageDownKey, flex: 10);
  static const left = OskKeySpec.control(
    OskControl.arrowLeft,
    icon: Icons.keyboard_arrow_left_rounded,
    flex: 10,
  );
  static const up = OskKeySpec.control(
    OskControl.arrowUp,
    icon: Icons.keyboard_arrow_up_rounded,
    flex: 10,
  );
  static const down = OskKeySpec.control(
    OskControl.arrowDown,
    icon: Icons.keyboard_arrow_down_rounded,
    flex: 10,
  );
  static const right = OskKeySpec.control(
    OskControl.arrowRight,
    icon: Icons.keyboard_arrow_right_rounded,
    flex: 10,
  );
}

/// The rows of every layer but the letters, and the shortcut rows.
abstract final class OskRows {
  static const letterBottom = OskRowData([
    OskKeySpec.control(OskControl.symbols, flex: 17),
    OskKeySpec.text(',', flex: 10),
    OskKeySpec.control(
      OskControl.space,
      icon: Icons.space_bar_rounded,
      flex: 46,
    ),
    OskKeySpec.text('.', flex: 10),
    OskKeySpec.control(
      OskControl.enter,
      icon: Icons.keyboard_return_rounded,
      flex: 17,
    ),
  ]);

  static const languageBottom = OskRowData([
    OskKeySpec.control(OskControl.symbols, flex: 17),
    OskKeySpec.control(
      OskControl.language,
      icon: Icons.language_rounded,
      flex: 10,
    ),
    OskKeySpec.text(',', flex: 10),
    OskKeySpec.control(
      OskControl.space,
      icon: Icons.space_bar_rounded,
      flex: 36,
    ),
    OskKeySpec.text('.', flex: 10),
    OskKeySpec.control(
      OskControl.enter,
      icon: Icons.keyboard_return_rounded,
      flex: 17,
    ),
  ]);

  static const numbers = [
    OskRowData([
      OskKeySpec.text('1'),
      OskKeySpec.text('2'),
      OskKeySpec.text('3'),
      OskKeySpec.text('4'),
      OskKeySpec.text('5'),
      OskKeySpec.text('6'),
      OskKeySpec.text('7'),
      OskKeySpec.text('8'),
      OskKeySpec.text('9'),
      OskKeySpec.text('0'),
    ]),
    OskRowData([
      OskKeySpec.text('@'),
      OskKeySpec.text('#'),
      OskKeySpec.text(r'$'),
      OskKeySpec.text('_'),
      OskKeySpec.text('&'),
      OskKeySpec.text('-'),
      OskKeySpec.text('+'),
      OskKeySpec.text('('),
      OskKeySpec.text(')'),
    ], sideInset: 28),
    OskRowData([
      OskKeySpec.control(OskControl.extraSymbols, flex: 15),
      OskKeySpec.text('*'),
      OskKeySpec.text('"'),
      OskKeySpec.text("'"),
      OskKeySpec.text(':'),
      OskKeySpec.text(';'),
      OskKeySpec.text('/'),
      OskKeySpec.text(r'\'),
      OskKeySpec.text('!'),
      OskKeySpec.text('?'),
      OskKeySpec.control(
        OskControl.backspace,
        icon: Icons.backspace_rounded,
        flex: 15,
      ),
    ]),
    OskRowData([
      OskKeySpec.control(OskControl.letters, flex: 17),
      OskKeySpec.text(',', flex: 10),
      OskKeySpec.control(
        OskControl.space,
        icon: Icons.space_bar_rounded,
        flex: 46,
      ),
      OskKeySpec.text('.', flex: 10),
      OskKeySpec.control(
        OskControl.enter,
        icon: Icons.keyboard_return_rounded,
        flex: 17,
      ),
    ]),
  ];

  static const extraSymbols = [
    OskRowData([
      OskKeySpec.text('~'),
      OskKeySpec.text('`'),
      OskKeySpec.text('|'),
      OskKeySpec.text('^'),
      OskKeySpec.text('%'),
    ], sideInset: 86),
    OskRowData([
      OskKeySpec.text('='),
      OskKeySpec.text('<'),
      OskKeySpec.text('>'),
      OskKeySpec.text('['),
      OskKeySpec.text(']'),
    ], sideInset: 86),
    OskRowData([
      OskKeySpec.control(OskControl.symbols, flex: 17),
      OskKeySpec.text('{'),
      OskKeySpec.text('}'),
      OskKeySpec.control(
        OskControl.backspace,
        icon: Icons.backspace_rounded,
        flex: 17,
      ),
    ]),
    OskRowData([
      OskKeySpec.control(OskControl.letters, flex: 17),
      OskKeySpec.text(',', flex: 10),
      OskKeySpec.control(
        OskControl.space,
        icon: Icons.space_bar_rounded,
        flex: 46,
      ),
      OskKeySpec.text('.', flex: 10),
      OskKeySpec.control(
        OskControl.enter,
        icon: Icons.keyboard_return_rounded,
        flex: 17,
      ),
    ]),
  ];

  static const shortcuts = OskRowData([
    OskKeys.escape,
    OskKeys.tab,
    OskKeys.ctrl,
    OskKeys.alt,
    OskKeys.left,
    OskKeys.up,
    OskKeys.down,
    OskKeys.right,
  ]);

  static const deckCompactShortcuts = OskRowData([
    OskKeys.escape,
    OskKeys.tab,
    OskKeys.ctrl,
    OskKeys.alt,
    OskKeys.superKey,
    OskKeys.left,
    OskKeys.up,
    OskKeys.down,
    OskKeys.right,
  ]);

  static const deckNumbers = OskRowData([
    OskKeySpec.text('1'),
    OskKeySpec.text('2'),
    OskKeySpec.text('3'),
    OskKeySpec.text('4'),
    OskKeySpec.text('5'),
    OskKeySpec.text('6'),
    OskKeySpec.text('7'),
    OskKeySpec.text('8'),
    OskKeySpec.text('9'),
    OskKeySpec.text('0'),
  ]);

  static const deckFunctions = OskRowData([
    OskKeySpec.functionKey('F1'),
    OskKeySpec.functionKey('F2'),
    OskKeySpec.functionKey('F3'),
    OskKeySpec.functionKey('F4'),
    OskKeySpec.functionKey('F5'),
    OskKeySpec.functionKey('F6'),
    OskKeySpec.functionKey('F7'),
    OskKeySpec.functionKey('F8'),
    OskKeySpec.functionKey('F9'),
    OskKeySpec.functionKey('F10'),
    OskKeySpec.functionKey('F11'),
    OskKeySpec.functionKey('F12'),
  ]);
}

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart' show Icons;

import 'package:denial_desktop/src/widgets/osk/osk_keys.dart';
import 'package:denial_desktop/src/widgets/osk/osk_layouts.dart';

/// Every row but the bottom one is this much taller than it.
const oskTallRow = 1.067;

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

final _splitBottomRows =
    Expando<({List<OskKeySpec> left, List<OskKeySpec> right})>();

/// [row], a bottom row, as a split keyboard's two: the keys before the
/// space bar and a space bar on the left, and a space bar and the keys
/// after it on the right, each half fifty units wide. Null for a row
/// without a space bar. The same row gives the same keys each time.
({List<OskKeySpec> left, List<OskKeySpec> right})? oskSplitBottomRow(
  OskRowData row,
) {
  final known = _splitBottomRows[row];
  if (known != null) return known;
  final at = row.keys.indexWhere((key) => key.control == OskControl.space);
  if (at < 0) return null;
  final space = row.keys[at];
  final before = row.keys.sublist(0, at);
  final after = row.keys.sublist(at + 1);
  int rest(List<OskKeySpec> keys) =>
      50 - keys.fold<int>(0, (sum, key) => sum + key.flex);
  final halves = (
    left: [
      ...before,
      OskKeySpec.control(space.control, icon: space.icon, flex: rest(before)),
    ],
    right: [
      OskKeySpec.control(
        space.control,
        icon: space.icon,
        flex: rest(after),
        copy: 1,
      ),
      ...after,
    ],
  );
  _splitBottomRows[row] = halves;
  return halves;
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

/// The keys a split keyboard's cluster adds to [OskKeys].
abstract final class OskClusterKeys {
  static const clusterSwitch = OskKeySpec.control(
    OskControl.clusterSwitch,
    flex: 10,
  );
  static const language = OskKeySpec.control(
    OskControl.language,
    icon: Icons.language_rounded,
    flex: 10,
  );
  static const cut = OskKeySpec.control(OskControl.cut, flex: 10);
  static const copy = OskKeySpec.control(OskControl.copy, flex: 10);
  static const paste = OskKeySpec.control(OskControl.paste, flex: 10);
  static const undo = OskKeySpec.control(OskControl.undo, flex: 10);
  static const redo = OskKeySpec.control(OskControl.redo, flex: 10);
  static const selectAll = OskKeySpec.control(OskControl.selectAll, flex: 10);

  /// The number pad's keys: twins of the number row's, see
  /// [OskKeySpec.copy].
  static const digits = [
    OskKeySpec.text('0', copy: 1),
    OskKeySpec.text('1', copy: 1),
    OskKeySpec.text('2', copy: 1),
    OskKeySpec.text('3', copy: 1),
    OskKeySpec.text('4', copy: 1),
    OskKeySpec.text('5', copy: 1),
    OskKeySpec.text('6', copy: 1),
    OskKeySpec.text('7', copy: 1),
    OskKeySpec.text('8', copy: 1),
    OskKeySpec.text('9', copy: 1),
  ];
  static const comma = OskKeySpec.text(',', copy: 1);
  static const period = OskKeySpec.text('.', copy: 1);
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

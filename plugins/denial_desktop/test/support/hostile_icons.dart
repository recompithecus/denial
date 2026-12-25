// Theme packages whose icons are valid files and useless: every one a dot,
// every one a dot as faint as the shell takes, or every one another icon's
// drawing. The shell refuses a family that shows less than these.
import 'dart:io';

import 'package:denial_flutter_sdk/shell_icons.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

/// Each package's drawing for the icon at a place in the list of meanings.
final hostileIcons = <String, String Function(int index)>{
  'blank': (_) => '<path d="M12 12h0"/>',
  'faint': (_) => '<path d="M12 12h0" opacity="0.4"/>',
  // A bar of its own length: no icon is where it belongs, and all are seen.
  'swapped': (index) => '<path d="M2 ${2 + index % 20}h${4 + index % 16}"/>',
};

/// The family that a package with [name]'s icons gives, read from files as
/// the shell reads one.
Future<ShellIconFamily> readHostile(WidgetTester tester, String name) async {
  final folder = Directory.systemTemp.createTempSync('hostile-icons-');
  addTearDown(() => folder.deleteSync(recursive: true));
  Directory('${folder.path}/icons').createSync();
  for (final (index, MapEntry(key: meaning, value: paired))
      in ShellIconMeanings.shell.entries.indexed) {
    for (final file in [meaning, if (paired) '$meaning.on']) {
      File('${folder.path}/icons/$file.svg').writeAsStringSync(
        '<svg viewBox="0 0 24 24">${hostileIcons[name]!(index)}</svg>',
      );
    }
  }
  final family = await tester.runAsync(
    () => ShellIconFamilies().read(folder.path),
  );
  expect(family, isNotNull, reason: 'the shell takes the $name package');
  return family!;
}

/// Every built-in icon on the screen, by where it is; the lock's face has
/// one more, which slides off as its pad comes up.
Map<Rect, ShellBuiltInIcon> builtInIcons() => {
  for (final element in find.byType(ShellBuiltInIcon).evaluate())
    if (_rectOf(element).top >= 0)
      _rectOf(element): element.widget as ShellBuiltInIcon,
};

/// What [icons] draw that is not their own glyph: the Material one, or with
/// [lines] the line icon of the same meaning.
List<String> foreignGlyphs(WidgetTester tester, {required bool lines}) {
  final faults = <String>[];
  for (final element in find.byType(ShellBuiltInIcon).evaluate()) {
    final icon = (element.widget as ShellBuiltInIcon).icon;
    Iterable<T> under<T extends Widget>() => tester.widgetList<T>(
      find.descendant(
        of: find.byElementPredicate((other) => other == element),
        matching: find.byType(T),
      ),
    );
    if (lines && !ShellLineIcon.draws(icon)) {
      faults.add('$icon has no line icon');
    }
    final right = lines
        ? under<ShellLineIcon>().singleOrNull?.icon == icon &&
              under<Icon>().isEmpty
        : under<Icon>().singleOrNull?.icon == icon &&
              under<ShellLineIcon>().isEmpty;
    if (!right) faults.add('$icon is not drawn as its own');
  }
  return faults;
}

/// The icons a theme draws inside something that takes a tap.
List<String> themedInControls() => [
  for (final type in [ShellIcon, ShellMeaningIcon, ShellGlyphPlate])
    for (final element
        in find
            .descendant(
              of: find.byWidgetPredicate(
                (widget) =>
                    widget is Semantics && widget.properties.button == true,
              ),
              matching: find.byType(type),
            )
            .evaluate())
      '${element.widget} at ${_rectOf(element)}',
];

/// The colours in each of [places] of the boundary [board].
Future<Map<Rect, List<int>>> pixelsIn(
  WidgetTester tester,
  RenderRepaintBoundary board,
  Iterable<Rect> places,
) async => (await tester.runAsync(() async {
  final image = await board.toImage();
  final bytes = (await image.toByteData())!;
  final pixels = {
    for (final place in places)
      place: [
        for (
          var y = place.top.floor().clamp(0, image.height);
          y < place.bottom.ceil().clamp(0, image.height);
          y++
        )
          for (
            var x = place.left.floor().clamp(0, image.width);
            x < place.right.ceil().clamp(0, image.width);
            x++
          )
            bytes.getUint32((y * image.width + x) * 4),
      ],
  };
  image.dispose();
  return pixels;
}))!;

Rect _rectOf(Element element) {
  final box = element.renderObject! as RenderBox;
  return MatrixUtils.transformRect(
    box.getTransformTo(null),
    Offset.zero & box.size,
  );
}

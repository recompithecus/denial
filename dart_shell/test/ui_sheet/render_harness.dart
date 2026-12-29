// Renders a real shell widget under a theme to a PNG for the UI sheet:
// real fonts, the theme's ShellTheme, Denial's localizations, and a file
// per render in UI_SHEET_OUT/renders with its size in lp beside it.
import 'dart:convert';
import 'dart:io';

import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final String? sheetOut = Platform.environment['UI_SHEET_OUT'];

/// The pixel density renders are drawn at; the sheet shows them at 1 lp.
const double renderDensity = 2;

/// Each render's size in lp and what it shows, written once at the end.
final Map<String, Map<String, Object?>> renderIndex = {};

/// Loads the faces in UI_SHEET_FONTS: each `Family__anything.ttf` file goes
/// under its family; static weight instances let FontWeight pick a face.
Future<void> loadSheetFonts() async {
  final dir = Platform.environment['UI_SHEET_FONTS'];
  if (dir == null) return;
  final byFamily = <String, List<File>>{};
  for (final entry in Directory(dir).listSync()) {
    if (entry is! File) continue;
    final name = entry.uri.pathSegments.last;
    final cut = name.indexOf('__');
    if (cut <= 0) continue;
    byFamily.putIfAbsent(name.substring(0, cut), () => []).add(entry);
  }
  for (final MapEntry(key: family, value: files) in byFamily.entries) {
    final loader = FontLoader(family);
    for (final file in files) {
      final bytes = file.readAsBytesSync();
      loader.addFont(Future.value(ByteData.view(bytes.buffer)));
    }
    await loader.load();
  }
}

/// Writes what the golden matcher hands it, and never fails: the sheet
/// shows renders, it does not compare them.
class SheetComparator extends GoldenFileComparator {
  SheetComparator(this.dir);

  final String dir;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    await update(golden, imageBytes);
    return true;
  }

  @override
  Future<void> update(Uri golden, Uint8List imageBytes) async {
    File('$dir/${golden.path}')
      ..createSync(recursive: true)
      ..writeAsBytesSync(imageBytes);
  }
}

void writeRenderIndex() {
  if (sheetOut == null) return;
  File('$sheetOut/renders/index.json')
    ..createSync(recursive: true)
    ..writeAsStringSync(
      const JsonEncoder.withIndent('  ').convert(renderIndex),
    );
}

/// [child] under [theme] in a frame of [size] lp on [ground].
Widget sheetHost({
  required ShellThemeData theme,
  required Size size,
  required Widget child,
  required Key boundary,
  Color? ground,
  ShellDensity density = ShellDensity.touch,
}) {
  final fill = ground ?? theme.surface(ShellSurfaceTier.ground);
  return ProviderScope(
    child: MediaQuery(
      data: MediaQueryData(size: size, devicePixelRatio: renderDensity),
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: Localizations(
          locale: const Locale('en'),
          delegates: AppLocalizations.localizationsDelegates,
          child: ShellTheme(
            data: theme,
            child: ShellDensityScope(
              density: density,
              child: ShellDefaultTextStyle(
                child: RepaintBoundary(
                  key: boundary,
                  child: SizedBox.fromSize(
                    size: size,
                    child: ColoredBox(
                      color: fill.withValues(alpha: 1),
                      child: Center(child: child),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Pumps [child] and writes it as `renders/<name>.png`.
Future<void> render(
  WidgetTester tester, {
  required String name,
  required String component,
  required ShellThemeData theme,
  required Size size,
  required Widget child,
  Color? ground,
  ShellDensity density = ShellDensity.touch,
  Duration settle = const Duration(milliseconds: 600),
  Future<void> Function()? act,
}) async {
  tester.view.devicePixelRatio = renderDensity;
  tester.view.physicalSize = size * renderDensity;
  addTearDown(tester.view.reset);
  final boundary = UniqueKey();
  await tester.pumpWidget(
    sheetHost(
      theme: theme,
      size: size,
      child: child,
      boundary: boundary,
      ground: ground,
      density: density,
    ),
  );
  await _settle(tester, settle);
  if (act != null) {
    await act();
    await _settle(tester, settle);
  }
  await expectLater(find.byKey(boundary), matchesGoldenFile('$name.png'));
  renderIndex[name] = {
    'component': component,
    'theme': theme.tokens.id,
    'appearance': theme.brightness.name,
    'width': size.width,
    'height': size.height,
  };
  // Let timers the widget started (an undo bar's) run out.
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
}

/// Frames across [time], so animations a widget starts after its first
/// frame (a post-frame callback) also reach their end.
Future<void> _settle(WidgetTester tester, Duration time) async {
  for (var frame = 0; frame < 12; frame++) {
    await tester.pump(time ~/ 12);
  }
}

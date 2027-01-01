part of '../contrast_review_test.dart';

const phone = Size(608, 1344);
const dark = Color(0xff000000), light = Color(0xffffffff);
Finder named(String type) =>
    find.byWidgetPredicate((w) => w.runtimeType.toString() == type);
double contrast(Color x, Color y) {
  final a = Color.alphaBlend(x, y).computeLuminance(), b = y.computeLuminance();
  return (math.max(a, b) + .05) / (math.min(a, b) + .05);
}

Map<String, Object?> scheme(
  String ground,
  String ink, {
  String? low,
  String? high,
}) => {
  'light': <String, Object?>{},
  'dark': {
    for (final k in ShellColorScheme.dark.textSurfaces.keys)
      k: k == 'surfaceContainerLow'
          ? low ?? ground
          : k == 'surfaceContainerHigh'
          ? high ?? ground
          : ground,
    for (final k in [
      'panelText',
      'textPrimary',
      'textSecondary',
      'textTertiary',
      'performanceBad',
      'performanceWarning',
    ])
      k: ink,
  },
};
final specs = <String, (String, Map<String, Object?>)>{
  'coal': (
    '#333333',
    {
      'accent': {'contrast': 1},
    },
  ),
  'chalk': (
    '#000000',
    {
      'accent': {'contrast': 4.5},
      'colors': scheme('#ffffff', '#000000'),
      'components': {'keyboard': 'flat'},
    },
  ),
  'neutral': (
    '#333333',
    {
      'accent': {'contrast': 0},
    },
  ),
  'flat': (
    '#333333',
    {
      'states': {'accentFills': false, 'hover': 1, 'veil': 1},
      'accent': {'contrast': 1},
    },
  ),
  'edges': (
    '#757575',
    {'colors': scheme('#ffffff', '#757575', low: '#000000')},
  ),
  'mist': (
    '#949494',
    {'colors': scheme('#000000', '#757575', high: '#e6ffffff')},
  ),
  'signal': (
    '#003300',
    {
      'colors': scheme('#ff6b6b', '#000000'),
      'lock': {'lettersInk': 0, 'keyRest': 0},
    },
  ),
  'shine': (
    '#fdfafa',
    {
      'colors': {
        'dark': {'panelBackground': '#343a45', 'performanceBad': '#60ffffff'},
        'light': <String, Object?>{},
      },
    },
  ),
  'opposite': (
    '#444444',
    {
      'colors': scheme('#111111', '#fafafa'),
      'lock': {'keyRest': 1, 'keyPressed': 1},
    },
  ),
  for (final entry in lengthPackages.entries)
    entry.key: ('#444444', entry.value),
};
final packages = <String, ShellThemeData>{};
Future<void> prepare() async {
  // Without the icon font a glyph is a box: ink all the same.
  final face = File(
    '../../packages/denial_flutter_sdk/assets/fonts/JetBrainsMono-Regular.ttf',
  );
  await ui.loadFontFromList(face.readAsBytesSync(), fontFamily: 'Roboto');
  final dir = Directory.systemTemp.createTempSync('review-ink-');
  try {
    final files = ShellThemeFiles([dir.path]);
    for (final id in specs.keys) {
      final (accent, shell) = specs[id]!;
      final doc = {
        'id': id,
        'format': 1,
        'surfaces': 'opaque',
        'shell': shell,
        'suggests': {'accent': accent},
      };
      final folder = Directory('${dir.path}/$id')..createSync();
      File('${folder.path}/theme.json').writeAsStringSync(jsonEncode(doc));
      final tokens = await files.read(id);
      final chosen = files.accentOf(id);
      if (tokens == null || tokens.id != id || chosen == null) {
        // The case that needs it says so.
        continue;
      }
      final data = surfaceTheme(
        tokens,
        colors: tokens.colors.dark,
      ).copyWith(accent: chosen);
      packages[id] = data;
    }
  } finally {
    dir.deleteSync(recursive: true);
  }
}

// The scenes only read connectivity. Don't start NetworkService's system-bus
// signal streams or the setup fingerprint discovery loop in a widget test.
class _Offline extends NetworkConnectivityController {
  @override
  NetworkConnectivityState build() =>
      NetworkConnectivityState.initial().copyWith(initializing: false);
}

Future<void> show(
  WidgetTester t,
  SurfaceScene scene,
  String id, {
  Size size = phone,
}) async {
  expect(
    packages.containsKey(id),
    isTrue,
    reason:
        'Reader must accept $id and adjust its lengths, not reject the package',
  );
  final theme = packages[id]!;
  await pumpSurface(
    t,
    (
      name: scene.name,
      overrides: () => [
        ...scene.overrides(),
        networkConnectivityProvider.overrideWith(_Offline.new),
        fingerprintDeviceProvider.overrideWith((ref) => Stream.value(false)),
      ],
      then: scene.then,
      build: (size, props) => ShellTheme(
        data: theme,
        // Verification returns Positioned.fill as soon as the request arrives.
        child: Stack(
          fit: StackFit.expand,
          children: [scene.build(size, props)],
        ),
      ),
    ),
    size,
    theme.tokens,
    colors: theme.colors,
    face: 'Roboto',
  );
  await t.pump(const Duration(seconds: 1));
}

SurfaceScene setupKeypad(String id) {
  final colors = packages[id]!.colors;
  return (
    name: 'setup keypad',
    overrides: () => const [],
    then: null,
    build: (size, props) => ColoredBox(
      color: colors.background,
      child: Center(
        child: PinKeypad(
          length: 6,
          filled: 0,
          error: true,
          ink: colors.textPrimary,
          deleteLabel: 'Delete',
          onDigit: (_) {},
          onDelete: () {},
          onClear: () {},
        ),
      ),
    ),
  );
}

// Contrast inside one glyph only, excluding any border or adjacent material.
Future<double> pixels(WidgetTester t, Rect r) async {
  final board = t.renderObject<RenderRepaintBoundary>(find.byKey(surfaceBoard));
  expect(r.isEmpty, isFalse);
  expect(r.intersect(Offset.zero & board.size), r);
  return (await t.runAsync(() async {
    final image = await board.toImage(pixelRatio: 2);
    final data = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
    double min = 1, max = 0;
    for (var y = (2 * r.top).ceil(); y < (2 * r.bottom).floor(); y++) {
      for (var x = (2 * r.left).ceil(); x < (2 * r.right).floor(); x++) {
        final index = 4 * (y * image.width + x);
        final l = Color.fromARGB(
          255,
          data.getUint8(index),
          data.getUint8(index + 1),
          data.getUint8(index + 2),
        ).computeLuminance();
        min = math.min(l, min);
        max = math.max(l, max);
      }
    }
    image.dispose();
    return (max + .05) / (min + .05);
  }))!;
}

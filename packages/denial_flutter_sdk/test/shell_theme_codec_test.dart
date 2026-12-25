// What a theme file's `shell` section says and how it is read: every token
// field has a JSON field, a field reads back as written, one left out is
// Denial's, and one wrong value refuses the whole section.
import 'dart:convert';
import 'dart:io';

import 'package:denial_flutter_sdk/motion.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/src/theme/shell_theme_codec.dart';
import 'package:denial_flutter_sdk/src/theme/shell_theme_fields.dart'
    show Choice;
import 'package:denial_flutter_sdk/themes.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/theme_fields.dart';

/// Denial's tokens with the optional parts Denial leaves out, so that every
/// token class appears.
const _full = ShellDesignTokens(
  id: 'full',
  elevation: ShellElevationTokens(
    hairline: ShellByInput(
      touch: ShellHairline(width: 1, alpha: 0.24),
      pointer: ShellHairline(width: 2, alpha: 0.3),
    ),
    shadow: ShellByInput(
      touch: ShellElevationShadow(offset: Offset(0, 10), blur: 34, alpha: 0.42),
      pointer: ShellElevationShadow(
        offset: Offset(0, 8),
        blur: 26,
        alpha: 0.45,
      ),
    ),
  ),
  home: ShellHomeTokens(
    drawer: ShellDrawerTokens(icon: 60, tileMaxWidth: 88, label: TextStyle()),
    folder: ShellFolderTokens(label: TextStyle()),
  ),
  lock: ShellLockTokens(
    centredFace: ShellLockCentredFace(
      dateTop: 176,
      dateGap: 11,
      notesGap: 66,
      margin: 44,
      turnedNotesTop: 22,
    ),
    cards: ShellNotificationTokens(),
  ),
);

ShellDesignTokens _read(Object? section, [List<String>? unknown]) =>
    ShellThemeFile.tokens(section, 'mine', unknown ?? <String>[]);

/// [json] with [value] at [path].
Map<String, Object?> _with(
  Map<String, Object?> json,
  String path,
  Object? value,
) {
  final copy = jsonDecode(jsonEncode(json)) as Map<String, Object?>;
  final keys = path.split('.');
  var at = copy;
  for (final key in keys.take(keys.length - 1)) {
    at =
        at.putIfAbsent(key, () => <String, Object?>{})! as Map<String, Object?>;
  }
  at[keys.last] = value;
  return copy;
}

const _surfaces = [
  'background',
  'surfaceContainerLow',
  'surfaceContainer',
  'surfaceContainerHigh',
  'surfaceContainerHighest',
  'panelBackground',
  'panelBackgroundBottom',
  'tileOff',
  'tileIcon',
  'chip',
  'launchSurface',
];

/// Every leaf of [json], by path.
Map<String, Object?> _leaves(Map<String, Object?> json, [String prefix = '']) =>
    {
      for (final MapEntry(:key, :value) in json.entries)
        if (value is Map<String, Object?>)
          ..._leaves(value, '$prefix$key.')
        else
          '$prefix$key': value,
    };

/// Values to try in place of [value], some of which its field takes.
Iterable<Object?> _others(String path, Object? value) => [
  if (value is bool) !value,
  if (value is num) ...[value + 1, value / 2, 0.5, 2],
  if (value == null) ...[
    'opaque',
    [0.1, 0, 0.9, 1],
    3,
    true,
    'even',
    'none',
    'Some Face',
  ],
  if (value is List) <String>['tnum'],
  if (value case final String colour when colour.startsWith('#')) ...[
    // The next colour, as readable as this one.
    colour.substring(0, colour.length - 1) + (colour.endsWith('0') ? '1' : '0'),
  ],
  if (value is String) ...[
    '#80123456',
    'Some Face',
    'strip',
    'line',
    'flat',
    'bare',
    'panel',
    'tier1',
    'statusRow',
    'afterBody',
    'words',
    'appGroup',
    'even',
  ],
  <String>['tnum'],
  null,
];

void main() {
  test('every field of every token class has a JSON field', () {
    final declared = _declaredFields();
    final recorder = RecordingFields();
    shellDesignTokens(recorder, _full, id: 'full', surfaces: null);
    final seen = <String>{};
    recorder.objects.forEach((path, object) {
      final type = '${object.runtimeType}'.split('<').first;
      // ShellByInput is any value twice, not a token class.
      if (!type.startsWith('Shell') || type == 'ShellByInput') return;
      seen.add(type);
      expect(
        recorder.fieldsOf(path),
        unorderedEquals(declared[type]!),
        reason: '$type at "$path": shell_theme_codec*.dart must list them',
      );
    });
    seen.add('ShellDesignTokens');
    expect(
      recorder.fieldsOf(''),
      unorderedEquals(
        declared['ShellDesignTokens']!
          ..remove('id')
          // Beside the section: the apps read it too.
          ..remove('surfaces')
          // Made from the same section.
          ..remove('withoutPackageFonts'),
      ),
    );
    // Every class was reached: a new token class joins ShellDesignTokens.
    expect(seen, declared.keys.toSet());
  });

  test("Denial's own tokens read back field by field", () {
    final complete = ShellThemeFile.sectionOf(
      ShellDesignTokens.denial,
      complete: true,
    );
    final read = _read(jsonDecode(jsonEncode(complete)));
    expect(fieldsOf(read), fieldsOf(ShellDesignTokens.denial));
    expect(fieldsOf(read), hasLength(greaterThan(250)));
    expect(ShellThemeFile.sectionOf(ShellDesignTokens.denial), isEmpty);
    expect(read.id, 'mine');
  });

  test('every field reads its own value and changes nothing else', () {
    final base = ShellThemeFile.sectionOf(_full, complete: true);
    final before = _leaves(base);
    for (final MapEntry(key: path, :value) in before.entries) {
      // `none` is the only decoration, so null is the one other value.
      Object? changedTo;
      Map<String, Object?>? after;
      for (final other in _others(path, value)) {
        if (jsonEncode(other) == jsonEncode(value)) continue;
        try {
          final read = _read(_with(base, path, other));
          after = _leaves(ShellThemeFile.sectionOf(read, complete: true));
          changedTo = other;
          break;
        } on FormatException {
          continue;
        }
      }
      expect(after, isNotNull, reason: 'no other value fits $path');
      expect(after, {...before, path: changedTo}, reason: path);
    }
  });

  test('a field left out at any depth is Denial\'s', () {
    final tokens = _read({
      'type': {
        'touch': {
          'title': {'size': 21},
        },
      },
      'shade': {
        'title': {'fontWeight': 500},
        'wideTilePadding': {'left': 9},
      },
      'lock': {'cards': <String, Object?>{}},
    });
    const denial = ShellDesignTokens.denial;
    expect(tokens.type.touch.title.size, 21);
    expect(tokens.type.touch.title.weight, denial.type.touch.title.weight);
    expect(
      tokens.shade.title,
      denial.shade.title.copyWith(fontWeight: FontWeight.w500),
    );
    expect(
      tokens.shade.wideTilePadding,
      denial.shade.wideTilePadding.copyWith(left: 9),
    );
    expect(tokens.lock.cards?.bodyFontSize, denial.notifications.bodyFontSize);
    expect(fieldsOf(_read(<String, Object?>{})), fieldsOf(denial));
  });

  test('null is none on an optional field and refused elsewhere', () {
    final tokens = _read({
      'recents': {'cardLabel': null},
      'lock': {'notesGroups': null},
      'notifications': {'bannerMaxWidth': null},
      'type': {
        'roles': {
          'systemBarValue': {'fontFamily': null, 'letterSpacing': null},
        },
      },
    });
    expect(tokens.recents.cardLabel, isNull);
    expect(tokens.lock.notesGroups, isNull);
    expect(tokens.notifications.bannerMaxWidth, double.infinity);
    expect(tokens.type.roles.systemBarValue.fontFamily, isNull);
    for (final path in ['radii.base', 'shade', 'motion.liquid', 'closing']) {
      expect(
        () => _read(_with({}, path, null)),
        throwsFormatException,
        reason: path,
      );
    }
  });

  test('a wrong type or an insane number refuses the section', () {
    final wrong = <String, List<Object?>>{
      'radii.base': [-1, '21', true, double.nan, double.infinity, 1e9],
      'radii.nestedShare': [0, -0.5, 11],
      'states.veil': [-0.1, 1.1],
      'states.opaqueTiers': ['yes', 1],
      'motion.quick': [-1, 90.5, '90', 1000000, double.infinity],
      'motion.spring.stiffness': [0, -3],
      'type.touch.body.size': [0, -14],
      'type.touch.body.weight': [0, 1001, 400.5, 'bold'],
      'type.roles.base.fontFeatures': [
        'tnum',
        <String>['tabular'],
      ],
      'recents.load': ['stripe', 3, <String, Object?>{}],
      'components.topBar': ['strips', 1, true, <String, Object?>{}],
      'recents.bad': ['red', '#fff', '#12345', 255, 'ffd2453b'],
      'home.drawer.minColumns': [0, 4.5],
      'fontFamily': [3, 'a\nb', 'x' * 129],
      'space': [22, <Object?>[]],
      'states.highlightInset': [
        -1,
        '5',
        {'touch': 5},
        {'touch': 5, 'pointer': -3},
        {'touch': 5, 'pointer': 3, 'pen': 4},
      ],
      'components': ['denial', 3, <Object?>[]],
      'components.keyboard': ['sheet', 3, null, <String, Object?>{}],
      'motion.curves.standard': [
        'ease',
        [0.2, 0, 0],
        [0.2, 0, 0, 1, 1],
        [-0.1, 0, 0, 1],
        [0.2, 0, 1.1, 1],
        [0.2, 9, 0, 1],
        [0.2, '0', 0, 1],
      ],
    };
    wrong.forEach((path, values) {
      for (final value in values) {
        // Put in after decoding: JSON cannot write NaN.
        final keys = path.split('.');
        Object? section = value;
        for (final key in keys.reversed) {
          section = <String, Object?>{key: section};
        }
        expect(
          () => _read(section),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              startsWith('shell.$path: '),
            ),
          ),
          reason: '$path = $value',
        );
      }
    });
  });

  test('the ranges are the contract\'s, both ends included', () {
    void range(String path, List<Object> taken, List<Object> refused) {
      for (final value in taken) {
        _read(_with({}, path, value));
      }
      for (final value in refused) {
        expect(
          () => _read(_with({}, path, value)),
          throwsFormatException,
          reason: '$path = $value',
        );
      }
    }

    range('radii.base', [0, 10000], [-0.1, 10000.1]);
    range('type.touch.body.size', [1, 200], [0.99, 200.1]);
    range('closing.fontSize', [1, 200], [0.99, 200.1]);
    range('topBar.item', [12, 64], [11.9, 64.1]);
    range('topBar.groupGap', [0, 48], [-1, 48.1]);
    range('topBar.menuWidth', [160, 800], [159, 801]);
    range('lock.title.fontSize', [1, 200], [0.99, 200.1]);
    range('states.veil', [0, 1], [-0.01, 1.01]);
    range('accent.contrast', [0, 1, 21], [0.5, 0.99, -1, 21.1]);
    range('radii.nestedShare', [0.01, 10], [0.009, 10.1]);
    range('type.touch.body.height', [0.01, 10], [0, 10.1]);
    range('motion.quick', [0, 60000], [-1, 60001]);
    range('lock.digitWeight', [1, 1000], [0, 1001]);
    range('motion.spring.mass', [0.01, 10], [0, 10.1]);
    // Stricter: a digit nobody can read, a drawer of endless columns.
    range('lock.digitShare', [0.3, 0.9], [0.29, 0.91]);
    range('home.drawer.tileMaxWidth', [24, 10000], [0, 23]);
  });

  test('a spring settles, whichever of its values a file gives', () {
    Map<String, Object?> spring(Map<String, num> values) => {
      'motion': {'spring': values},
    };
    void settles(Map<String, num> values) => _read(spring(values));
    void never(Map<String, num> values) => expect(
      () => _read(spring(values)),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          'message',
          startsWith('shell.motion.spring'),
        ),
      ),
      reason: '$values',
    );

    settles({'stiffness': 10000, 'damping': 1000});
    never({'stiffness': 10000.1});
    never({'damping': 1000.1});
    // Under critical damping the rate is c / 2.
    settles({'stiffness': 520, 'damping': 2});
    never({'stiffness': 520, 'damping': 1.99});
    // Critical, at the least rate.
    settles({'stiffness': 1, 'damping': 2});
    // Over it: one per second at stiffness = damping - 1.
    settles({'stiffness': 99, 'damping': 100});
    never({'stiffness': 98.9, 'damping': 100});
    settles({'stiffness': 999, 'damping': 1000});
    never({'stiffness': 998.999, 'damping': 1000});
    settles({'stiffness': 900, 'damping': 901});
    never({'stiffness': 900, 'damping': 902});
    settles({'stiffness': 59, 'damping': 60});
    never({'stiffness': 58, 'damping': 60});
    // One value alone goes with Denial's other: 520 and 44.
    settles({'damping': 521});
    never({'damping': 522});
    never({'damping': 1.9});
    settles({'stiffness': 43});
    never({'stiffness': 42.9});
    // A heavier thing settles slower: c / 2m.
    settles({'mass': 10, 'damping': 20});
    never({'mass': 10, 'damping': 19.9});
    settles({'mass': 2, 'stiffness': 98, 'damping': 100});
    never({'mass': 2, 'stiffness': 97.9, 'damping': 100});
    // Every spring the shell has itself passes.
    for (final own in [
      Motion.gentle,
      Motion.snappy,
      Motion.iconReturn,
      Motion.bouncy,
    ]) {
      settles({
        'mass': own.mass,
        'stiffness': own.stiffness,
        'damping': own.damping,
      });
    }
  });

  test('a whole number may be written 90 or 90.0', () {
    final tokens = _read(
      jsonDecode(
        '{"motion":{"quick":90.0},"lock":{"digitWeight":400.0,'
        '"notesGroups":2.0},"home":{"drawer":{"minColumns":5.0}}}',
      ),
    );
    expect(tokens.motion.tuned.quick, const Duration(milliseconds: 90));
    expect(tokens.lock.digitWeight, FontWeight.w400);
    expect(tokens.lock.notesGroups, 2);
    expect(tokens.home.drawer.minColumns, 5);
  });

  test('every colour field keeps its alpha', () {
    // Each of the shell's colours is a Color, which holds one.
    final fields = fieldsOf(ShellDesignTokens.denial);
    final complete = ShellThemeFile.sectionOf(
      ShellDesignTokens.denial,
      complete: true,
    );
    final colours = [
      for (final MapEntry(:key, :value) in fields.entries)
        if (value is Color) key,
    ];
    expect(colours, isNotEmpty);
    for (final path in colours) {
      final own = fields[path]! as Color;
      final colour = own.withValues(alpha: 0xf0 / 255);
      final hex = colour.toARGB32().toRadixString(16);
      final section = _with(complete, path, '#$hex');
      expect(fieldsOf(_read(section))[path], colour, reason: path);
    }
  });

  test('an optional object without a part it needs is refused', () {
    expect(
      () => _read({
        'lock': {
          'centredFace': {'dateTop': 176},
        },
      }),
      throwsFormatException,
    );
  });

  test('colours, choices and font features have the contract\'s forms', () {
    final tokens = _read({
      'recents': {
        'bad': '#D2453B',
        'load': {'kind': 'strip'},
      },
      'home': {
        'folder': {'tint': '#24ffffff', 'fill': 'panel'},
      },
      'type': {
        'roles': {
          'base': {
            'fontFeatures': ['tnum', 'ss01=2', 'zero=0'],
          },
        },
      },
    });
    expect(tokens.recents.bad, const Color(0xffd2453b));
    expect(tokens.recents.load, ShellRecentsLoad.strip);
    expect(tokens.home.folder.tint, const Color(0x24ffffff));
    expect(tokens.home.folder.fill, ShellFolderFill.panel);
    expect(tokens.type.roles.base.fontFeatures, const [
      FontFeature('tnum'),
      FontFeature('ss01', 2),
      FontFeature('zero', 0),
    ]);
    final section = ShellThemeFile.sectionOf(tokens);
    expect(section['type'], {
      'roles': {
        'base': {
          'fontFeatures': ['tnum', 'ss01=2', 'zero=0'],
        },
      },
    });
  });

  test('light and dark colours come together', () {
    for (final one in ['light', 'dark']) {
      expect(
        () => _read({
          'colors': {
            one: {'chip': '#101010'},
          },
        }),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            'message',
            contains('come together'),
          ),
        ),
      );
    }
    final tokens = _read({
      'colors': {
        'light': <String, Object?>{},
        'dark': {'chip': '#201c18'},
      },
    });
    expect(tokens.colors.dark.chip, const Color(0xff201c18));
    expect(tokens.colors.dark.tileOff, ShellColorScheme.dark.tileOff);
    expect(tokens.colors.light, ShellColorScheme.light);
    expect(tokens.colors.dark.brightness, Brightness.dark);
    // Written with its other half, or it would not read back.
    final section = ShellThemeFile.sectionOf(tokens);
    expect(section, {
      'colors': {
        'light': <String, Object?>{},
        'dark': {'chip': '#201c18'},
      },
    });
    expect(fieldsOf(_read(section)), fieldsOf(tokens));
    // Neither is Denial's.
    expect(
      _read({'colors': <String, Object?>{}}).colors.dark,
      ShellColorScheme.dark,
    );
  });

  test('text that cannot be read refuses the section', () {
    Object? colors(String of, Map<String, String> values) => {
      'colors': {
        'light': <String, Object?>{},
        'dark': <String, Object?>{},
        of: values,
      },
    };
    void refused(String of, Map<String, String> values, String naming) =>
        expect(
          () => _read(colors(of, values)),
          throwsA(
            isA<FormatException>().having(
              (error) => error.message,
              'message',
              allOf(startsWith('shell.colors.$of: '), contains(naming)),
            ),
          ),
          reason: '$values',
        );

    refused('dark', {'textPrimary': '#343a45'}, 'textPrimary');
    refused('light', {'panelText': '#dcdce6'}, 'panelText');
    refused('dark', {'textSecondary': '#5a5f6b'}, 'textSecondary');
    // What a wrong PIN, a wait and a refusal are said in.
    refused('dark', {'textTertiary': '#5a5f6b'}, 'textTertiary');
    refused('light', {'performanceWarning': '#ffd166'}, 'performanceWarning');
    refused('dark', {'performanceBad': '#5a1f1f'}, 'performanceBad');
    refused('dark', {'chip': '#f4eff4'}, 'chip');
    refused('light', {'panelBackgroundBottom': '#202020'}, 'BackgroundBottom');
    // A see-through surface has the wallpaper behind its text.
    refused('dark', {'surfaceContainerLow': '#001a1d23'}, 'an alpha of 0.00');
    refused('light', {'panelBackground': '#e0f5f5f9'}, 'panelBackground');
    // See-through ink is as faint as it looks.
    refused('dark', {'textPrimary': '#20f4eff4'}, 'textPrimary');
    // The bounds: 4.5 on white is #767676, 3 is #949494.
    Map<String, String> onWhite(String primary, String secondary) => {
      for (final surface in _surfaces) surface: '#ffffff',
      'textPrimary': primary,
      'panelText': primary,
      'textSecondary': secondary,
      'textTertiary': secondary,
      'performanceWarning': secondary,
      'performanceBad': secondary,
    };
    _read(colors('light', onWhite('#767676', '#949494')));
    refused('light', onWhite('#777777', '#949494'), 'under 4.5');
    refused('light', onWhite('#767676', '#959595'), 'under 3');
  });

  test('Denial\'s own text is readable on every surface it is drawn on', () {
    expect(shellTextFault(ShellColorScheme.dark), isNull);
    expect(shellTextFault(ShellColorScheme.light), isNull);
  });

  test('unknown fields are named and ignored, at any depth', () {
    final unknown = <String>[];
    final tokens = _read({
      'glow': 3,
      'radii': {'base': 20, 'squircle': true},
      'shade': {
        'title': {'color': '#ffffff'},
      },
    }, unknown);
    expect(tokens.radii.base, 20);
    expect(
      unknown,
      unorderedEquals([
        'shell.glow',
        'shell.radii.squircle',
        'shell.shade.title.color',
      ]),
    );
  });

  test('a theme picks the keyboard\'s shape; left out it is Denial\'s', () {
    expect(
      _read({'components': <String, Object?>{}}).components.keyboard,
      ShellKeyboardShape.outlined,
    );
    for (final flat in <Object>[
      'flat',
      {'kind': 'flat'},
    ]) {
      final tokens = _read({
        'components': {'keyboard': flat},
      });
      expect(tokens.components.keyboard, ShellKeyboardShape.flat);
      expect(ShellThemeFile.sectionOf(tokens), {
        'components': {'keyboard': 'flat'},
      });
    }
    // A newer theme's part leaves an older shell its own shape.
    final unknown = <String>[];
    _read({
      'components': {'doorbell': 'round'},
    }, unknown);
    expect(unknown, ['shell.components.doorbell']);
  });

  test('components left out are Denial\'s, and an unknown one only named', () {
    final none = _read({'components': <String, Object?>{}}).components;
    expect(none.glyphs, ShellGlyphShape.plate);
    // A newer theme's part leaves an older shell its own shape.
    final unknown = <String>[];
    final read = _read({
      'components': {'glyphs': 'bare', 'notYetHere': 'round'},
    }, unknown);
    expect(read.components.glyphs, ShellGlyphShape.bare);
    expect(unknown, ['shell.components.notYetHere']);
  });

  test('each of the bar\'s 14 keys has a default and refuses nonsense', () {
    const sizes = <String, (num, num, num)>{
      'item': (24, 12, 64),
      'itemInset': (9, 0, 48),
      'itemGap': (6, 0, 48),
      'edgeInset': (6, 0, 48),
      'groupGap': (18, 0, 48),
      'glyph': (16, 12, 64),
      'trayIcon': (16, 12, 64),
      'songWidth': (240, 0, 10000),
      'menuWidth': (240, 160, 800),
      'menuRow': (36, 12, 64),
      'menuInset': (6, 0, 48),
      'menuGap': (6, 0, 48),
    };
    Map<String, Object?> bar(Map<String, Object?> section) =>
        ShellThemeFile.sectionOf(
              _read({'topBar': section}),
              complete: true,
            )['topBar']!
            as Map<String, Object?>;
    final whole = bar({});
    expect(whole.keys, {...sizes.keys, 'style', 'dashboardAtTime'});
    expect(whole['style'], 'pills');
    expect(whole['dashboardAtTime'], isFalse);
    for (final MapEntry(:key, value: (own, least, most)) in sizes.entries) {
      expect(whole[key], own, reason: key);
      for (final value in [least, most]) {
        expect(bar({key: value})[key], value, reason: '$key = $value');
      }
      for (final value in [least - 0.1, most + 0.1, '24', null, true]) {
        expect(
          () => bar({key: value}),
          throwsFormatException,
          reason: '$key = $value',
        );
      }
    }
    for (final (key, value) in [
      ('style', 'strip'),
      ('style', null),
      ('dashboardAtTime', 'yes'),
      ('dashboardAtTime', 1),
    ]) {
      expect(
        () => bar({key: value}),
        throwsFormatException,
        reason: '$key = $value',
      );
    }
  });

  test('the bar\'s shape is read by its old name too', () {
    final unknown = <String>[];
    ShellTopBarTokens bar(Map<String, Object?> section) =>
        _read(section, unknown).topBar;
    expect(
      bar({
        'components': {'topBar': 'strip'},
      }).style,
      ShellTopBarStyle.line,
    );
    expect(
      bar({
        'components': {
          'topBar': {'kind': 'strip'},
        },
        'topBar': {'item': 30},
      }),
      isA<ShellTopBarTokens>()
          .having((bar) => bar.style, 'style', ShellTopBarStyle.line)
          .having((bar) => bar.item, 'item', 30),
    );
    expect(
      bar({
        'components': {'topBar': 'cards'},
      }).style,
      ShellTopBarStyle.pills,
    );
    // The new name wins, and is what a theme is written with.
    expect(
      bar({
        'components': {'topBar': 'strip'},
        'topBar': {'style': 'pills'},
      }).style,
      ShellTopBarStyle.pills,
    );
    expect(unknown, isEmpty);
    expect(
      ShellThemeFile.sectionOf(
        _read({
          'components': {'topBar': 'strip'},
        }),
      ),
      {
        'topBar': {'style': 'line'},
      },
    );
  });

  test('a part\'s kind is one the shell knows', () {
    // What a field of `components` is read with.
    const kinds = Choice(ShellFolderFill.values);
    expect(kinds.accepts('panel'), isTrue);
    expect(kinds.accepts({'kind': 'panel', 'more': 1}), isTrue);
    expect(kinds.read({'kind': 'panel'}), ShellFolderFill.panel);
    for (final other in ['drawn by hand', 3, null, <String, Object?>{}]) {
      expect(kinds.accepts(other), isFalse, reason: '$other');
    }
  });

  test('a value by input is one for each, or one for both', () {
    final both = _read({
      'states': {'highlightInset': 4},
      'elevation': {
        'hairline': {'width': 1, 'alpha': 0.24},
        'shadow': {
          'offset': {'y': 10},
          'blur': 34,
          'alpha': 0.42,
        },
      },
    });
    expect(both.states.highlightInset, const ShellByInput.both(4.0));
    expect(both.elevation.hairline?.touch.alpha, 0.24);
    expect(both.elevation.hairline?.pointer.alpha, 0.24);
    expect(both.elevation.shadow?.pointer.offset, const Offset(0, 10));

    final each = _read({
      'states': {
        'highlightInset': {'touch': 5.5, 'pointer': 3},
      },
      'elevation': {
        'hairline': {
          'touch': {'width': 1, 'alpha': 0.24},
          'pointer': {'width': 2, 'alpha': 0.3},
        },
      },
    });
    expect(each.states.highlightInset?.of(ShellDensity.touch), 5.5);
    expect(each.states.highlightInset?.of(ShellDensity.pointer), 3);
    expect(each.elevation.hairline?.of(ShellDensity.pointer).width, 2);
    expect(each.elevation.shadow, isNull);
    final section = ShellThemeFile.sectionOf(each);
    expect(fieldsOf(_read(section)), fieldsOf(each));

    for (final part in [
      {
        'touch': {'width': 1, 'alpha': 0.24},
      },
      {'width': 1},
      // Over what it lies round.
      {'width': 8.1, 'alpha': 0.24},
      <String, Object?>{},
    ]) {
      expect(
        () => _read({
          'elevation': {'hairline': part},
        }),
        throwsFormatException,
        reason: '$part',
      );
    }
  });

  test('a theme\'s curves are read, each left out Denial\'s', () {
    final tokens = _read({
      'motion': {
        'curves': {
          'standard': [0.2, 0, 0, 1],
          'accelerate': [0.5, -0.2, 0.8, 1.2],
        },
      },
    });
    final curves = tokens.motion.curves;
    expect(
      curves.standard?.transform(0.3),
      const Cubic(0.2, 0, 0, 1).transform(0.3),
    );
    expect(curves.accelerate?.d, 1.2);
    expect(curves.emphasized, isNull);
    expect(ShellThemeFile.sectionOf(tokens), {
      'motion': {
        'curves': {
          'standard': [0.2, 0, 0, 1],
          'accelerate': [0.5, -0.2, 0.8, 1.2],
        },
      },
    });
  });

  test('durations are as tuned, whatever the animation speed', () {
    addTearDown(() => Motion.useDurationScale(1));
    Motion.useDurationScale(2);
    final tokens = _read({
      'motion': {'quick': 150},
    });
    expect(tokens.motion.tuned.quick, const Duration(milliseconds: 150));
    expect(tokens.motion.quick, const Duration(milliseconds: 300));
    // Left out: Denial's 90 ms scaled once, not twice.
    expect(tokens.motion.pressHold, const Duration(milliseconds: 180));
    expect(ShellThemeFile.sectionOf(tokens), {
      'motion': {'quick': 150},
    });
  });
}

/// The constructor parameters of every class a token file declares, read
/// from the source: ShellDesignTokens and each class one of its fields holds.
Map<String, Set<String>> _declaredFields() {
  final constructor = RegExp(
    r'^  const (Shell\w+)\(([^;]*?)\)(?:;|\s*:)',
    multiLine: true,
  );
  final classes = <String, Set<String>>{};
  final sources = Directory('lib/src/theme').listSync().whereType<File>().where(
    (file) =>
        RegExp(r'/shell_\w+_(tokens|scale|style|rule|scheme)\.dart$')
            .hasMatch(file.path),
  );
  for (final file in sources) {
    for (final match in constructor.allMatches(file.readAsStringSync())) {
      classes[match[1]!] = {
        for (final name in RegExp(r'this\._?(\w+)').allMatches(match[2]!))
          name[1]!,
      };
    }
  }
  // Worked out from a scale, not given by a theme.
  classes.remove('ShellSpace');
  // Which of a theme's two it is, not a colour to give.
  classes['ShellColorScheme']!.remove('brightness');
  return classes;
}

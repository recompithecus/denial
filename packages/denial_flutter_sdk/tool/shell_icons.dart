// Moves the shell's icons onto the theme: `Icon(` becomes `ShellIcon(`, with
// its import, and a drawing that stands for two things is named by the one it
// stands for there. Safe to run again: it changes only what is new, so run it
// after every merge of upstream.
//
//   dart packages/denial_flutter_sdk/tool/shell_icons.dart [--check] [REPO]
//
// In the folders of the lock and the keyboard it becomes `ShellBuiltInIcon(`:
// no theme draws a control that unlocks, types or confirms who someone is.
//
// What a single tap deletes or removes ([removals], [removers]) is one too.
//
// It leaves for a person, and says so with exit code 1: an `Icons.x` that no
// line of shell_icon_meanings.dart gives a meaning, a glyph painted by hand,
// a place in [twins] that upstream has moved, and an icon that a theme draws
// on the lock or the keyboard and [informs] does not name. --check changes
// nothing and also fails on what it would change;
// test/shell_icons_tool_test.dart runs it so.
import 'dart:io';

/// Where the shell draws icons.
const roots = [
  'packages/denial_flutter_sdk/lib',
  'plugins/denial_desktop/lib',
  'plugins/denial_launcher/lib',
  'plugins/denial_top_bar/lib',
];

/// The icons' own files.
const _own = 'packages/denial_flutter_sdk/lib/src/icons/';
const _table = '${_own}shell_icon_meanings.dart';

/// The control that no theme draws: its `Icon(` is the point of it.
const _control =
    'packages/denial_flutter_sdk/lib/src/theme/shell_built_in_icon.dart';
const _import = "import 'package:denial_flutter_sdk/shell_icons.dart';";

/// Files that read a glyph out of its font and ask the theme first.
const _painters = {
  'plugins/denial_desktop/lib/src/widgets/shade/liquid_range_bar.dart',
  'plugins/denial_desktop/lib/src/widgets/shade/liquid_range_bar_painter.dart',
};

/// One of Denial's drawings where it does not mean what it means elsewhere:
/// the file, what stands before it there, its name and its twin's.
typedef Twin = ({String file, String before, String icon, String twin});

const _src = 'plugins/denial_desktop/lib/src';
const List<Twin> twins = [
  (
    file: '$_src/desktop/desktop_dashboard_power_modes.dart',
    before: 'semanticLabel: l10n.desktopPboSilent, icon: ',
    icon: 'bedtime_rounded',
    twin: 'powerQuiet',
  ),
  (
    file: '$_src/wallpaper/widgets/wallpaper_pagination_controls.dart',
    before: "key: const ValueKey('wallpaper-next-page'), icon: ",
    icon: 'chevron_right_rounded',
    twin: 'nextPage',
  ),
  (
    file: '$_src/widgets/lock/lock_screen_editor.dart',
    before: '_LockEditorButton( icon: ',
    icon: 'restart_alt_rounded',
    twin: 'reset',
  ),
  (
    file: '$_src/widgets/session/mobile_power_menu.dart',
    before: 'SessionPowerAction.restartDenial => ',
    icon: 'refresh_rounded',
    twin: 'restartShell',
  ),
  (
    file: '$_src/widgets/session/power_session_surface.dart',
    before: 'SessionPowerAction.restartDenial => ',
    icon: 'refresh_rounded',
    twin: 'restartShell',
  ),
];

/// Where the controls are that unlock, type or confirm who someone is. A
/// theme package never draws those: an icon here is a `ShellBuiltInIcon`,
/// unless it only informs beside words, and is named in [informs].
const builtIn = [
  '$_src/widgets/lock/',
  '$_src/widgets/osk/',
  '$_src/widgets/fingerprint_mark.dart',
];

/// The icons there that are no control's: how many in a file, and what. On a
/// surface under `ShellTrustedControls` they are Denial's own all the same.
const informs = <String, (int, String)>{
  '$_src/widgets/lock/lock_authentication_panels.dart': (
    2,
    'the lock beside "Unlock Denial", the finger beside "Not recognized"',
  ),
  '$_src/widgets/lock/lock_pin_frame.dart': (
    1,
    'the lock or SIM over the title',
  ),
  '$_src/widgets/lock/lock_screen_background.dart': (1, 'the load'),
  '$_src/widgets/lock/lock_screen_editor.dart': (
    3,
    'the editor of the lock, which the owner opens from inside',
  ),
  '$_src/widgets/lock/lock_screen_live_parts.dart': (
    1,
    'the person over "Welcome back"',
  ),
};

/// A tap that deletes or removes something at once, whose icon no theme
/// draws either: the file, and what stands before the icon there. In [flag]
/// the icon is drawn by a button that has others too, told by `removes`.
typedef Removal = ({String file, String before, String icon, bool flag});

const List<Removal> removals = [
  (
    file: '$_src/widgets/shade/mobile_notification_history_rows.dart',
    before: 'label: context.l10n.notificationsClearAll, icon: ',
    icon: 'clear_all_rounded',
    flag: true,
  ),
  (
    file: '$_src/widgets/notification_center.dart',
    before: 'label: l10n.notificationsClearAll, icon: ',
    icon: 'clear_all_rounded',
    flag: true,
  ),
  (
    file: '$_src/widgets/notification_card.dart',
    before: 'label: l10n.notificationDismiss, icon: ',
    icon: 'close_rounded',
    flag: true,
  ),
  (
    file: '$_src/widgets/mobile_notification_group.dart',
    before: 'label: context.l10n.notificationDismiss, icon: ',
    icon: 'close_rounded',
    flag: true,
  ),
  (
    file: '$_src/widgets/clipboard_history_card.dart',
    before: 'ShellBuiltInIcon( ',
    icon: 'close_rounded',
    flag: false,
  ),
  (
    file: '$_src/widgets/clipboard_tray_surface.dart',
    before: 'ShellBuiltInIcon( ',
    icon: 'clear_all_rounded',
    flag: false,
  ),
  (
    file: '$_src/launcher/widgets/home_resize_frame.dart',
    before: 'icon: ',
    icon: 'delete_outline_rounded',
    flag: true,
  ),
  (
    file: '$_src/launcher/widgets/home_page_editor.dart',
    before: 'ShellBuiltInIcon( ',
    icon: 'remove_rounded',
    flag: false,
  ),
];

/// The buttons and menus that pick by what a tap does, by the words that do.
const removers = <({String file, String words})>[
  (
    file: '$_src/widgets/shade/mobile_notification_history_rows.dart',
    words: 'removes ? ShellBuiltInIcon(',
  ),
  (
    file: '$_src/widgets/notification_center.dart',
    words: 'widget.removes ? ShellBuiltInIcon(',
  ),
  (
    file: '$_src/widgets/notification_card_controls.dart',
    words: 'widget.removes ? ShellBuiltInIcon(',
  ),
  (
    file: '$_src/launcher/widgets/home_resize_frame.dart',
    words: 'removes ? ShellBuiltInIcon(',
  ),
  (
    file: '$_src/launcher/widgets/home_app_menu_layer.dart',
    words:
        'final removes = row == _Row.removeFromFolder || row == '
        '_Row.removeFromHome || row == _Row.uninstall;',
  ),
  (
    file: '$_src/launcher/widgets/home_app_menu_layer.dart',
    words: 'icon: removes ? ShellBuiltInIcon(',
  ),
  (
    file: '$_src/launcher/widgets/home_app_menu_layer.dart',
    words: 'return row == _Row.uninstall ? ShellTrustedControls(',
  ),
];

/// Upstream's icons that no theme draws yet: they are Denial's own in every
/// theme. Each file may use those named, and no others.
const untold = {
  // The flashlight and the camera beside the lock's pill.
  '$_src/widgets/lock/lock_shortcuts.dart': {'photo_camera_rounded'},
  // The levels of calls, notifications and alarms.
  '$_src/widgets/shade/volume_detail_surface.dart': {
    'phone_disabled_rounded',
    'ring_volume_rounded',
    'notifications_rounded',
    'alarm_rounded',
  },
  '$_src/widgets/system_level_hud.dart': {'alarm_rounded'},
};

/// Upstream's files whose `Icon(` stays Material's.
const untouched = {'$_src/widgets/lock/lock_shortcuts.dart'};

final _themed = RegExp(
  r'(?<![\w.$])(?:ShellIcon|ShellMeaningIcon|ShellGlyphPlate|ShellIconScope)'
  r'(?=[(.])',
);
final _bare = RegExp(r'(?<![\w.$])Icon(?=\()');
final _named = RegExp(r'(?<![\w.$])Icons\.(\w+)');
final _part = RegExp(r"^part of '([^']+)';", multiLine: true);
final _firstImport = RegExp(r"^import '", multiLine: true);

/// [source] with comments and the text of strings blanked, so what is left
/// has its place and is code.
String codeOf(String source) {
  final code = source.split('');
  void blank(int from, int to) {
    for (var i = from; i < to && i < code.length; i++) {
      if (code[i] != '\n') code[i] = ' ';
    }
  }

  var at = 0;
  while (at < source.length) {
    if (source.startsWith('//', at)) {
      final end = source.indexOf('\n', at);
      blank(at, at = end < 0 ? source.length : end);
    } else if (source.startsWith('/*', at)) {
      final end = source.indexOf('*/', at + 2);
      blank(at, at = end < 0 ? source.length : end + 2);
    } else if (source[at] == "'" || source[at] == '"') {
      final quote = source.startsWith(source[at] * 3, at)
          ? source[at] * 3
          : source[at];
      final raw = at > 0 && source[at - 1] == 'r';
      var end = at + quote.length;
      while (end < source.length && !source.startsWith(quote, end)) {
        end += !raw && source[end] == r'\' ? 2 : 1;
      }
      blank(at + quote.length, end);
      at = end + quote.length;
    } else {
      at++;
    }
  }
  return code.join();
}

/// What a run found: the files as they should be, and what it cannot do.
typedef Outcome = ({Map<String, String> changed, List<String> left});

Outcome run(Directory repo) {
  String path(String name) => '${repo.path}/$name';
  final left = <String>[];
  final known = {
    for (final match in RegExp(
      r'\(Icons\.(\w+), ',
    ).allMatches(File(path(_table)).readAsStringSync()))
      match[1]!,
  };
  final before = <String, String>{
    for (final root in roots)
      for (final entry in Directory(path(root)).listSync(recursive: true))
        if (entry is File && entry.path.endsWith('.dart'))
          entry.path.substring(repo.path.length + 1): entry.readAsStringSync(),
  }..removeWhere((name, _) => name.startsWith(_own) || name == _control);
  final after = {...before};
  final libraries = <String>{};

  /// The file whose imports [name] uses.
  String library(String name) {
    final part = _part.firstMatch(after[name]!);
    if (part == null) return name;
    final folder = name.substring(0, name.lastIndexOf('/') + 1);
    return Uri.parse(folder).resolve(part[1]!).path;
  }

  for (final (:file, before: ahead, :icon, :twin) in twins) {
    final source = after[file];
    final words = ahead.trim().split(' ').map(RegExp.escape).join(r'\s+');
    RegExp at(String name) => RegExp('($words\\s*)${RegExp.escape(name)}\\b');
    if (source != null && at('Icons.$icon').hasMatch(source)) {
      after[file] = source.replaceFirstMapped(
        at('Icons.$icon'),
        (match) => '${match[1]}ShellIcons.$twin',
      );
      libraries.add(library(file));
    } else if (source == null || !at('ShellIcons.$twin').hasMatch(source)) {
      left.add('$file: "$ahead" no longer stands before Icons.$icon');
    }
  }

  // [words] with any space between them, or none beside a bracket.
  RegExp said(String words) =>
      RegExp(words.trim().split(' ').map(RegExp.escape).join(r'\s*'));
  for (final (:file, before: ahead, :icon, :flag) in removals) {
    final source = after[file];
    final places = source == null
        ? const <Match>[]
        : RegExp(
            '${said(ahead).pattern}\\s*Icons\\.$icon\\b,?(\\s*removes: true,)?',
          ).allMatches(source).toList();
    if (places.isEmpty || (flag && places.any((place) => place[1] == null))) {
      left.add(
        '$file: Icons.$icon removes something at one tap: it is a '
        'ShellBuiltInIcon, or its button has `removes: true`',
      );
    }
  }
  for (final (:file, :words) in removers) {
    if (!said(words).hasMatch(after[file] ?? '')) {
      left.add('$file: no longer says "$words" for what removes something');
    }
  }

  for (final name in before.keys) {
    var source = after[name]!;
    final code = codeOf(source);
    for (final match in _named.allMatches(code)) {
      if (!known.contains(match[1]) &&
          !(untold[name]?.contains(match[1]) ?? false)) {
        left.add('$name: Icons.${match[1]} has no meaning in $_table');
      }
    }
    if (code.contains('.codePoint') && !_painters.contains(name)) {
      left.add('$name: paints a glyph by hand; ask the theme for it first');
    }
    final own = builtIn.any(name.startsWith);
    if (own) {
      final themed = _themed.allMatches(code).length;
      final (most, _) = informs[name] ?? (0, '');
      if (themed > most) {
        left.add(
          '$name: a theme draws $themed icons and may draw $most; one of a '
          'control is a ShellBuiltInIcon, one that informs is in `informs`',
        );
      }
    }
    final bare = _bare.allMatches(code).toList();
    if (bare.isEmpty || untouched.contains(name)) continue;
    for (final match in bare.reversed) {
      source = source.replaceRange(
        match.start,
        match.end,
        own ? 'ShellBuiltInIcon' : 'ShellIcon',
      );
    }
    after[name] = source;
    if (!own) libraries.add(library(name));
  }

  for (final name in libraries) {
    final source = after[name];
    if (source == null) {
      left.add('$name: the library of a part is not there');
    } else if (!source.contains(_import) &&
        !source.contains("shell_icons.dart';")) {
      after[name] = source.replaceFirst(_firstImport, "$_import\nimport '");
    }
  }
  return (
    changed: {
      for (final name in after.keys)
        if (after[name] != before[name]) name: after[name]!,
    },
    left: left,
  );
}

void main(List<String> arguments) {
  final check = arguments.contains('--check');
  final folders = arguments.where((word) => !word.startsWith('-'));
  final repo = Directory(folders.firstOrNull ?? '.').absolute;
  final (:changed, :left) = run(Directory(repo.resolveSymbolicLinksSync()));
  for (final MapEntry(key: name, value: source) in changed.entries) {
    stdout.writeln(check ? 'would change $name' : 'changed $name');
    if (!check) File('${repo.path}/$name').writeAsStringSync(source);
  }
  if (!check && changed.isNotEmpty) {
    // Longer names wrap where the short ones did not.
    final format = Process.runSync(Platform.resolvedExecutable, [
      'format',
      for (final name in changed.keys) '${repo.path}/$name',
    ]);
    if (format.exitCode != 0) left.add('dart format: ${format.stderr}');
  }
  left.forEach(stderr.writeln);
  if (left.isNotEmpty || (check && changed.isNotEmpty)) exitCode = 1;
}

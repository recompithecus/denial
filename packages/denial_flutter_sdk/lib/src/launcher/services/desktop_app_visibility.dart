import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../models/desktop_app.dart';
import '../runtime_paths.dart';

/// How an app was hidden, so that Undo can put back what was there.
@immutable
class DesktopAppHiding {
  const DesktopAppHiding._(this.path, {this.previousText, this.previousLink});

  /// The user's desktop entry that hides the app.
  final String path;

  /// What [path] held before, or where it linked to; neither when it was
  /// written to hide the app.
  final String? previousText;
  final String? previousLink;
}

/// Hides apps from home and the launcher the way the desktop-entry
/// specification lets a user: an entry of the same ID in the user's
/// applications folder, which comes before the system's, with
/// `NoDisplay=true`. System files are never written.
///
/// An app whose entry is already in the user's folder, as Droidloom's are,
/// is hidden in that entry; Undo writes back what it held.
class DesktopAppVisibility {
  const DesktopAppVisibility({required this._paths});

  final RuntimePaths _paths;

  /// Marks an entry Denial hid, so a person or a later tool can tell it
  /// from one that was hidden from the start.
  static const String hiddenKey = 'X-Denial-Hidden';

  String get _userApplications => p.join(_paths.dataHome, 'applications');

  Future<DesktopAppHiding> hide(DesktopApp app) async {
    // The user's own entry for this ID, wherever in their folder it is.
    final own = p.isWithin(_userApplications, app.desktopPath);
    final target = own ? app.desktopPath : p.join(_userApplications, app.id);
    final file = File(target);
    String? previousText;
    String? previousLink;
    final String source;
    if (await FileSystemEntity.isLink(target)) {
      previousLink = await Link(target).target();
      source = await file.readAsString();
    } else if (await file.exists()) {
      previousText = await file.readAsString();
      source = previousText;
    } else {
      source = await File(app.desktopPath).readAsString();
    }
    await Directory(p.dirname(target)).create(recursive: true);
    await _replace(target, hiddenEntry(source));
    return DesktopAppHiding._(
      target,
      previousText: previousText,
      previousLink: previousLink,
    );
  }

  Future<void> undo(DesktopAppHiding hiding) async {
    if (hiding.previousLink case final link?) {
      await File(hiding.path).delete();
      await Link(hiding.path).create(link);
    } else if (hiding.previousText case final text?) {
      await _replace(hiding.path, text);
    } else if (await File(hiding.path).exists()) {
      await File(hiding.path).delete();
    }
  }

  /// [entry] with `NoDisplay=true` and [hiddenKey] at the top of its
  /// `[Desktop Entry]` group, in place of any `NoDisplay` it had.
  static String hiddenEntry(String entry) {
    final lines = entry.split('\n');
    final out = <String>[];
    var inEntry = false;
    var found = false;
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.startsWith('[') && trimmed.endsWith(']')) {
        inEntry = trimmed == '[Desktop Entry]';
        out.add(line);
        if (inEntry && !found) {
          found = true;
          out
            ..add('NoDisplay=true')
            ..add('$hiddenKey=true');
        }
        continue;
      }
      if (inEntry &&
          (trimmed.startsWith('NoDisplay=') ||
              trimmed.startsWith('$hiddenKey='))) {
        continue;
      }
      out.add(line);
    }
    if (!found) {
      throw const FormatException('No [Desktop Entry] group');
    }
    return out.join('\n');
  }

  /// Writes [text] to [path] in one step: the watcher sees a whole entry.
  static Future<void> _replace(String path, String text) async {
    final temporary = File('$path.denial-tmp');
    await temporary.writeAsString(text, flush: true);
    await temporary.rename(path);
  }
}

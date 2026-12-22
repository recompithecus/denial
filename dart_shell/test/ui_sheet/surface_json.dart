// The phone's surfaces a theme restyles (home, lock, notification cards) as
// JSON for the UI sheet: their text styles and weights, so the sheet counts
// every weight a theme uses, not only its type scale's.
import 'package:denial_flutter_sdk/theme.dart';
import 'package:flutter/painting.dart';

import 'token_json.dart';

Map<String, Object?> _weight(FontWeight weight) => {'weight': weight.value};

Map<String, Object?> surfacesJson(ShellDesignTokens tokens) {
  final home = tokens.home;
  final lock = tokens.lock;
  final cards = tokens.notifications;
  return {
    'home': {
      'label': textStyle(home.label),
      'drawerField': textStyle(home.drawer.fieldText),
      'drawerPlaceholder': _weight(home.drawer.placeholderWeight),
      'drawerEmpty': textStyle(home.drawer.emptyText),
      'folderTitle': textStyle(home.folder.title),
      'holdMenuRow': textStyle(home.holdMenu.rowText),
      'editorDetail': textStyle(home.editor.detail),
    },
    'lock': {
      'title': textStyle(lock.title),
      'message': textStyle(lock.message),
      'digit': _weight(lock.digitWeight),
      'letters': _weight(lock.lettersWeight),
      'textKey': textStyle(lock.textKey),
      'link': textStyle(lock.link),
      'hint': textStyle(lock.hintText),
    },
    'notifications': {
      'groupHeader': {
        'size': cards.groupHeaderFontSize,
        'weight': cards.groupHeaderWeight.value,
      },
      'title': {
        'size': cards.titleFontSize,
        'weight': cards.titleWeight.value,
        'height': cards.titleHeight,
      },
      'body': {
        'size': cards.bodyFontSize,
        'weight': FontWeight.w400.value,
        'height': cards.bodyHeight,
      },
      'groupLine': _weight(cards.groupLineSummaryWeight),
      'action': {
        'size': cards.actionFontSize,
        'weight': cards.actionWeight.value,
        'radius': cards.actionRadius,
        'height': cards.actionHeight,
      },
      'inset': {
        'horizontal': cards.horizontalContentInset,
        'vertical': cards.verticalContentInset,
      },
    },
  };
}

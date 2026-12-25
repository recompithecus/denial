// 05 Components: real renders of the real widgets. Shell widgets are
// Flutter renders (dart_shell/test/ui_sheet); Settings' are stills of the
// GPUI app in a headless compositor. Nothing here is drawn in CSS.
import 'data.dart';
import 'html.dart';

typedef Part = ({String id, String title, String shows});

/// The components the sheet asks for, in its order, with what each render
/// shows. A part with no render is listed as missing, never imitated.
const List<Part> shellParts = [
  (
    id: 'quick-tiles',
    title: 'Quick tiles',
    shows: 'Wi-Fi and the flashlight on, Bluetooth and airplane mode off.',
  ),
  (
    id: 'brightness-bar',
    title: 'Level bar',
    shows: 'The shade\'s brightness bar at 60 %.',
  ),
  (
    id: 'shade-actions',
    title: 'Round buttons',
    shows: 'The shade\'s Settings, Edit and Power buttons.',
  ),
  (
    id: 'app-menu',
    title: 'Menu at a row',
    shows: 'The launcher\'s app menu, App info under the pointer.',
  ),
  (
    id: 'app-menu-armed',
    title: 'Armed destructive row',
    shows: 'The same menu after one click on Uninstall.',
  ),
  (
    id: 'undo-bar',
    title: 'Undo bar',
    shows: 'A transient with the one recovery action.',
  ),
  (
    id: 'notification',
    title: 'Notification card',
    shows: 'A message as the phone\'s heads-up card.',
  ),
  (
    id: 'notification-desk',
    title: 'Notification, desk',
    shows: 'The same message as the desk\'s card.',
  ),
];

/// Components the brief lists, and where a render of each would come from.
const Map<String, String> wanted = {
  'Row': 'settings',
  'Switch, whole-track accent': 'settings',
  'Segmented choice': 'settings',
  'Text field': 'settings',
  'Pill or chip': '',
  'Button tiers': '',
  'Sheet with grab handle': '',
};

String _images(
  SheetData data,
  String component,
  Json Function(String) info,
  String dir,
  List<String> names,
) {
  return names.map((name) {
    final i = info(name);
    final theme = themeName(i['theme'] as String? ?? '');
    return '<span class="frame" data-theme="${esc(i['theme'])}" '
        'data-appearance="${esc(i['appearance'])}" '
        'style="--fw:${n(num_(i['width']))}px">'
        '<img src="$dir/${esc(name)}.png" '
        'width="${n(num_(i['width']))}" height="${n(num_(i['height']))}" '
        'alt="${esc(component)}, ${esc(theme)}, ${esc(i['appearance'])}">'
        '<span class="frame-name">${esc(theme)}</span></span>';
  }).join();
}

String _figure(SheetData data, Part part) {
  final names =
      data.renders.keys
          .where((name) => name.startsWith('${part.id}--'))
          .toList()
        ..sort();
  if (names.isEmpty) return '';
  final width = names.map((n) => num_(data.renderInfo(n)['width'])).first;
  return '''
<figure class="render" style="--w:${n(width)}px">
  <div class="frames">${_images(data, part.title, data.renderInfo, 'renders', names)}</div>
  <figcaption><span class="title">${esc(part.title)}</span> ${esc(part.shows)} <span class="kind">Flutter render</span></figcaption>
</figure>''';
}

String _stills(SheetData data) {
  final pages = <String, List<String>>{};
  for (final name in data.stills.keys) {
    pages
        .putIfAbsent(data.stillInfo(name)['page'] as String, () => [])
        .add(name);
  }
  if (pages.isEmpty) return '';
  return pages.entries.map((page) {
    final info = data.stillInfo(page.value.first);
    return '''
<figure class="render still${num_(info['width']) > 600 ? ' wide' : ''}" style="--w:${n(num_(info['width']))}px">
  <div class="frames">${_images(data, info['title'] as String, data.stillInfo, 'stills', page.value..sort())}</div>
  <figcaption><span class="title">Settings: ${esc(info['title'])}</span> ${esc(info['shows'])} Values are Settings' own defaults: no Denial session runs where it is drawn. <span class="kind">GPUI still</span></figcaption>
</figure>''';
  }).join();
}

String componentsSection(SheetData data) {
  final shellFigures = shellParts.map((p) => _figure(data, p)).join();
  final stills = _stills(data);
  final covered = data.stills.values
      .expand((v) => (obj(v)['covers'] as List? ?? const []).cast<String>())
      .toSet();
  final missing = wanted.keys.where((k) => !covered.contains(k)).toList();
  return card(
    number: '05',
    title: 'Components',
    id: 'components',
    span: 'wide',
    body:
        '''
<p class="lede">Every picture here is the real widget drawn by its own code under each theme, at 1 lp to 1 pixel (smaller only where two must fit side by side), under your saved layer. Switch the theme or the appearance above to compare.</p>
<p class="small">${accentNote(data)}</p>
<div class="renders">$shellFigures$stills</div>
${missing.isEmpty ? '' : '<p class="small missing">Not rendered yet: ${esc(missing.join(', '))}. The shell has no such widget of its own${stills.isEmpty ? ', and the Settings stills did not run' : ''}; the sheet leaves them out rather than draw an imitation.</p>'}''',
    source:
        'Shell: <code>dart_shell/test/ui_sheet/ui_sheet_renders_test.dart</code> at denial ${esc(data.source('denial'))}. Settings: <code>tools/ui-sheet/stills.sh</code> on nutus ${esc(data.source('nutus'))}.',
  );
}

/// Where each theme puts the accent the renders are drawn with, from its
/// `accentFills` token, so a grey bar is read as the theme's choice.
String accentNote(SheetData data) {
  final accent = data.user['customAccentColor'] ?? '?';
  final parts = data.ids.map((id) {
    final fills = obj(data.shellTheme(id)['states'])['accentFills'] == true;
    return fills
        ? '${themeName(id)} fills a tile that is on and the level bar with it'
        : '${themeName(id)} lights only the glyph of a tile that is on, '
              'and draws the level bar in ink';
  });
  return 'Drawn with your saved accent '
      '<span class="dot" style="background:${esc(accent)}"></span>${esc(accent)}. '
      '${esc(parts.join('; '))}. Other accents appear in 04 as values, not renders.';
}

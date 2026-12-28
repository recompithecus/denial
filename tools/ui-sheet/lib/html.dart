// Small HTML helpers: escaping and the few repeated structures the sections
// share (a card, a theme pair, a value line).

String esc(Object? value) => '$value'
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// A number as the sheet writes it: no trailing zeros, at most 2 decimals.
String n(num value) {
  if (value == value.roundToDouble()) return value.round().toString();
  final fixed = value.toStringAsFixed(2);
  return fixed
      .replaceFirst(RegExp(r'0+$'), '')
      .replaceFirst(RegExp(r'\.$'), '');
}

/// The names the sheet shows for the themes' ids.
const Map<String, String> themeNames = {
  'denial': 'Denial',
  'design-language': 'Design language',
};

String themeName(String id) => themeNames[id] ?? id;

/// One numbered section card.
String card({
  required String number,
  required String title,
  required String body,
  required String source,
  String span = '',
  String id = '',
}) =>
    '''
<section class="card $span" id="${esc(id)}" aria-labelledby="h-$number">
  <h2 id="h-$number"><span class="index">$number</span>${esc(title)}</h2>
  $body
  <p class="source">$source</p>
</section>''';

/// One block per theme, shown side by side, stacked, or one at a time by
/// the theme switch.
String pair(
  List<String> ids,
  String Function(String id) build, {
  String cls = '',
}) =>
    '''
<div class="pair $cls">
${ids.map((id) => '<div class="side" data-theme="${esc(id)}"><p class="side-name">${esc(themeName(id))}</p>${build(id)}</div>').join('\n')}
</div>''';

/// A label and its value on one line; the value in tabular figures.
String kv(String label, String value, {String note = ''}) =>
    '<div class="kv"><span class="k">${esc(label)}</span>'
    '<span class="v">${esc(value)}</span>'
    '${note.isEmpty ? '' : '<span class="note">${esc(note)}</span>'}</div>';

String code(String path) => '<code>${esc(path)}</code>';

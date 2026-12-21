// Rules card 04 Colour: the design-language theme's neutrals for dark and
// light, the contrast they reach, what derives from your accent, and every
// preset Settings offers, with the floor and the chroma cap.
import 'color.dart';
import 'data.dart';
import 'html.dart';
import 'sections_colour.dart' show chromaCap;
import 'rules_kit.dart';

/// A chroma over the spec's cap, compared as the sheet writes it (two decimals).
bool _over(num chroma) => (chroma * 100).round() / 100 > chromaCap;

String _swatches(Dl dl, String scheme) {
  final t = dl.tiers(scheme), raw = dl.raw(scheme);
  final cells = [
    ('ground', t['ground'], 'window and sheet'),
    ('tier 1', t['tier1'], 'groups; keys that act'),
    ('tier 2', t['tier2'], 'controls; keys that type; pressed'),
    (
      'panel',
      dl.panelBottom(scheme),
      'floating panels, from ${t['ground']} at the top',
    ),
    ('ink', raw['textPrimary'], 'text'),
    ('ink 2', raw['textSecondary'], 'glyphs, values'),
    ('ink 3', raw['textTertiary'], 'details, labels'),
  ];
  return '<div class="swatches"><p class="swname">${scheme == 'dark' ? 'Dark' : 'Light'}</p>${cells.map((c) => '<div class="swatch"><i style="background:${c.$2}"></i><b>${c.$1}</b><code>${c.$2}</code><small>${esc(c.$3)}</small></div>').join()}</div>';
}

String _matrix(Dl dl, String scheme) {
  final t = dl.tiers(scheme), raw = dl.raw(scheme);
  final you = dl.accents(scheme).first;
  final bgs = [
    t['ground'],
    t['tier1'],
    t['tier2'],
    dl.panelBottom(scheme),
  ].map((h) => Rgba.hex(h as String)).toList();
  final fgs = [
    ('ink', raw['textPrimary'] as String),
    ('ink 2', raw['textSecondary'] as String),
    ('ink 3', raw['textTertiary'] as String),
    ('accent', you['accent'] as String),
  ];
  final rows = fgs.map((f) {
    final cells = bgs.map((b) {
      final r = contrast(Rgba.hex(f.$2), b);
      return '<td class="${r >= dl.floor ? '' : 'low'}">${r.toStringAsFixed(1)}</td>';
    }).join();
    return '<tr><td><i class="dot" style="background:${f.$2}"></i>${f.$1}</td>$cells</tr>';
  }).join();
  return '''
<div class="tablewrap appearance" data-appearance="$scheme"><table class="ratios">
<tr><th>${scheme == 'dark' ? 'Dark' : 'Light'}</th><th>ground</th><th>tier 1</th><th>tier 2</th><th>panel</th></tr>
$rows
<tr><td><i class="dot" style="background:${you['onAccent']}"></i>knob on accent</td><td colspan="4">${n1(num_(you['onAccentContrast']))} : 1 (${you['onAccent']})</td></tr>
<tr><td><i class="dot" style="background:#d2453b"></i>white on destructive</td><td colspan="4">${contrast(Rgba.hex('#ffffff'), Rgba.hex('#d2453b')).toStringAsFixed(1)} : 1 on ${unexported('#d2453b')}, only on an armed row</td></tr>
</table></div>''';
}

String _presets(Dl dl, String scheme) {
  final shell = dl.accents(scheme).skip(1).toList();
  final app = dl.appAccents(scheme).skip(1).toList();
  final items = [
    for (var i = 0; i < shell.length; i++)
      (shell[i], i < app.length ? num_(app[i]['chroma']) : double.nan),
  ];
  final over = items
      .where((p) => _over(p.$2))
      .map((p) => p.$1['name'])
      .toList();
  final cells = items.map((p) {
    final a = p.$1;
    final moved = a['moved'] == true ? ', moved from ${a['chosen']}' : '';
    return '<div class="preset${_over(p.$2) ? ' strong' : ''}"><i style="background:${a['accent']}"></i>'
        '<b>${esc(a['name'])}</b><code>${a['accent']}</code>'
        '<small>${n1(num_(a['onTier2']))} : 1 · knob ${n1(num_(a['onAccentContrast']))} · chroma ${p.$2.toStringAsFixed(2)}${esc(moved)}</small></div>';
  }).join();
  return '''
<div class="appearance" data-appearance="$scheme">
<div class="presets">$cells</div>
<p class="fine">All ${items.length} pass the floor on tier 2 ${dl.tiers(scheme)['tier2']}. ${over.length} are stronger than chroma $chromaCap: ${esc(over.join(', '))}.</p>
</div>''';
}

String colourCard(Dl dl) {
  final you = dl.accents('dark').first;
  final roles =
      '''
<div class="tablewrap"><table class="ratios roles"><tr><th>From the accent</th><th>How</th></tr>
<tr><td><span class="miniswitch"><i></i></span>switch track</td><td>the accent, only while on</td></tr>
<tr><td>knob</td><td>onAccent: same hue, ≥ ${n(dl.floor)} : 1 on the accent</td></tr>
<tr><td>Shift arrow, on</td><td>the accent, filled; the key keeps its tier</td></tr>
<tr><td class="undo">Undo</td><td>accent text, ${dl.weights['medium']}</td></tr>
<tr><td>focused window’s border</td><td>the accent (Denial)</td></tr></table></div>''';
  return ruleCard(
    '04',
    'Colour',
    'Cool neutrals from ShellColorScheme, opaque. Tone separates surfaces. The accent marks a state that is on, '
        'and the one Undo. Floor: the accent ≥ ${n(dl.floor)} : 1 on tier 2, the lightest surface under it; '
        'its knob ≥ ${n(dl.floor)} : 1 on the accent. A colour under the floor keeps its hue and moves in tone until it passes. '
        'Your accent: ${you['chosen']}.',
    '''
${_swatches(dl, 'dark')}${_swatches(dl, 'light')}
<div class="split">${_matrix(dl, 'dark')}${_matrix(dl, 'light')}$roles</div>
<h3>Accent presets in Settings, as this appearance draws them</h3>
${_presets(dl, 'dark')}${_presets(dl, 'light')}''',
    wide: true,
    source:
        'From ShellColorScheme, ShellAccentRule and Settings\' ACCENTS (chroma from denial_look). '
        'Contrast computed here from the exported hex values. The switch above follows the page’s Dark / Light.',
  );
}

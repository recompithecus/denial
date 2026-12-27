// 04 Colour: the neutral tiers and inks of both appearances, the accent
// each theme derives from your colour and Settings' presets, and the state
// fills. Contrast ratios are computed here from the exported values.
import 'color.dart';
import 'data.dart';
import 'html.dart';

/// The spec's cap on a preset's strength (the design language spec, Accent). No
/// token holds it: the sheet checks the presets against the spec's number.
const double chromaCap = 0.26;

String _swatch(String label, String hex, Rgba ground, {String note = ''}) {
  final c = Rgba.hex(hex);
  final alpha = c.a < 1 ? '${(c.a * 100).round()} % opaque' : 'opaque';
  return '''
<div class="swatch">
  <span class="chip-fill checker"><span style="background:${c.css}"></span></span>
  <span class="k">${esc(label)}</span><span class="v">${esc(c.css)}</span>
  <span class="note">${esc(note.isEmpty ? alpha : '$alpha, $note')}</span>
</div>''';
}

String _inks(Json raw, Json tiers) {
  final ground = Rgba.hex(tiers['ground'] as String).withAlpha(1);
  final rows = <String>[];
  for (final (name, key) in [
    ('ink', 'textPrimary'),
    ('ink2', 'textSecondary'),
    ('ink3', 'textTertiary'),
  ]) {
    final ink = Rgba.hex(raw[key] as String);
    final cells = ['ground', 'tier1', 'tier2'].map((tier) {
      final under = Rgba.hex(tiers[tier] as String).over(ground);
      return '<td style="background:${under.css};color:${ink.css}">'
          '${ratio(contrast(ink, under))}</td>';
    }).join();
    rows.add(
      '<tr><th>$name <span class="note block">${ink.css}</span></th>$cells</tr>',
    );
  }
  return '''
<div class="scroll-x"><table class="contrast">
<thead><tr><th>Ink on</th><th>ground</th><th>tier 1</th><th>tier 2</th></tr></thead>
<tbody>${rows.join()}</tbody>
</table></div>''';
}

String _neutrals(SheetData data, String id) {
  final t = data.shellTheme(id);
  final colors = obj(t['colors']);
  return ['dark', 'light'].map((appearance) {
    final c = obj(colors[appearance]);
    final tiers = obj(c['tiers']);
    final raw = obj(c['raw']);
    final ground = Rgba.hex(tiers['ground'] as String).withAlpha(1);
    return '''
<div class="appearance" data-appearance="$appearance">
<p class="label">${appearance == 'dark' ? 'Dark' : 'Light'}</p>
${_swatch('ground', tiers['ground'] as String, ground)}
${_swatch('tier 1', tiers['tier1'] as String, ground)}
${_swatch('tier 2', tiers['tier2'] as String, ground)}
${_swatch('hairline', raw['hairline'] as String, ground)}
${_inks(raw, tiers)}
</div>''';
  }).join();
}

String _accentRows(SheetData data, String id) {
  final t = data.shellTheme(id);
  final accents = obj(t['accents']);
  final dark = list(accents['dark']);
  final light = list(accents['light']);
  final rule = num_(obj(t['accentRule'])['contrast']);
  final rows = <String>[];
  for (var i = 0; i < dark.length; i++) {
    final d = dark[i];
    final l = i < light.length ? light[i] : <String, dynamic>{};
    final chosen = Rgba.hex(d['chosen'] as String);
    final strong = overCap(chosen);
    String cell(Json a) {
      final onTier2 = num_(a['onTier2']);
      final fails = onTier2 < 4.5;
      return '<td><span class="dot" style="background:${esc(a['accent'])}"></span>'
          '<span class="v">${esc(a['accent'])}</span>'
          '${a['moved'] == true ? '<span class="note">moved</span>' : ''}</td>'
          '<td class="${fails ? 'fails' : ''}">${ratio(onTier2)}</td>'
          '<td>${ratio(num_(a['onAccentContrast']))}</td>';
    }

    rows.add('''
<tr class="${i == 0 ? 'yours' : ''}">
<th><span class="dot" style="background:${chosen.css}"></span>${esc(d['name'])}</th>
<td class="${strong ? 'fails' : ''}">${n(chosen.chroma)}</td>
${cell(d)}${cell(l)}
</tr>''');
  }
  return '''
<p class="small">${rule > 0 ? 'The accent is moved in tone until it reaches ${n(rule)} : 1 on tier 2; the knob too.' : 'The chosen colour is used as it is, with a black or white knob.'}</p>
<div class="scroll-x"><table class="accents">
<thead><tr><th>Colour</th><th>Chroma</th><th>Dark</th><th>on tier 2</th><th>knob</th><th>Light</th><th>on tier 2</th><th>knob</th></tr></thead>
<tbody>${rows.join()}</tbody>
</table></div>''';
}

/// The apps' state fills, resolved on the theme's dark palette over tier 1.
String _states(SheetData data, String id) {
  final shell = obj(data.shellTheme(id)['states']);
  final app = data.appTheme(id);
  if (app.isEmpty) return '';
  final palette = obj(obj(app['palettes'])['dark']);
  final raised = Rgba.hex(palette['raised'] as String);
  Rgba resolve(Json fill) => switch (fill['kind']) {
    'ink' => Rgba.hex(
      palette['foreground'] as String,
    ).withAlpha(num_(fill['alpha'])).over(raised),
    'secondary' => Rgba.hex(palette['secondary'] as String),
    'tier' => Rgba.hex(
      palette[switch (fill['tier']) {
            'canvas' => 'canvas',
            'raised' => 'raised',
            _ => 'control',
          }]
          as String,
    ),
    'accent' => Rgba.hex(
      list(obj(app['accents'])['dark']).first['accent'] as String,
    ),
    _ => raised,
  };
  String describe(Json fill) => switch (fill['kind']) {
    'ink' => 'ink at ${n(num_(fill['alpha']) * 100)} %',
    'tier' => fill['tier'] == 'control' ? 'tier 2' : '${fill['tier']}',
    'accent' => 'the accent',
    'clear' => 'nothing',
    _ => '${fill['kind']}',
  };
  final states = obj(app['states']);
  final rows = [
    for (final key in [
      'pressed',
      'hover',
      'selected',
      'picked',
      'quantity',
      'control',
      'veil',
    ])
      '''
<div class="swatch">
  <span class="chip-fill" style="background:${raised.css}"><span style="background:${resolve(obj(states[key])).css}"></span></span>
  <span class="k">$key</span><span class="v">${esc(describe(obj(states[key])))}</span>
</div>''',
  ].join();
  return '''
<p class="label">States, on tier 1</p>
$rows
<div class="facts">
${kv('Press steps a tier up', shell['pressTier'] == true ? 'yes' : 'no', note: 'else ink at ${n(num_(shell['veil']) * 100)} %')}
${kv('Scrim', '${n(num_(shell['scrim']) * 100)} % black')}
${kv('Disabled', '${n(num_(states['disabled']) * 100)} % opacity')}
</div>''';
}

String colourSection(SheetData data) => card(
  number: '04',
  title: 'Colour',
  id: 'colour',
  span: 'wide',
  body:
      '''
<p class="lede">Neutral tiers and inks for dark and light, the accent each theme makes of your colour and of Settings' presets, and the fills that mark a state. A chroma over ${n(chromaCap)} is the spec's "saturated"; a contrast under 4.5 : 1 fails the floor.</p>
${pair(data.ids, (id) => '<div class="neutrals">${_neutrals(data, id)}</div>${_states(data, id)}')}
<h3>Accent</h3>
${pair(data.ids, (id) => _accentRows(data, id), cls: 'stacked')}''',
  source:
      'From <code>ShellColorScheme</code>, <code>ShellAccentRule</code> and <code>ShellStateStyle</code> at denial ${esc(data.source('denial'))}; presets and state fills from Settings\' <code>ACCENTS</code> and <code>denial_look::theme::States</code> at nutus ${esc(data.source('nutus'))}.',
);

/// Whether [colour] is stronger than the cap, at the two decimals the spec
/// gives its chromas in.
bool overCap(Rgba colour) => (colour.chroma * 100).round() / 100 > chromaCap;

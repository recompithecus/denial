// Rules cards 05 Icons, 06 Motion, 07 Themes and 08 Do not.
import 'data.dart';
import 'html.dart';
import 'rules_glyphs.dart';
import 'rules_kit.dart';

String glyph(String name, {String cls = 'ig'}) =>
    '<svg class="$cls" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.75" '
    'stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">${lucide[name] ?? ''}</svg>';

String _osk(String name) {
  final parts = oskGlyphs[name]!.map((p) {
    final fill = p.$2 ? 'var(--accent)' : 'none';
    final stroke = p.$2 ? 'var(--accent)' : 'currentColor';
    return '<path d="${p.$1}" fill="$fill" stroke="$stroke"/>';
  }).join();
  return '<svg class="kg" viewBox="0 0 24 24" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">$parts</svg>';
}

const _icons = [
  'wifi',
  'bluetooth',
  'sun',
  'power',
  'lock',
  'bell',
  'palette',
  'puzzle',
  'search',
  'chevron-right',
  'arrow-left',
  'info',
];

String iconsCard(Dl dl) {
  const k = 8, s = 24 * k;
  final grid = StringBuffer();
  for (var i = 0; i <= 24; i++) {
    grid.write(
      '<line x1="${i * k}" y1="0" x2="${i * k}" y2="$s"/><line x1="0" y1="${i * k}" x2="$s" y2="${i * k}"/>',
    );
  }
  final big =
      '<svg class="igrid" width="$s" height="$s" viewBox="0 0 $s $s"><g class="gl">$grid</g>'
      '<rect class="key" x="${2 * k}" y="${2 * k}" width="${20 * k}" height="${20 * k}"/>'
      '<g transform="scale($k)" fill="none" stroke="currentColor" stroke-width="1.75" stroke-linecap="round" stroke-linejoin="round">${lucide['sun']}</g></svg>';
  String row(double size) =>
      '<div class="irow"><small>${n(size)} lp</small>${_icons.map((g) => '<span style="width:${n(size)}px;height:${n(size)}px">${glyph(g)}</span>').join()}</div>';
  final keys = oskGlyphs.keys
      .map((g) => '<span class="ikey">${_osk(g)}<small>$g</small></span>')
      .join();
  final touch = dl.size('glyph', 'touch'),
      pointer = dl.size('glyph', 'pointer');
  return ruleCard(
    '05',
    'Icons',
    'One outline family on a 24-unit grid: stroke ${unexported('1.75')} units, round caps and joins, 2-unit keyline, '
        'no plates. A glyph fills only for a state that is on, in the accent. Words stay beside a glyph that would otherwise need a key.',
    '<div class="icons">$big<div class="icol">${row(touch)}${row(pointer)}<div class="keys">$keys</div>'
        '<p class="fine">Rows: ${n(touch)} on the phone, ${n(pointer)} on the desk, colour ink 2. Keys: ${unexported('24')} (≤ 0.68 of the key’s height). '
        'The keyboard draws its glyphs in code (osk_glyphs.dart, copied here); lucide stands in for the rest.</p></div></div>',
    source: 'Glyph sizes from denial_look (sizes.glyph); stroke and key size from osk_glyphs.dart, not exported.',
  );
}

String _durations(Dl dl) {
  final m = dl.motion;
  int ms(String k) => num_(m[k]).round();
  // Bars are shares of the longest duration, so they fit any width.
  final longest = ms('structural');
  String pct(int w) => '${n(w / longest * 100)}%';
  String bar(int w, {bool ghost = false}) =>
      '<i class="mbar${ghost ? ' ghost' : ''}" style="width:${pct(w)}"></i>';
  final rows = [
    (
      'press',
      '0 (≥ ${ms('pressHold')})',
      bar(ms('pressHold'), ghost: true),
      'press fills: at once, shown ≥ ${ms('pressHold')} ms',
    ),
    (
      'micro',
      '${ms('microIn')} / ${ms('microOut')}',
      '${bar(ms('microIn'))}${bar(ms('microOut'), ghost: true)}',
      'balloon on a key: ${ms('microIn')} in, ${ms('microOut')} out',
    ),
    (
      'quick',
      '${ms('quick')}',
      bar(ms('quick')),
      'pointer menu, scrim, page beside the list',
    ),
    ('settle', '${ms('settle')}', bar(ms('settle')), 'what closes or returns'),
    (
      'structural',
      '${ms('structural')}',
      '<span class="axis" style="width:100%"><i class="out" style="width:30%"></i><i class="in" style="left:20%;width:80%"></i></span>',
      'in and back: out by ${unexported('30 %')}, in from ${unexported('20 %')}',
    ),
  ];
  return '<div class="tablewrap"><table class="durs">${rows.map((r) => '<tr><td><b>${r.$1}</b></td><td>${r.$2}</td><td class="viz">${r.$3}</td><td>${r.$4}</td></tr>').join()}</table></div>';
}

String _spring(Dl dl) {
  final sp = dl.spring;
  final frames = (sp['frames60'] as List)
      .map((v) => (v as num).toDouble())
      .toList();
  const w = 420.0, h = 150.0;
  final total = (frames.length - 1) * 1000 / 60;
  double x(num at) => at / total * w;
  final pts = [
    for (var i = 0; i < frames.length; i++)
      '${n1(x(i * 1000 / 60))},${n1(h - frames[i] * (h - 20))}',
  ].join(' ');
  String mark(num t, String label) =>
      '<line x1="${n1(x(t))}" y1="0" x2="${n1(x(t))}" y2="$h"/><text x="${n1(x(t) + 4)}" y="${h - 4}">$label</text>';
  final t90 = num_(sp['ms90']), t99 = num_(sp['ms99']);
  return '<svg class="spring" viewBox="0 0 $w ${h + 4}" width="$w" height="${h + 4}"><g class="marks">'
      '${mark(t90, '90 % ${n(t90)} ms')}${mark(t99, '99 % ${n(t99)}')}</g><polyline points="$pts"/></svg>';
}

String _curve(String name, Json c) {
  final a = num_(c['a']), b = num_(c['b']), cc = num_(c['c']), d = num_(c['d']);
  return '<figure class="bez"><svg width="72" height="72" viewBox="-0.1 -0.1 1.2 1.2"><path d="M0 1 C${n(a)} ${n(1 - b)} ${n(cc)} ${n(1 - d)} 1 0"/></svg>'
      '<figcaption><b>$name</b><code>${n(a)}, ${n(b)}, ${n(cc)}, ${n(d)}</code></figcaption></figure>';
}

String motionCard(Dl dl) {
  final sp = dl.spring, curves = dl.data.curves;
  return ruleCard(
    '06',
    'Motion',
    'Five durations and one spring. Motion answers a finger, then settles; what the finger holds follows it 1:1. '
        'With Denial’s duration scale at 0 every move ends at once. No idle motion.',
    '''
${_durations(dl)}
<div class="split"><div><h3>Spring: Motion.snappy, k ${n(num_(sp['stiffness']))}, c ${n(num_(sp['damping']))} (ζ ${sp['zeta']})</h3>${_spring(dl)}
<p class="fine">Switch, segmented slab, a touch menu opening, a released edge pull. No overshoot. Sampled at 60 frames a second.</p></div>
<div><h3>Curves</h3><div class="bezs">${['emphasized', 'decelerate', 'accelerate', 'standard'].map((k) => _curve(k, obj(curves[k]))).join()}</div></div></div>''',
    source: 'From ShellMotionScale and Motion; spring sampled with Flutter’s SpringSimulation.',
  );
}

String _themeSaid(Json t) {
  final s = obj(t['states']);
  final m = obj(t['motion']);
  return [
    s['opaqueTiers'] == true ? 'opaque tiers' : 'see-through tiers',
    s['accentFills'] == true ? 'accent fills' : 'the accent only on what is on',
    m['liquid'] == true ? 'liquid effects' : 'no effects',
  ].join(', ');
}

String themesCard(Dl dl) {
  final rowFloor = num_(obj(obj(dl.app['space'])['rowFloor'])['touchLp']);
  final figs = dl.data.ids.map((id) {
    final t = dl.data.shellTheme(id);
    final tiers = obj(obj(obj(t['colors'])['dark'])['tiers']);
    final r = num_(obj(obj(t['touch'])['radius'])['base']);
    final bands = [
      'ground',
      'tier1',
      'tier2',
    ].map((k) => '<i style="background:${tiers[k]}"></i>').join();
    // Component rule 3: the theme's R, scaled from a row to the square.
    return '<figure class="thfig"><span class="tsw" style="border-radius:${n1(r * 96 / rowFloor)}px">$bands</span>'
        '<figcaption><b>${esc(themeName(id))}</b><span>${esc(_themeSaid(t))}</span></figcaption></figure>';
  }).join();
  return ruleCard(
    '07',
    'Themes',
    'Upstream’s look stays the default theme; this language is the theme Design language. A theme decides how things look; '
        'the user’s few choices hold over any theme. The picker is a choice list: a swatch of each theme’s surfaces, its name, where it comes from, and a check.',
    '''
<div class="thfigs">$figs</div>
<div class="split"><div class="tablewrap"><table><tr><th>The theme decides</th></tr>
<tr><td>neutrals, dark and light (both required)</td></tr><tr><td>face, type scale, the two weights</td></tr>
<tr><td>unit and spacing roles; R’s base</td></tr><tr><td>elevation, highlight shape, icons, motion</td></tr>
<tr><td>component shapes; the top bar’s strip and cards</td></tr><tr><td>its own options (Denial: glass)</td></tr><tr><td>a suggested accent</td></tr></table></div>
<div class="tablewrap"><table><tr><th>The user keeps</th></tr>
<tr><td>dark, light or no preference</td></tr><tr><td>the accent (the floor holds against the theme’s tier 2)</td></tr>
<tr><td>roundness (scales the theme’s R)</td></tr><tr><td>app size; a font, if picked</td></tr><tr><td>the animation duration scale</td></tr></table></div></div>''',
    wide: true,
    source:
        'Swatches: each theme’s dark ground, tier 1 and tier 2 from ShellColorScheme, cornered with its own R. '
        'Every theme in the catalog is shown.',
  );
}

const _dont = [
  (
    'Accent as a large fill',
    'T6',
    '<div class="dn-tiles"><i class="lav"><b>Wi-Fi</b><small>vrackie</small></i><i class="lav"><b>Bluetooth</b><small>On</small></i></div>',
  ),
  (
    'Caps accent labels and icon plates',
    'T11',
    '<div class="dn-grp"><b class="caps">CONNECTIONS</b><div class="dn-row"><i class="plate">@wifi</i><span>Wi-Fi</span></div></div>',
  ),
  (
    'Outline and shadow on cards in flow',
    'T10',
    '<div class="dn-card">Display<small>Brightness, appearance</small></div>',
  ),
  (
    'Bold everywhere',
    'T1',
    '<div class="dn-bold"><b>10:47 AM</b><b>Monday 14 December</b><b>Mobile data</b></div>',
  ),
  (
    'Content tighter at the top than at the sides',
    'review',
    '<div class="dn-tight"><i class="slab">Dark</i><i>Light</i><i>No preference</i></div>',
  ),
  (
    'A saturated corporate blue',
    'taste',
    '<div class="dn-blue"><i class="pill"></i><b>Undo</b></div>',
  ),
  (
    'A divider between every row',
    'T10',
    '<div class="dn-grp"><div class="dn-row">Screen timeout</div><hr><div class="dn-row">Refresh rate</div><hr><div class="dn-row">App size</div></div>',
  ),
  (
    'Two-tone clock, glass rims, liquid pours',
    'T3, T5, T12',
    '<div class="dn-clock"><b>10:</b><b class="dim">47</b></div>',
  ),
];

String dontCard() => ruleCard(
  '08',
  'Do not',
  'From the design audit of 18 Dec 2026 (its T numbers) and Simon’s review. Each is drawn as upstream does it; '
      'card 10 checks the same rules against every theme’s tokens.',
  '<div class="donts">${_dont.map((d) => '<figure class="dont"><div class="dn">${d.$3.replaceAll('@wifi', glyph('wifi'))}<i class="x"></i></div>'
      '<figcaption><b>${d.$1}</b><small>${d.$2}</small></figcaption></figure>').join()}</div>',
  wide: true,
);

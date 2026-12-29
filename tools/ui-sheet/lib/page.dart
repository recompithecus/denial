// The page around the sections: its own look is the design language's,
// read from the same export, so the sheet is drawn in what it documents.
import 'data.dart';
import 'html.dart';
import 'sections_colour.dart';
import 'sections_components.dart';
import 'sections_form.dart';
import 'sections_motion.dart';
import 'sections_rules.dart';

/// CSS custom properties from the design-language theme's tokens, for
/// [appearance].
String _vars(SheetData data, String appearance) {
  final t = data.shellTheme('design-language');
  final c = obj(obj(t['colors'])[appearance]);
  final tiers = obj(c['tiers']);
  final raw = obj(c['raw']);
  final accent = list(obj(t['accents'])[appearance]).first;
  final states = obj(t['states']);
  return [
    '--ground:${tiers['ground']}',
    '--tier1:${tiers['tier1']}',
    '--tier2:${tiers['tier2']}',
    '--ink:${raw['textPrimary']}',
    '--ink2:${raw['textSecondary']}',
    '--ink3:${raw['textTertiary']}',
    '--hairline:${raw['hairline']}',
    '--hairline-soft:${raw['hairlineSoft']}',
    '--panel-bottom:${(c['panelGradient'] as List).last}',
    '--float-shadow:${_floating(data)}',
    '--accent:${accent['accent']}',
    '--on-accent:${accent['onAccent']}',
    '--veil:color-mix(in srgb, ${raw['textPrimary']} ${n(num_(states['veil']) * 100)}%, transparent)',
    '--hover:color-mix(in srgb, ${raw['textPrimary']} ${n(num_(states['hover']) * 100)}%, transparent)',
    'color-scheme:$appearance',
  ].join(';');
}

/// The shadow of what floats, from the apps' design-language theme (the
/// shell has no token for it yet), in shell lp.
String _floating(SheetData data) {
  final f = obj(obj(data.appTheme('design-language')['elevation'])['floating']);
  if (f.isEmpty) return 'none';
  return '0 ${n(num_(obj(f['offset'])['touchLp']))}px '
      '${n(num_(obj(f['blur'])['touchLp']))}px '
      'rgb(0 0 0 / ${n(num_(f['alpha']) * 100)}%)';
}

/// Spacing, radii and type from the design-language theme, for touch.
String _metrics(SheetData data) {
  final t = data.shellTheme('design-language');
  final touch = obj(t['touch']);
  final space = obj(touch['space']);
  final steps = obj(space['steps']);
  final type = obj(touch['type']);
  final radius = obj(touch['radius']);
  final vars = <String>[
    for (final e in steps.entries) '--${e.key}:${n(num_(e.value))}px',
    '--R:${n(num_(radius['base']))}px',
    '--R-nested:${n(num_(radius['nested']))}px',
    '--R-hl:${n(num_(radius['highlight']))}px',
    '--R-nested2:${n(num_(radius['nestedInNested']))}px',
    '--hl:${n(num_(touch['highlightInset']))}px',
    for (final e in type.entries) ...[
      '--${e.key}:${n(num_(obj(e.value)['size']))}px',
      '--${e.key}-lh:${obj(e.value)['height'] ?? 'normal'}',
    ],
    '--regular:${obj(t['weights'])['regular']}',
    '--medium:${obj(t['weights'])['medium']}',
  ];
  return vars.join(';');
}

String _segmented(
  String name,
  String label,
  List<(String, String)> options,
  String picked,
) =>
    '''
<fieldset class="segmented" data-control="$name">
<legend>${esc(label)}</legend>
${options.map((o) => '<label><input type="radio" name="$name" value="${esc(o.$1)}"${o.$1 == picked ? ' checked' : ''}><span>${esc(o.$2)}</span></label>').join()}
</fieldset>''';

String _footer(SheetData data) {
  String repo(String key, String what) {
    final p = obj(data.provenance[key]);
    if (p.isEmpty) return '';
    final ref = p['tag'] ?? p['branch'];
    return '<p><span class="k">${esc(what)}</span> '
        '<a href="${esc(p['url'])}/tree/${esc(p['commit'])}">${esc(p['repo'])} ${esc(p['short'])}</a> '
        '<span class="note">${esc(ref)}, ${esc(p['subject'] ?? '')}</span></p>';
  }

  String value(Object? v) => v is num ? n(v) : (v == '' ? 'none' : '$v');
  final user = data.user.entries
      .map((e) => '${e.key} ${value(e.value)}')
      .join(', ');
  return '''
<footer class="foot">
${repo('denial', 'Shell tokens and renders')}
${repo('nutus', 'App tokens, presets and Settings stills')}
<p><span class="k">Your layer, for every theme</span> <span class="note">${esc(user)}</span></p>
<p><span class="k">Generated</span> <span class="v">${esc(data.provenance['generated'] ?? '?')}</span> <span class="note">${esc(data.provenance['host'] ?? '')}, ${esc(data.provenance['flutter'] ?? '')}</span></p>
</footer>''';
}

String page(SheetData data, String toolDir) {
  final denial = obj(data.provenance['denial']);
  // A new build is a new address for the assets, so no cache shows old ones.
  final stamp =
      '${denial['short'] ?? ''}-${data.provenance['generated'] ?? ''}';
  return '''
<!doctype html>
<html lang="en" data-mode="both" data-appearance="dark">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Denial UI sheet</title>
<style>
@font-face{font-family:"Adwaita Sans";src:url(fonts/AdwaitaSans-Regular.ttf) format("truetype");font-weight:100 900}
:root{${_metrics(data)};${_vars(data, 'dark')}}
:root[data-appearance=light]{${_vars(data, 'light')}}
</style>
<link rel="stylesheet" href="sheet.css?v=${esc(stamp)}">
</head>
<body>
<header class="top">
  <div class="title">
    <h1>Denial UI sheet</h1>
    <p class="standfirst">Every value and picture below comes from the theme code at denial ${esc(denial['short'] ?? '?')}. Pick a theme to compare.</p>
    <p class="standfirst small">Every theme is drawn under your saved layer: accent <span class="dot" style="background:${esc(data.user['customAccentColor'] ?? '')}"></span>${esc(data.user['customAccentColor'] ?? '?')} (custom), roundness ${esc(data.user['interfaceCornerRadiusScale'] ?? '?')}, transparency ${esc(data.user['transparencyMode'] ?? '?')}.</p>
  </div>
  <div class="controls">
    ${_segmented('mode', 'Theme', [('denial', 'Denial'), ('design-language', 'Design language'), ('both', 'Both')], 'both')}
    ${_segmented('appearance', 'Appearance', [('dark', 'Dark'), ('light', 'Light')], 'dark')}
  </div>
</header>
<main class="cards">
${typeSection(data)}
${spacingSection(data)}
${shapeSection(data)}
${colourSection(data)}
${componentsSection(data)}
${motionSection(data)}
${rulesSection(data)}
${compareSection(data, toolDir)}
</main>
${_footer(data)}
<script src="sheet.js?v=${esc(stamp)}"></script>
</body>
</html>
''';
}

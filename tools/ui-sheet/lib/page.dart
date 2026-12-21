// The page around the sections: its own look is the design language's,
// read from the same export, so the sheet is drawn in what it documents.
import 'data.dart';
import 'html.dart';
import 'page_body.dart';
import 'sections_tokens.dart';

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
    '--page:${raw['background']}',
    '--error:${obj(obj(data.appTheme('design-language')['palettes'])[appearance])['error']}',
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

/// The document around [body]: the theme's custom properties, the style
/// sheets and scripts, with a per-build stamp so no cache shows old ones.
String _document(SheetData data, String title, String body) {
  final denial = obj(data.provenance['denial']);
  final stamp =
      '${denial['short'] ?? ''}-${data.provenance['generated'] ?? ''}';
  return '''
<!doctype html>
<html lang="en" data-mode="both" data-appearance="dark">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>${esc(title)}</title>
<style>
@font-face{font-family:"Adwaita Sans";src:url(fonts/AdwaitaSans-Regular.ttf) format("truetype");font-weight:100 900}
:root{${_metrics(data)};${_vars(data, 'dark')}}
:root[data-appearance=light]{${_vars(data, 'light')}}
</style>
<link rel="stylesheet" href="sheet.css?v=${esc(stamp)}">
<link rel="stylesheet" href="rules.css?v=${esc(stamp)}">
<link rel="stylesheet" href="tokens.css?v=${esc(stamp)}">
</head>
<body>
$body
<script src="sheet.js?v=${esc(stamp)}"></script>
<script src="tokens.js?v=${esc(stamp)}"></script>
</body>
</html>
''';
}

String _strip({bool renders = true}) =>
    '''
<div class="strip">
  <div class="controls">
    ${_segmented('appearance', 'Appearance', [('dark', 'Dark'), ('light', 'Light')], 'dark')}
    ${renders ? _segmented('mode', 'Theme in the renders', [('denial', 'Denial'), ('design-language', 'Design language'), ('both', 'Both')], 'both') : ''}
  </div>
</div>''';

String page(SheetData data, String toolDir) => _document(
  data,
  'Denial design language',
  '${pageHeader(data)}\n${_strip()}\n${pageMain(data, toolDir)}\n${_footer(data)}',
);

/// The token reference alone, for a quick lookup.
String tokensPage(SheetData data) => _document(
  data,
  'Denial token reference',
  '${pageHeader(data, title: 'Denial token reference')}\n${_strip(renders: false)}\n'
      '<main class="cards">${tokenSection()}</main>\n${_footer(data)}',
);

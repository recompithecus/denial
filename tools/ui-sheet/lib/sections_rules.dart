// 07 Do not: the design language's rules, each checked against every
// theme's exported tokens, with a real render where a theme breaks it. And
// a short, written comparison with upstream's GLASS_UI_DESIGN_SKILL.md.
import 'dart:io';

import 'color.dart';
import 'data.dart';
import 'html.dart';
import 'sections_colour.dart' show chromaCap, overCap;
import 'sections_form.dart' show weightsInUse;

typedef Rule = ({
  String title,
  String why,
  bool Function(Json shell, Json app) keeps,
  String Function(Json shell, Json app) detail,
  String? example,
});

bool _accentFill(Json app) {
  final states = obj(app['states']);
  return [
    'picked',
    'quantity',
    'selected',
    'pressed',
  ].any((k) => obj(states[k])['kind'] == 'accent');
}

final List<Rule> rules = [
  (
    title: 'Don\'t fill an area with the accent',
    why: 'The accent marks a state that is on: a switch track, a filled glyph, the one Undo. Never a tile, a slider, a selection.',
    keeps: (s, a) =>
        obj(s['states'])['accentFills'] == false && !_accentFill(a),
    detail: (s, a) => obj(s['states'])['accentFills'] == true
        ? 'A tile that is on pours the accent; a slider fills with it.'
        : 'A tile that is on keeps its tier and lights its glyph.',
    example: 'quick-tiles',
  ),
  (
    title: 'Don\'t let a highlight fill its row',
    why: 'A pressed, hovered or selected row shows a pill u/4 in, so two highlighted neighbours never read as one block.',
    keeps: (s, a) => num_(obj(s['states'])['highlightShare']) > 0,
    detail: (s, a) {
      final hl = num_(obj(s['touch'])['highlightInset']);
      return hl > 0
          ? 'Pills stand ${n(hl)} in; neighbours leave ${n(hl * 2)}.'
          : 'The highlight fills the row; neighbours touch.';
    },
    example: null,
  ),
  (
    title: 'Don\'t use more than two weights',
    why: 'Names you act on are 500, everything else 400. The lock clock keeps its light face.',
    keeps: (s, a) =>
        (weightsInUse(s)..removeAll({300})).every((w) => w == 400 || w == 500),
    detail: (s, a) =>
        'In use: ${(weightsInUse(s).toList()..sort()).join(', ')}.',
    example: null,
  ),
  (
    title: 'Don\'t separate with lines and shadows',
    why: 'Tone separates surfaces in flow. A hairline and a shadow belong only to what floats.',
    keeps: (s, a) =>
        obj(s['states'])['inFlowOutlines'] == false &&
        obj(a['elevation'])['rowDividers'] != true &&
        obj(a['elevation'])['islandShadow'] != true,
    detail: (s, a) =>
        [
              if (obj(s['states'])['inFlowOutlines'] == true)
                'tiles and buttons draw outlines',
              if (obj(a['elevation'])['rowDividers'] == true)
                'rows have dividers',
              if (obj(a['elevation'])['islandShadow'] == true)
                'islands cast shadows',
            ]
            .join(', ')
            .let(
              (t) => t.isEmpty
                  ? 'No outlines, dividers or island shadows.'
                  : '${t[0].toUpperCase()}${t.substring(1)}.',
            ),
    example: 'shade-actions',
  ),
  (
    title: 'Don\'t add effects',
    why: 'No liquid pours or sloshing, and no see-through surfaces without a blur behind them.',
    keeps: (s, a) =>
        obj(s['motion'])['liquid'] == false &&
        obj(s['states'])['opaqueTiers'] == true,
    detail: (s, a) {
      final tier1 = Rgba.hex(
        obj(obj(obj(s['colors'])['dark'])['tiers'])['tier1'] as String,
      );
      return '${obj(s['motion'])['liquid'] == true ? 'Liquid effects on' : 'No liquid effects'}; '
          'with transparency off, tier 1 is ${(tier1.a * 100).round()} % opaque.';
    },
    example: 'brightness-bar',
  ),
  (
    title: 'Don\'t say a state twice',
    why: 'A switch already shows on or off; no "On" or "Off" line under its name.',
    keeps: (s, a) => obj(s['states'])['stateEchoes'] == false,
    detail: (s, a) => obj(s['states'])['stateEchoes'] == true
        ? 'Tiles repeat their state under their name.'
        : 'A second line appears only for live state.',
    example: null,
  ),
  (
    title: 'Don\'t dress values in monospace',
    why: 'Values take the UI face with tabular figures, and no letter spacing.',
    keeps: (s, a) {
      final v = obj(obj(s['roles'])['systemBarValue']);
      return v['family'] == null && num_(v['letterSpacing']) == 0;
    },
    detail: (s, a) {
      final v = obj(obj(s['roles'])['systemBarValue']);
      return 'System bar values: ${v['family'] == null ? 'the UI face' : (v['family'] as String).split('/').last}, '
          'weight ${v['weight']}, spacing ${n(num_(v['letterSpacing']))}${v['tabular'] == true ? ', tabular' : ''}.';
    },
    example: null,
  ),
];

extension _Let<T> on T {
  R let<R>(R Function(T) f) => f(this);
}

String _blue(SheetData data) {
  final presets = list(data.apps['presets']);
  final strong = presets
      .map(
        (p) => (
          p['name'] as String,
          Rgba.hex('#${(p['argb'] as String).substring(3)}'),
        ),
      )
      .where((p) => overCap(p.$2))
      .toList();
  final dots = strong
      .map(
        (p) =>
            '<span class="dot" style="background:${p.$2.css}"></span>${esc(p.$1)} ${n(p.$2.chroma)}',
      )
      .join(', ');
  return '''
<div class="rule">
<h3>Don't offer a saturated blue</h3>
<p class="small">Presets sit at one tone with a chroma at most ${n(chromaCap)}. A saturated blue reads as corporate. Both themes share Settings' list.</p>
<div class="verdict ${strong.isEmpty ? 'keeps' : 'breaks'}"><p>${strong.isEmpty ? 'Every preset is under the cap.' : 'Settings offers ${strong.length} over the cap: $dots.'}</p></div>
</div>''';
}

String rulesSection(SheetData data) {
  final cards = rules.map((rule) {
    final verdicts = data.ids.map((id) {
      final s = data.shellTheme(id);
      final a = data.appTheme(id);
      final keeps = rule.keeps(s, a);
      final example = rule.example == null || keeps
          ? null
          : data.render(rule.example!, id, 'dark');
      return '''
<div class="verdict ${keeps ? 'keeps' : 'breaks'}" data-theme="${esc(id)}">
<p><span class="who">${esc(themeName(id))}</span> ${keeps ? 'keeps it' : 'breaks it'}. ${esc(rule.detail(s, a))}</p>
${example == null ? '' : '<img class="example" src="renders/$example.png" width="${n(num_(data.renderInfo(example)['width']))}" alt="${esc(rule.title)}: ${esc(themeName(id))}">'}
</div>''';
    }).join();
    return '<div class="rule"><h3>${esc(rule.title)}</h3><p class="small">${esc(rule.why)}</p>$verdicts</div>';
  }).join();
  return card(
    number: '07',
    title: 'Do not',
    id: 'rules',
    span: 'wide',
    body: '''
<p class="lede">The design language's rules, each checked against the tokens every theme ships. Where a theme breaks one, its own render shows how.</p>
<div class="rules">${_blue(data)}$cards</div>''',
    source:
        'Rules from the design language spec, written into <code>tools/ui-sheet/lib/sections_rules.dart</code>; verdicts computed from the exported tokens at denial ${esc(data.source('denial'))} and nutus ${esc(data.source('nutus'))}.',
  );
}

/// The written comparison, and whether the document changed since.
String compareSection(SheetData data, String toolDir) {
  final doc = File('$toolDir/../../docs/GLASS_UI_DESIGN_SKILL.md');
  final compare = File('$toolDir/content/glass-compare.html');
  if (!compare.existsSync()) return '';
  final stamp = File('$toolDir/content/glass-compare.sha256');
  final now = doc.existsSync()
      ? data.provenance['glassDocSha256'] as String?
      : null;
  final then = stamp.existsSync() ? stamp.readAsStringSync().trim() : '';
  final stale = now != null && then.isNotEmpty && now != then;
  return '''
<section class="card wide" id="glass" aria-labelledby="h-glass">
  <h2 id="h-glass"><span class="index">+</span>Beside upstream's glass guide</h2>
  ${stale ? '<p class="stale">docs/GLASS_UI_DESIGN_SKILL.md changed after this comparison was written; read it again before trusting a row.</p>' : ''}
  ${compare.readAsStringSync()}
  <p class="source">Written by hand from <code>docs/GLASS_UI_DESIGN_SKILL.md</code> (sha256 ${esc(then.isEmpty ? '?' : then.substring(0, 12))}) and the design language; not generated.</p>
</section>''';
}

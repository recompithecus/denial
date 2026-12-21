// 06 Motion: each theme's durations by role and its spring, the curves
// Denial's Motion names, and small looping demos timed by those values.
import 'data.dart';
import 'html.dart';

/// The pause between two runs of a demo, so each run reads on its own.
const int _rest = 900;

String _bezier(Json c) =>
    'cubic-bezier(${n(num_(c['a']))}, ${n(num_(c['b']))}, '
    '${n(num_(c['c']))}, ${n(num_(c['d']))})';

/// A curve plotted from 0 to 1 in a 120 × 80 box.
String _plot(List<(double, double)> points, String label) {
  final d = points
      .map((p) => '${n(8 + p.$1 * 104)},${n(72 - p.$2 * 56)}')
      .join(' ');
  return '''
<figure class="plot"><svg viewBox="0 0 120 80" width="120" height="80" role="img" aria-label="${esc(label)}">
<line x1="8" y1="72" x2="112" y2="72" class="axis"/><line x1="8" y1="16" x2="112" y2="16" class="axis soft"/>
<polyline points="$d" class="curve"/></svg><figcaption>${esc(label)}</figcaption></figure>''';
}

List<(double, double)> _cubicPoints(Json c) {
  final a = num_(c['a']), b = num_(c['b']), cc = num_(c['c']), d = num_(c['d']);
  double bez(double p1, double p2, double t) =>
      3 * p1 * t * (1 - t) * (1 - t) + 3 * p2 * t * t * (1 - t) + t * t * t;
  return [
    for (var i = 0; i <= 40; i++) (bez(a, cc, i / 40), bez(b, d, i / 40)),
  ];
}

/// One looping demo: [prop] goes from [from] to [to] in [ms] on [easing],
/// holds, and starts again.
String _demo(String key, String label, int ms, String easing, String cls) {
  final period = ms + _rest;
  final end = (ms / period * 100).toStringAsFixed(2);
  return '''
<style>@keyframes $key{0%{transform:translateX(0);opacity:var(--o0,1);animation-timing-function:$easing}$end%{transform:translateX(var(--dx,0));opacity:1}100%{transform:translateX(var(--dx,0));opacity:1}}
.demo-$key .mover{animation:$key ${period}ms infinite}</style>
<div class="demo $cls demo-$key"><div class="track"><div class="mover"></div></div><p class="k">${esc(label)}</p><p class="v">${ms == 0 ? 'at once' : '$ms ms'}</p></div>''';
}

String motionSection(SheetData data) {
  final curves = data.curves;
  final roles = [
    ('pressHold', 'Press, held at least'),
    ('microIn', 'Balloon in'),
    ('microOut', 'Balloon out'),
    ('quick', 'Quick'),
    ('settle', 'Settle'),
    ('structural', 'Structural'),
  ];
  // The longest duration of any theme spans the bars' whole track.
  final longest = [
    for (final id in data.ids)
      for (final r in roles) num_(obj(data.shellTheme(id)['motion'])[r.$1]),
  ].reduce((a, b) => a > b ? a : b);
  String side(String id) {
    final m = obj(data.shellTheme(id)['motion']);
    final spring = obj(m['spring']);
    final frames = (spring['frames60'] as List).cast<num>();
    final springMs = ((frames.length - 1) / 60 * 1000).round();
    final linear = 'linear(${frames.map((f) => n(f)).join(', ')})';
    final bars = roles
        .map(
          (r) => '''
<div class="step"><span class="k">${esc(r.$2)}</span><span class="bar-track"><span class="bar" style="width:${n(num_(m[r.$1]) / longest * 100)}%"></span></span><span class="v">${n(num_(m[r.$1]))} ms</span></div>''',
        )
        .join();
    final k = id.replaceAll(RegExp('[^a-z]'), '');
    return '''
<div class="steps durations">$bars</div>
<div class="facts">
${kv('Spring', 'k ${n(num_(spring['stiffness']))}, c ${n(num_(spring['damping']))}', note: 'ζ ${n(num_(spring['zeta']))}: 90 % at ${n(num_(spring['ms90']))} ms, 99 % at ${n(num_(spring['ms99']))} ms')}
${kv('Liquid effects', m['liquid'] == true ? 'on: pours, beads, sloshing' : 'off')}
</div>
<div class="demos">
${_demo('sw$k', 'Switch knob, on the spring', springMs, linear, 'switch')}
${_demo('qk$k', 'Menu in, quick, decelerate', num_(m['quick']).round(), _bezier(obj(curves['decelerate'])), 'fade')}
${_demo('st$k', 'Return, settle, emphasized', num_(m['settle']).round(), _bezier(obj(curves['emphasized'])), 'fade')}
${_demo('sx$k', 'Screen change, structural, emphasized', num_(m['structural']).round(), _bezier(obj(curves['emphasized'])), 'slide')}
</div>''';
  }

  final plots = [
    for (final (key, label) in [
      ('emphasized', 'emphasized: leave and arrive'),
      ('decelerate', 'decelerate: enter'),
      ('accelerate', 'accelerate: leave for good'),
      ('standard', 'standard: small changes'),
    ])
      if (curves[key] != null) _plot(_cubicPoints(obj(curves[key])), label),
  ];
  final dl = obj(data.shellTheme('design-language')['motion']);
  final frames = (obj(dl['spring'])['frames60'] as List? ?? const [])
      .cast<num>()
      .toList();
  if (frames.isNotEmpty) {
    plots.add(
      _plot([
        for (var i = 0; i < frames.length; i++)
          (i / (frames.length - 1), frames[i].toDouble()),
      ], 'snappy spring, to rest'),
    );
  }
  return card(
    number: '16',
    title: 'Motion',
    id: 'motion',
    span: 'wide',
    body:
        '''
<p class="lede">Durations by role, one spring for controls, and the curves Denial's <code>Motion</code> names. Each demo runs on the theme's own number, then rests ${_rest} ms. With reduced motion they stand still.</p>
<button class="toggle-play" type="button" aria-pressed="false">Pause the demos</button>
${pair(data.ids, side)}
<h3>Curves</h3>
<p class="small">Themes give durations but no curves: both use these, and which role takes which curve is the spec's choice, not a token.</p>
<div class="plots">${plots.join()}</div>''',
    source:
        'From <code>ShellMotionScale</code> and <code>Motion</code> at denial ${esc(data.source('denial'))}; spring sampled with Flutter\'s <code>SpringSimulation</code>.',
  );
}

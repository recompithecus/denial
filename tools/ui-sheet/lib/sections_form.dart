// 01 Type, 02 Spacing and 03 Shape: drawn in the browser from the exported
// values, 1 CSS pixel to 1 shell lp.
import 'data.dart';
import 'html.dart';

const _steps = ['display', 'heading', 'title', 'body', 'caption'];
const _samples = {
  'display': 'Settings',
  'heading': 'Wallpaper and style',
  'title': 'Accent colour',
  'body': 'Switches that are on, Shift and Undo',
  'caption': 'ctrl  alt  esc',
};

/// Every weight a theme's type steps and named roles use.
Set<int> weightsInUse(Json theme) {
  final weights = <int>{};
  for (final density in ['touch', 'pointer']) {
    final type = obj(obj(theme[density])['type']);
    for (final step in _steps) {
      weights.add((obj(type[step])['weight'] as num).toInt());
    }
  }
  for (final role in obj(theme['roles']).values) {
    weights.add((obj(role)['weight'] as num).toInt());
  }
  // The phone's home, lock and notification cards.
  for (final surface in obj(theme['surfaces']).values) {
    for (final style in obj(surface).values) {
      final weight = obj(style)['weight'];
      if (weight is num) weights.add(weight.toInt());
    }
  }
  return weights;
}

String typeSection(SheetData data) {
  String side(String id) {
    final t = data.shellTheme(id);
    final touch = obj(obj(t['touch'])['type']);
    final pointer = obj(obj(t['pointer'])['type']);
    final rows = _steps.map((step) {
      final s = obj(touch[step]);
      final p = obj(pointer[step]);
      final size = num_(s['size']);
      final height = s['height'] as num?;
      final style =
          'font-size:${n(size)}px;font-weight:${s['weight']};'
          'line-height:${height == null ? 'normal' : n(height)}';
      return '''
<div class="type-row">
  <p class="type-sample" style="$style">${esc(_samples[step])}</p>
  <p class="type-meta"><span class="v">${n(size)} / ${s['weight']} / ${height == null ? 'face' : n(height)}</span>
  <span class="k">$step, pointer ${n(num_(p['size']))}</span></p>
</div>''';
    }).join();
    final face = (t['fontFamily'] as String).isEmpty
        ? 'None named: the system default (DejaVu Sans on the phone)'
        : t['fontFamily'] as String;
    final weights = weightsInUse(t).toList()..sort();
    final w = obj(t['weights']);
    return '''
$rows
<div class="facts">
${kv('Face', face)}
${kv('Regular, medium', '${w['regular']}, ${w['medium']}')}
${kv('Weights in use', weights.join(', '), note: '${weights.length} weights across the type scale, named roles, home, lock and notification cards')}
</div>''';
  }

  return card(
    number: '12',
    title: 'Type',
    id: 'type',
    body: '''
<p class="lede">Five steps for a finger, smaller ones for a pointer. Size, weight and line height come from the theme's type scale; the samples are set in Adwaita Sans for both themes.</p>
${pair(data.ids, side)}''',
    source:
        'From <code>ShellTypeScale</code> and <code>ShellTextRoles</code> at denial ${esc(data.source('denial'))}.',
  );
}

String spacingSection(SheetData data) {
  String side(String id) {
    final t = data.shellTheme(id);
    final touch = obj(t['touch']);
    final pointer = obj(t['pointer']);
    final space = obj(touch['space']);
    final steps = obj(space['steps']);
    final pSteps = obj(obj(pointer['space'])['steps']);
    final bars = steps.entries
        .map(
          (e) =>
              '''
<div class="step"><span class="k">${esc(e.key)}</span>
<span class="bar" style="width:${n(num_(e.value))}px"></span>
<span class="v">${n(num_(e.value))}</span><span class="note">pointer ${n(num_(pSteps[e.key]))}</span></div>''',
        )
        .join();
    final roles = obj(space['roles']);
    final hl = num_(touch['highlightInset']);
    final unit = num_(space['unit']);
    final inset = num_(roles['inset']);
    final radius = obj(touch['radius']);
    final rowR = num_(radius['base']);
    final hlR = num_(radius['highlight']);
    return '''
<div class="steps">$bars</div>
<figure class="drawing">
  <div class="inset-demo" style="padding:${n(inset)}px;border-radius:${n(rowR)}px">
    <div class="inset-content">Content sits ${n(inset)} from every side</div>
  </div>
  <div class="pills" style="border-radius:${n(rowR)}px">
    <div class="pill-row" style="padding:${n(hl)}px"><div class="pill" style="border-radius:${n(hlR)}px">Pressed</div></div>
    <div class="pill-row" style="padding:${n(hl)}px"><div class="pill" style="border-radius:${n(hlR)}px">Hovered</div></div>
  </div>
  <figcaption>Drawn from the tokens. Highlights stand ${n(hl)} in from their row, so two neighbours leave ${n(hl * 2)} between them${hl == 0 ? ' and touch' : ''}.</figcaption>
</figure>
<div class="facts">
${kv('Unit', '${n(unit)} touch, ${n(num_(obj(pointer['space'])['unit']))} pointer')}
${roles.entries.map((e) => kv(e.key, n(num_(e.value)))).join()}
</div>''';
  }

  return card(
    number: '13',
    title: 'Spacing',
    id: 'spacing',
    body: '''
<p class="lede">One unit and seven steps of it. Bars are drawn at their real length in lp.</p>
${pair(data.ids, side)}''',
    source:
        'From <code>ShellSpaceScale</code> and <code>ShellStateStyle.highlightShare</code> at denial ${esc(data.source('denial'))}.',
  );
}

String shapeSection(SheetData data) {
  String side(String id) {
    final t = data.shellTheme(id);
    final app = data.appTheme(id);
    final touch = obj(obj(t['touch'])['radius']);
    final pointer = obj(obj(t['pointer'])['radius']);
    final raw = obj(obj(t['radii'])['raw']);
    final scaled = obj(obj(t['radii'])['scaled']);
    final r = num_(touch['base']);
    final nested = num_(touch['nested']);
    final inner = num_(touch['nestedInNested']);
    final appR = obj(app['radii']);
    return '''
<figure class="drawing nest" style="border-radius:${n(r)}px">
  <div class="nest-1" style="border-radius:${n(nested)}px"><div class="nest-2" style="border-radius:${n(inner)}px"></div></div>
  <figcaption>R ${n(r)}, nested ${n(nested)}, nested again ${n(inner)}: each ${n(num_(raw['nestedShare']))} of its container.</figcaption>
</figure>
<div class="facts">
${kv('Base R, touch', n(r), note: '${n(num_(raw['base']))} × roundness ${n(num_(data.user['interfaceCornerRadiusScale']))}')}
${kv('Base R, pointer', n(num_(pointer['base'])), note: 'pointer share ${n(num_(raw['pointerShare']))}')}
${kv('Highlight corner', n(num_(touch['highlight'])), note: 'max(R − hl, 0.55 R)')}
${kv('Notification', n(num_(scaled['notification'])))}
${kv('Quick tile', n(num_(scaled['tile'])))}
${kv('Window', n(num_(scaled['window'])), note: 'window roundness ${n(num_(data.user['windowCornerRadiusScale']))}')}
${appR.isEmpty ? '' : kv('Apps: group, touch / pointer', '${n(num_(appR['groupTouchLp']))} / ${n(num_(appR['groupPointerLp']))}', note: 'denial-look, in shell lp')}
</div>''';
  }

  return card(
    number: '14',
    title: 'Shape',
    id: 'shape',
    body: '''
<p class="lede">One base radius scaled by your roundness; shapes set inside take a share of their container's corner.</p>
${pair(data.ids, side)}''',
    source:
        'From <code>ShellRadiusScale</code> at denial ${esc(data.source('denial'))} and <code>denial_look::theme::Radii</code> at nutus ${esc(data.source('nutus'))}.',
  );
}

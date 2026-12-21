// Rules cards 01 Type, 02 Spacing and 03 Radius, from the design-language
// theme's export. Drawn 1 CSS px to 1 shell lp.
import 'data.dart';
import 'html.dart';
import 'rules_kit.dart';

const _type = [
  ('display', 'Settings'),
  ('heading', 'Display'),
  ('title', 'Extra dim on the brightness slider'),
  ('body', 'Below the dimmest backlight, the slider dims the picture further'),
  ('caption', 'ctrl  alt  esc'),
];

/// Every named style outside the type scale whose weight is not one of the
/// theme's two, as `name weight`.
List<String> offScaleWeights(Json theme) {
  final two = {
    obj(theme['weights'])['regular'],
    obj(theme['weights'])['medium'],
  };
  final found = <String>[];
  void check(String name, Object? style) {
    final w = obj(style)['weight'];
    if (w is num && !two.contains(w)) found.add('$name ${w.toInt()}');
  }

  obj(theme['roles']).forEach(check);
  obj(theme['surfaces']).forEach((surface, styles) {
    obj(styles).forEach((name, style) => check('$surface.$name', style));
  });
  return found;
}

String typeCard(Dl dl) {
  String col(String input) {
    final steps = _type.map((s) {
      final t = dl.typeStep(input, s.$1);
      final size = num_(t['size']), w = t['weight'], lh = t['height'];
      return '<div class="tstep"><div class="tmeta"><b>${s.$1}</b><span>${n(size)} / $w / $lh</span></div>'
          '<div class="tspec" style="font-size:${n(size)}px;font-weight:$w;line-height:$lh">${esc(s.$2)}</div></div>';
    }).join();
    return '<div class="tcol"><h3>${input == 'touch' ? 'Phone (touch)' : 'Desk (pointer)'}</h3>$steps</div>';
  }

  int sizes(String input) =>
      {for (final s in _type) num_(dl.typeStep(input, s.$1)['size'])}.length;
  final off = offScaleWeights(dl.shell);
  final offWeights = {for (final o in off) o.split(' ').last}.toList()..sort();
  // Grouped by weight: "600: home.label, lock.message".
  final byWeight = [
    for (final w in offWeights)
      '$w: ${off.where((o) => o.endsWith(' $w')).map((o) => o.split(' ').first).join(', ')}',
  ];
  final face = dl.shell['fontFamily'] as String? ?? '';
  final weights =
      '''
<div class="weights">
  <div><span style="font-weight:${dl.weights['regular']}">Aa</span><b>${dl.weights['regular']} regular</b><small>details, values, labels, the space bar</small></div>
  <div><span style="font-weight:${dl.weights['medium']}">Aa</span><b>${dl.weights['medium']} medium</b><small>names you act on: rows, options, keys, screen names</small></div>
  <div class="none"><span style="font-weight:${offWeights.isEmpty ? 700 : offWeights.last}">Aa</span><b>${offWeights.isEmpty ? 'no other weight' : '${offWeights.join(', ')} still in use'}</b><small>${off.isEmpty ? 'every named style is 400 or 500' : byWeight.map(esc).join('<br>')}</small></div>
</div>''';
  return ruleCard(
    '01',
    'Type',
    'Two weights, ${sizes('touch')} sizes on the phone and ${sizes('pointer')} on the desk; '
        'letter spacing 0, sentence case, tabular figures for values. '
        '${face.isEmpty ? 'The theme names no face.' : 'The theme names ${esc(face)}; this page draws it from the same font file.'}',
    '$weights<div class="tcols">${col('touch')}${col('pointer')}</div>',
    source:
        'From ShellTypeScale, ShellTextRoles and the surfaces\' named styles.',
  );
}

const _steps = [
  ('xxs', 'u/8'),
  ('xs', 'u/4'),
  ('s', 'u/2'),
  ('sm', '3u/4'),
  ('m', 'u'),
  ('l', '3u/2'),
  ('xl', '2u'),
];

String spacingCard(Dl dl) {
  final rows = _steps.map((s) {
    final t = dl.step('touch', s.$1), p = dl.step('pointer', s.$1);
    return '<tr><td>sp-${s.$1}</td><td>${s.$2}</td><td>${n(t)}</td><td>${n(p)}</td>'
        '<td><i class="bar" style="width:${n(2 * t)}px"></i><i class="bar p" style="width:${n(2 * p)}px"></i></td></tr>';
  }).join();
  final table =
      '<div class="tablewrap"><table class="steptab"><tr><th>Step</th><th></th><th>Touch</th><th>Pointer</th><th>Drawn at 2×</th></tr>$rows</table></div>';
  double row(String i) => dl.size('switchHeight', i) + 2 * dl.role(i, 'inset');
  final rules =
      '''
<ol class="rule-list">
  <li><b>One inset, all four sides.</b> Content sits <code>inset</code> (u) from every edge of its group: top and bottom as at the sides.</li>
  <li><b>Rows grow from their content.</b> Content plus the inset above and below; at least the switch plus both insets (${n1(row('touch'))} touch, ${n1(row('pointer'))} pointer).</li>
  <li><b>An inset is never smaller than the gap between siblings.</b> Groups are u apart.</li>
  <li><b>A label is four times nearer its group:</b> 2u above, u/2 below.</li>
  <li><b>A highlight is a pill, never the row:</b> set u/4 in from its row, so two highlighted neighbours leave u/2 (${n1(2 * dl.highlightInset('touch'))} touch, ${n1(2 * dl.highlightInset('pointer'))} pointer).</li>
</ol>''';
  return ruleCard(
    '02',
    'Spacing',
    'Seven steps of one unit u: ${n(dl.step('touch', 'm'))} lp on the phone, '
        '${n(dl.step('pointer', 'm'))} on the desk. Nothing else sets a padding, margin or gap. '
        'Vertical spacing follows the same inset as horizontal.',
    '<div class="split">$table$rules</div>${_clearSpace(dl)}',
    source:
        'From ShellSpaceScale; the drawing is laid out with the same values.',
  );
}

/// The Appearance group drawn with the touch tokens, its clear space marked.
/// Not a render: the real Settings stills are in 09.
String _clearSpace(Dl dl) {
  String v(String role) => n(dl.role('touch', role));
  final inset = dl.role('touch', 'inset');
  return '''
<figure class="clear" style="--seg:${n(dl.size('segment', 'touch'))}px">
  <div class="cgrp prev"><div class="crow"><span class="ct">Brightness</span><span class="cv">37 %</span></div></div>
  <p class="clbl">Appearance<i class="band above"><em>label above ${v('labelAbove')}</em></i><i class="band below"><em>below ${v('labelBelow')}</em></i></p>
  <div class="cgrp">
    <div class="crow seg"><i class="band t"><em>inset ${v('inset')}</em></i><i class="band l"><em>${v('inset')}</em></i>
      <div class="segctl"><span class="on">Dark</span><span>Light</span><span>No preference</span></div>
      <i class="band b"><em>2 × inset ${n(2 * inset)}</em></i></div>
    <div class="crow"><i class="band t"></i>
      <div class="ctext"><span class="ct">Schedule</span><small>Dark until sunrise, 7:12 AM</small></div><span class="cv">Sunset to sunrise</span>
      <i class="band b"><em>inset ${v('inset')}</em></i></div>
  </div>
  <figcaption>Drawn with the touch tokens, not measured from a render.</figcaption>
</figure>''';
}

String radiusCard(Dl dl) {
  final r = dl.radius('touch', 'base'), rp = dl.radius('pointer', 'base');
  final rn = dl.radius('touch', 'nested'), rnp = dl.radius('pointer', 'nested');
  final hl = dl.radius('touch', 'highlight'),
      hlp = dl.radius('pointer', 'highlight');
  final u = dl.step('touch', 'm');
  final raw = obj(obj(dl.shell['radii'])['raw']);
  final roundness = num_(dl.data.user['interfaceCornerRadiusScale']);
  String shape(
    num w,
    num h,
    num rad,
    String label,
    String sub, [
    String inner = '',
  ]) =>
      '<figure><div class="shape" style="width:${n(w)}px;height:${n(h)}px;border-radius:${n(rad)}px">$inner</div>'
      '<figcaption><b>$label</b><span>$sub</span></figcaption></figure>';
  return ruleCard(
    '03',
    'Radius',
    'One base, R = ${n(num_(raw['base']))} × roundness. At your roundness ${n(roundness)}, R = ${n1(r)}. '
        'Every corner is R, R/2, ${n(num_(raw['nestedShare']))} of its container, or fully round.',
    '''
<div class="shapes">
  ${shape(200, 120, r, 'R = ${n1(r)}', 'touch groups, menus, dialogs')}
  ${shape(120, 72, rp, 'R/2 = ${n1(rp)}', 'the same at pointer size; desk windows')}
  ${shape(200, 120, r, 'nested = ${n(num_(raw['nestedShare']))} × R = ${n1(rn)}', 'a shape set into a container (slab, pressed option, selected row); ${n1(rnp)} at pointer. A highlight pill: max(R − hl, nested) = ${n1(hl)}, ${n1(hlp)} at pointer', '<i class="nest" style="inset:${n(u)}px;border-radius:${n(rn)}px"></i>')}
  ${shape(116, 68, 34, 'full = height / 2', 'switch, search field, thumb, gesture pill')}
</div>''',
    wide: true,
    source: 'From ShellRadiusScale (touch and pointer).',
  );
}

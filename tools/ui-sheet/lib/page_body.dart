// The page's order: the rules cards (01–08) in the hand-built sheet's form,
// then the real renders and the checks (09, 10), the glass guide, the token
// reference (11), and both themes value by value, folded (12–16).
import 'data.dart';
import 'html.dart';
import 'rules_colour.dart';
import 'rules_form.dart';
import 'rules_kit.dart';
import 'rules_more.dart';
import 'sections_colour.dart';
import 'sections_components.dart';
import 'sections_form.dart';
import 'sections_motion.dart';
import 'sections_rules.dart';
import 'sections_tokens.dart';

String pageHeader(SheetData data, {String title = 'Denial design language'}) {
  final denial = obj(data.provenance['denial']);
  final nutus = obj(data.provenance['nutus']);
  final user = data.user;
  return '''
<header class="top">
  <img class="mark" src="denial-mark.svg" alt="" width="56" height="56">
  <div class="title">
    <h1>${esc(title)}</h1>
    <p class="standfirst">Quiet surfaces, two weights, one unit. The shell and its apps, phone and desk. Every number and picture comes from the theme code at denial ${esc(denial['short'] ?? '?')} and nutus ${esc(nutus['short'] ?? '?')}.</p>
    <p class="standfirst small">Drawn under your saved layer: accent <span class="dot" style="background:${esc(user['customAccentColor'] ?? '')}"></span>${esc(user['customAccentColor'] ?? '?')} (custom), roundness ${esc(user['interfaceCornerRadiusScale'] ?? '?')}, transparency ${esc(user['transparencyMode'] ?? '?')}.</p>
  </div>
</header>''';
}

String pageMain(SheetData data, String toolDir) {
  final dl = Dl(data);
  final rules = [
    typeCard,
    spacingCard,
    radiusCard,
    colourCard,
    iconsCard,
    motionCard,
    themesCard,
  ].map((c) => c(dl)).join('\n');
  return '''
<main class="cards">
$rules
${dontCard()}
<h2 class="part">Real renders, and the rules checked against every theme</h2>
${componentsSection(data)}
${rulesSection(data)}
${compareSection(data, toolDir)}
${tokenSection(folded: true)}
<details class="more">
<summary>Both themes, value by value</summary>
<div class="cards inner">
${typeSection(data)}
${spacingSection(data)}
${shapeSection(data)}
${colourSection(data)}
${motionSection(data)}
</div>
</details>
</main>''';
}

// The rules cards (01–08) in the hand-built design language sheet's form:
// a number, a name, one paragraph, then the drawing. Every number on them
// is read from the exports (shell-tokens.json, app-tokens.json); a value
// the exports do not carry is marked with [unexported].
import 'data.dart';
import 'html.dart';

/// One rules card. [wide] spans the page's grid.
String ruleCard(
  String number,
  String title,
  String said,
  String body, {
  bool wide = false,
  String source = '',
}) =>
    '''
<section class="card rc${wide ? ' wide' : ''}" aria-labelledby="r-$number">
  <header><span class="num">$number</span><div><h2 id="r-$number">${esc(title)}</h2><p>$said</p></div></header>
  <div class="cbody">$body</div>
  ${source.isEmpty ? '' : '<p class="source">$source</p>'}
</section>''';

/// A value the exports do not carry: the spec's number, marked so.
String unexported(String value) =>
    '$value<sup class="unx" title="Not in the exports: the spec\'s value">spec</sup>';

/// The design-language theme's values, read the same way by every card.
class Dl {
  Dl(this.data)
    : shell = data.shellTheme('design-language'),
      app = data.appTheme('design-language');

  final SheetData data;
  final Json shell;
  final Json app;

  Json density(String input) => obj(shell[input]);

  Json typeStep(String input, String step) =>
      obj(obj(density(input)['type'])[step]);

  double step(String input, String name) =>
      num_(obj(obj(density(input)['space'])['steps'])[name]);

  double role(String input, String name) =>
      num_(obj(obj(density(input)['space'])['roles'])[name]);

  double radius(String input, String name) =>
      num_(obj(density(input)['radius'])[name]);

  double highlightInset(String input) => num_(density(input)['highlightInset']);

  /// An app size in shell lp (`sizes.<name>.touchLp` / `pointerLp`).
  double size(String name, String input) =>
      num_(obj(obj(app['sizes'])[name])['${input}Lp']);

  Json colors(String scheme) => obj(obj(shell['colors'])[scheme]);

  Json tiers(String scheme) => obj(colors(scheme)['tiers']);

  Json raw(String scheme) => obj(colors(scheme)['raw']);

  String panelBottom(String scheme) =>
      (colors(scheme)['panelGradient'] as List).last as String;

  List<Json> accents(String scheme) => list(obj(shell['accents'])[scheme]);

  /// The apps' accents carry the chroma the shell's do not.
  List<Json> appAccents(String scheme) => list(obj(app['accents'])[scheme]);

  Json get motion => obj(shell['motion']);

  Json get spring => obj(motion['spring']);

  double get floor => num_(obj(shell['accentRule'])['contrast']);

  Json get weights => obj(shell['weights']);
}

/// "14.2" style, one decimal at most, as the hand-built sheet wrote them.
String n1(num v) => n((v * 10).round() / 10);

part of 'desktop_system_bar.dart';

/// What [ShellTopBarStyle.line] draws with, resolved from the theme: one
/// place for the bar and its menus.
@immutable
class _LineLook {
  const _LineLook(this.theme);

  _LineLook.of(BuildContext context) : this(ShellTheme.of(context));

  final ShellThemeData theme;

  ShellTopBarTokens get bar => theme.tokens.topBar;

  /// The strip and its menus.
  Color get ground => theme.surface(ShellSurfaceTier.ground);

  /// An item under the pointer, in focus or with its menu open.
  Color get lit => theme.surface(ShellSurfaceTier.tier1);

  /// The current workspace.
  Color get current => theme.surface(ShellSurfaceTier.tier2);

  /// The bar's inks, each read at 3:1 on the strip and on an item that is lit:
  /// the theme's own while it can be, whatever colours a file sets.
  Color get ink => _read(theme.colors.textPrimary);
  Color get second => _read(theme.colors.textSecondary);
  Color get third => _read(theme.colors.textTertiary);

  /// What is on, and nothing else.
  Color get on => _read(theme.accentInk);

  Color _read(Color own) => theme.fadedInk(own, 1, [ground, lit]);

  /// A menu's corners.
  Radius get menuCorner =>
      Radius.circular(theme.baseRadius(ShellDensity.pointer));

  /// An item's corners, and a menu row's.
  Radius get itemCorner => Radius.circular(
    theme.tokens.radii.nested(theme.baseRadius(ShellDensity.pointer)),
  );

  /// The bar's words: the body step in the second ink.
  TextStyle get words =>
      _text(theme.type(ShellDensity.pointer).body.style, second);

  /// Words that lead: the current workspace, a menu's song.
  TextStyle get strong =>
      words.copyWith(color: ink, fontWeight: theme.tokens.type.medium);

  /// What a value belongs to: "CPU", a menu's heading.
  TextStyle get quiet => words.copyWith(color: third);

  /// The time.
  TextStyle get time => theme.text.systemBarValue.copyWith(color: ink);

  TextStyle _text(TextStyle style, Color color) => style.copyWith(
    color: color,
    fontFamily: theme.effectiveFontFamily.isEmpty
        ? null
        : theme.effectiveFontFamily,
    fontFeatures: const [FontFeature.tabularFigures()],
    leadingDistribution: TextLeadingDistribution.even,
  );
}

/// One row of a menu the system bar opens: something before its words, the
/// words, and a value at its end.
class _LineMenuRow extends StatelessWidget {
  const _LineMenuRow({required this.title, this.leading, this.trailing});

  final Widget? leading;
  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final look = _LineLook.of(context);
    final bar = look.bar;
    return Container(
      height: bar.menuRow,
      padding: EdgeInsets.symmetric(horizontal: bar.itemInset),
      child: Row(
        children: [
          if (leading case final leading?) ...[
            leading,
            SizedBox(width: bar.itemInset),
          ],
          Expanded(
            child: Text(
              title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: look.words.copyWith(color: look.ink),
            ),
          ),
          if (trailing case final trailing?) ...[
            SizedBox(width: bar.itemInset),
            trailing,
          ],
        ],
      ),
    );
  }
}

part of 'shell_osk_panel.dart';

/// What shows above a held key: its character, or the accented letters
/// a long press offered with the chosen one lit.
class _Bubble {
  const _Bubble(this.placed, [this.choices, this.selected = 0]);

  final OskPlacedKey placed;
  final List<String>? choices;
  final int selected;

  int get _count => choices?.length ?? 1;

  double get cellWidth => math.max(placed.rect.width + 12, 48.0);

  double get width => cellWidth * _count;

  double left(double panelWidth) => (placed.rect.center.dx - cellWidth / 2)
      .clamp(0.0, math.max(0.0, panelWidth - width))
      .toDouble();
}

class _KeyPopup extends StatelessWidget {
  const _KeyPopup({
    required this.bubble,
    required this.capital,
    required this.width,
  });

  final _Bubble bubble;
  final bool capital;
  final double width;

  @override
  Widget build(BuildContext context) {
    final rect = bubble.placed.rect;
    final popupHeight = rect.height * 1.15;
    final choices = bubble.choices;
    String shown(String text) => capital ? text.toUpperCase() : text;
    final labels = choices == null
        ? [bubble.placed.spec.outputText(capital: capital)]
        : [for (final choice in choices) shown(choice)];
    final style = ShellText.cardTitle.copyWith(
      color: context.shellColors.panelText,
      fontSize: 37.5,
      fontWeight: FontWeight.w600,
      height: 1,
    );
    return Positioned(
      left: bubble.left(width),
      top: rect.top - popupHeight - 6,
      width: bubble.width,
      height: popupHeight,
      child: IgnorePointer(
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: context.shellColors.surfaceContainerHighest,
            borderRadius: context.shellTheme.borderRadius(14),
            border: Border.all(color: context.shellColors.hairline),
            boxShadow: const [
              BoxShadow(
                color: Color(0x40000000),
                blurRadius: 12,
                offset: Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              for (var index = 0; index < labels.length; index++)
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: choices != null && index == bubble.selected
                            ? context.shellTheme.accentPalette.container
                            : null,
                        borderRadius: context.shellTheme.borderRadius(10),
                      ),
                      child: Center(
                        child: Text(
                          labels[index],
                          softWrap: false,
                          style: choices != null && index == bubble.selected
                              ? style.copyWith(
                                  color: context
                                      .shellTheme
                                      .accentPalette
                                      .onContainer,
                                )
                              : style,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

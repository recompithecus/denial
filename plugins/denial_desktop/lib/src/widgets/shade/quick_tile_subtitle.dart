import 'package:flutter/widgets.dart';

/// A wide tile's second line: [text] where all of it fits, else [short].
class QuickTileSubtitle extends StatelessWidget {
  const QuickTileSubtitle(
    this.text, {
    required this.style,
    this.short,
    super.key,
  });

  final String text;
  final String? short;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final short = this.short;
    if (short == null) return _line(text);
    return LayoutBuilder(
      builder: (context, constraints) {
        final painter = TextPainter(
          text: TextSpan(
            text: text,
            style: DefaultTextStyle.of(context).style.merge(style),
          ),
          textDirection: Directionality.of(context),
          textScaler: MediaQuery.textScalerOf(context),
          locale: Localizations.maybeLocaleOf(context),
          maxLines: 1,
        )..layout();
        final fits = painter.width <= constraints.maxWidth;
        painter.dispose();
        return _line(fits ? text : short);
      },
    );
  }

  Widget _line(String line) =>
      Text(line, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
}

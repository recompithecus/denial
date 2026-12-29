import 'package:flutter/widgets.dart';

/// How recents shows the phone's load under the card.
enum ShellRecentsLoad {
  /// Denial's panel: per-core bars, bars for the GPU, memory and three
  /// temperatures, in small caps, coloured by load.
  bars,

  /// One strip of four numbers in the theme's touch body step ("CPU 13%",
  /// "GPU 19%", "RAM 6.3 GB", "Temp 48 °C"): names in the tertiary ink,
  /// values in the primary ink, tabular figures, no surface. The GPU shows
  /// its busy share, or its clock only when the share cannot be read; the
  /// temperature is the hotter of the CPU and the GPU; a value past its bad
  /// point is drawn in [ShellRecentsTokens.bad]. A chevron ends the strip
  /// when it opens an app.
  strip,
}

/// Recents on a phone: the cards' names, how a card fits the screen, and
/// the load under it.
///
/// Denial's values are what upstream's widgets draw.
@immutable
class ShellRecentsTokens {
  const ShellRecentsTokens({
    this.load = ShellRecentsLoad.bars,
    this.cardLabel = const TextStyle(
      fontSize: 17,
      fontWeight: FontWeight.w400,
      height: 1,
      decoration: TextDecoration.none,
    ),
    this.cardFitsRoom = false,
    this.sampleBlend = const Duration(milliseconds: 320),
    this.chevron = 24,
    this.bad = const Color(0xffd2453b),
  });

  /// Denial's recents, as upstream draws it.
  static const ShellRecentsTokens denial = ShellRecentsTokens();

  final ShellRecentsLoad load;

  /// An app's name above its card, in the primary ink. Null takes the
  /// theme's touch title step.
  final TextStyle? cardLabel;

  /// True: the card shrinks, when it must, so its name sits the small space
  /// under the status bar and the load fits between the card and the
  /// screen's bottom. False: the card is 0.63 of the screen, centred, as
  /// upstream has it.
  final bool cardFitsRoom;

  /// A new sample glides from the last one this long; zero writes it at once.
  final Duration sampleBlend;

  /// With [ShellRecentsLoad.strip]: the chevron's size.
  final double chevron;

  /// With [ShellRecentsLoad.strip]: the ink of a value past its bad point.
  final Color bad;
}

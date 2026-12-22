import 'package:flutter/widgets.dart';

/// The phone's lock screen: the PIN stage and its keypad, the PIN dots,
/// the links under the pad, and the hint when a finger is not recognised.
/// The clock and date are [ShellTextRoles]' `lockClock` and `lockDate`.
/// Key sizes follow the space the pad gets, so a key's text and gaps are
/// shares of its size. Durations are as tuned; a widget that follows the
/// user's animation speed scales them where it reads them.
///
/// Denial's values are what upstream's widgets draw.
@immutable
class ShellLockTokens {
  const ShellLockTokens({
    this.stageScrim = 0.42,
    this.stageInsets = const EdgeInsets.fromLTRB(24, 16, 24, 20),
    this.stageGlyph = 20,
    this.stageGlyphGap = 12,
    this.title = const TextStyle(
      fontSize: 21,
      height: 1.15,
      fontWeight: FontWeight.w500,
      letterSpacing: -0.2,
    ),
    this.titleGap = 22,
    this.dotsGap = 16,
    this.messageHeight = 18,
    this.message = const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
    this.padGap = 32,
    this.dot = 13,
    this.dotSpacing = 9,
    this.dotStroke = 1.4,
    this.columnGap = 0.3,
    this.rowGap = 0.18,
    this.digitShare = 0.42,
    this.digitWeight = FontWeight.w300,
    this.lettersBox = 0.15,
    this.lettersShare = 0.12,
    this.lettersWeight = FontWeight.w600,
    this.lettersTracking = 0.024,
    this.lettersInk = 0.72,
    this.keyRest = 0.11,
    this.keyRestDisabled = 0.06,
    this.keyPressed = 0.32,
    this.keyPressedGlass = 0.24,
    this.keyDisabledInk = 0.38,
    this.plainKeyPressed = 0.16,
    this.keyGlyphShare = 0.32,
    this.keyRelease = const Duration(milliseconds: 260),
    this.textKey = const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
    this.link = const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
    this.linkPadding = const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
    this.hintTop = 76,
    this.hintMaxWidth = 420,
    this.hintPadding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    this.hintRadius = 16,
    this.hintBorder = 0.6,
    this.hintGlyph = 24,
    this.hintGap = 10,
    this.hintText = const TextStyle(fontSize: 14),
    this.hintFade = const Duration(milliseconds: 150),
  });

  /// Denial's lock screen.
  static const ShellLockTokens denial = ShellLockTokens();

  /// Black over the wallpaper under the PIN stage, as an alpha.
  final double stageScrim;

  /// The stage's least distance from the screen's edges.
  final EdgeInsets stageInsets;

  /// The lock glyph above the title, and its gap to it.
  final double stageGlyph;
  final double stageGlyphGap;

  /// "Enter PIN"; light ink applies on top.
  final TextStyle title;

  /// The title to the dots, and the dots to the message line.
  final double titleGap;
  final double dotsGap;

  /// The line that says a PIN was wrong, kept at its height when empty.
  final double messageHeight;
  final TextStyle message;

  /// The message line to a docked pad.
  final double padGap;

  /// A PIN dot, the space each side of it, and its outline.
  final double dot;
  final double dotSpacing;
  final double dotStroke;

  /// Between two keys across and down, as shares of a key's size.
  final double columnGap;
  final double rowGap;

  /// A digit, as a share of its key, and its weight.
  final double digitShare;
  final FontWeight digitWeight;

  /// The letters under a digit: their line, their size and their tracking
  /// as shares of the key, their weight, and their ink as an alpha of the
  /// digit's.
  final double lettersBox;
  final double lettersShare;
  final FontWeight lettersWeight;
  final double lettersTracking;
  final double lettersInk;

  /// A plain key's disc at rest, enabled and not; pressed, plain and on
  /// glass; ink over a disabled key; all as alphas of the keys' ink.
  final double keyRest;
  final double keyRestDisabled;
  final double keyPressed;
  final double keyPressedGlass;
  final double keyDisabledInk;

  /// A glyph or word key's disc while pressed, as an alpha.
  final double plainKeyPressed;

  /// A glyph key's glyph, as a share of its key.
  final double keyGlyphShare;

  /// A key's press fading after the finger lifts.
  final Duration keyRelease;

  /// A word key ("Cancel"); the keys' ink applies on top.
  final TextStyle textKey;

  /// A link under the pad ("Use password").
  final TextStyle link;
  final EdgeInsets linkPadding;

  /// The hint when a finger is not recognised: its distance from the
  /// screen's top, its widest, padding, corners, outline (an alpha of the
  /// warning colour), glyph and gap, words and fade.
  final double hintTop;
  final double hintMaxWidth;
  final EdgeInsets hintPadding;
  final double hintRadius;
  final double hintBorder;
  final double hintGlyph;
  final double hintGap;
  final TextStyle hintText;
  final Duration hintFade;
}

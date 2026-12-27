import 'package:flutter/widgets.dart';

/// How the shell offers to clear a notification or close a dialog: with a
/// cross (Denial), or with a word where the cross was. A word is "Clear" on
/// a notification, "Clear all" on a group's head, "Hide" on a banner and
/// "Done" on a dialog. Swipes, a tap outside, Escape and the screen reader's
/// Dismiss stay as they are either way.
@immutable
class ShellClosingTokens {
  const ShellClosingTokens({
    this.words = false,
    this.fontSize = 16,
    this.weight = FontWeight.w500,
    this.secondaryInk = true,
    this.minExtent = 44,
    this.headGap = 22,
  });

  /// Denial's crosses.
  static const ShellClosingTokens denial = ShellClosingTokens();

  /// Words instead of crosses.
  final bool words;

  /// A word's text: size, weight, and the second ink (one step quieter than
  /// a notification's own actions) or the first.
  final double fontSize;
  final FontWeight weight;
  final bool secondaryInk;

  /// A word's least touch height and width, however small its text.
  final double minExtent;

  /// The least room before "Clear all" on a group's head.
  final double headGap;
}

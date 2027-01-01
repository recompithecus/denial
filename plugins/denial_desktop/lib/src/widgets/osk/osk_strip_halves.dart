import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/tokens.dart';

/// Where layout C's targets stand in the split keyboard's strip, in the
/// panel's coordinates: the strip runs along the keyboard's top edge, and
/// each target stands over a half, under a thumb. Over the left half the
/// microphone, where there is one, then a word; over the right half the
/// best word, over the space bar, then the third. Nothing stands over the
/// middle between the halves.
@immutable
class OskHalvesSlots {
  const OskHalvesSlots({
    required this.left,
    required this.best,
    required this.third,
    this.mic,
  });

  /// The slots over a board whose top letter row runs from [leftStart] to
  /// [leftEnd] on the left half and from [rightStart] to [rightEnd] on the
  /// right, in a strip [height] tall. With no [mic] the left word takes its
  /// room.
  factory OskHalvesSlots.over({
    required double leftStart,
    required double leftEnd,
    required double rightStart,
    required double rightEnd,
    required double height,
    bool mic = false,
  }) {
    final micRect = mic ? Rect.fromLTWH(leftStart, 0, micWidth, height) : null;
    final split = rightStart + (rightEnd - rightStart) / 2;
    return OskHalvesSlots(
      mic: micRect,
      left: Rect.fromLTRB(micRect?.right ?? leftStart, 0, leftEnd, height),
      best: Rect.fromLTRB(rightStart, 0, split, height),
      third: Rect.fromLTRB(split, 0, rightEnd, height),
    );
  }

  /// The microphone's slot, as wide as the split strip's side slots.
  static const double micWidth = 48;

  /// The microphone, at the left half's start; none until there is
  /// dictation.
  final Rect? mic;

  /// The second word, over the left half.
  final Rect left;

  /// The word a space commits, over the right half's start.
  final Rect best;

  /// The third word, at the right half's end.
  final Rect third;

  /// From the first word to the last: where an input method's candidates
  /// run as one row.
  Rect get words =>
      Rect.fromLTRB(left.left, left.top, third.right, left.bottom);
}

/// Layout C's suggestions: [words] (the best first) in [slots]. A word too
/// long for its slot shrinks to fit, down to [OskHalvesStrip.minWordSize],
/// then ends in an ellipsis. Touches beside the outer slots, out to the
/// panel's edges, reach them; the middle takes none.
class OskHalvesStrip extends StatelessWidget {
  const OskHalvesStrip({
    super.key,
    required this.slots,
    required this.words,
    required this.autoCommit,
    required this.onSelected,
  });

  final OskHalvesSlots slots;
  final List<String> words;

  /// A space commits the best word: it is drawn heavier.
  final bool autoCommit;
  final ValueChanged<String>? onSelected;

  /// The split strip's word size, and the smallest a long word shrinks to.
  static const double wordSize = 22;
  static const double minWordSize = 12;

  @override
  Widget build(BuildContext context) {
    String? at(int index) => index < words.length ? words[index] : null;
    final colors = context.shellColors;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        // The outer slots take touches out to the panel's edges.
        Widget slot(
          Rect rect,
          String? word, {
          bool best = false,
          bool toLeftEdge = false,
          bool toRightEdge = false,
        }) {
          final hit = Rect.fromLTRB(
            toLeftEdge ? 0 : rect.left,
            0,
            toRightEdge ? width : rect.right,
            constraints.maxHeight,
          );
          return Positioned.fromRect(
            rect: hit,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: word == null || onSelected == null
                  ? null
                  : () => onSelected!(word),
              child: Padding(
                padding: EdgeInsets.only(
                  left: rect.left - hit.left,
                  right: hit.right - rect.right,
                ),
                child: _FittedWord(
                  word: word ?? '',
                  weight: best && autoCommit
                      ? context.nameWeight(FontWeight.w600)
                      : context.textWeight(FontWeight.w400),
                ),
              ),
            ),
          );
        }

        final dividerHeight = math.min(26.0, constraints.maxHeight - 8);
        return Stack(
          children: [
            slot(slots.left, at(1), toLeftEdge: slots.mic == null),
            slot(slots.best, at(0), best: true),
            slot(slots.third, at(2), toRightEdge: true),
            Positioned(
              left: slots.third.left - 0.5,
              top: (constraints.maxHeight - dividerHeight) / 2,
              width: 1,
              height: dividerHeight,
              child: ColoredBox(color: colors.hairline),
            ),
          ],
        );
      },
    );
  }
}

/// [word] at [OskHalvesStrip.wordSize], or smaller where its slot is too
/// narrow, down to [OskHalvesStrip.minWordSize]; past that it is cut with
/// an ellipsis.
class _FittedWord extends StatelessWidget {
  const _FittedWord({required this.word, required this.weight});

  final String word;
  final FontWeight weight;

  static const double _padding = 6;

  @override
  Widget build(BuildContext context) {
    final style = ShellText.cardTitle.copyWith(
      color: context.shellColors.panelText,
      fontSize: OskHalvesStrip.wordSize,
      fontWeight: weight,
      height: 1,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final room = math.max(0.0, constraints.maxWidth - 2 * _padding);
        final size = fittedWordSize(
          word,
          style,
          room,
          textScaler: MediaQuery.textScalerOf(context),
        );
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: _padding),
          child: Center(
            child: Text(
              word,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: style.copyWith(fontSize: size),
            ),
          ),
        );
      },
    );
  }
}

/// The size [word] in [style] is drawn at to fit [room]: its own size where
/// it fits, else as much smaller as it needs, but no smaller than
/// [OskHalvesStrip.minWordSize].
@visibleForTesting
double fittedWordSize(
  String word,
  TextStyle style,
  double room, {
  TextScaler textScaler = TextScaler.noScaling,
}) {
  final size = style.fontSize ?? OskHalvesStrip.wordSize;
  if (word.isEmpty) return size;
  final painter = TextPainter(
    text: TextSpan(text: word, style: style),
    textDirection: TextDirection.ltr,
    textScaler: textScaler,
    maxLines: 1,
  )..layout();
  final natural = painter.width;
  painter.dispose();
  if (natural <= room) return size;
  return math.max(OskHalvesStrip.minWordSize, size * room / natural);
}

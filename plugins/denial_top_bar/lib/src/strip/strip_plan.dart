/// Where each part of the strip stands: a pure function of the bar's length
/// and of what the bar holds. Nothing here knows the output, its scale or
/// its side; a bar down a side hands in lengths measured downwards.
library;

/// One thing on the strip.
enum StripPart {
  tray,

  /// One numbered workspace of the full list.
  workspace,

  /// The one item that stands for all workspaces and opens their list.
  workspaces,
  media,
  mark,
  battery,

  /// One GPU or the CPU, by its index in [StripContent.load].
  load,

  /// Opens the menu of the parts that do not fit.
  more,
  clock,
}

/// What a bar gives up as it gets shorter, first to last. Each step keeps
/// the ones before it. Nothing is lost: the date is in the dashboard, the
/// media title in its menu, and the rest in More or in the workspaces' list.
enum StripStep {
  everything,
  noDate,
  mediaGlyph,
  loadInMore,
  workspacesTogether,
  trayAndMarksInMore,

  /// Past the design's list, for a bar shorter than it was drawn for: a long
  /// clock or large text on a narrow output.
  mediaInMore;

  bool gives(StripStep step) => index >= step.index;
}

/// The length of a part whose words change while it shows.
class StripLength {
  const StripLength(this.now, [double? most]) : most = most ?? now;

  /// What it takes with its present words.
  final double now;

  /// The most it takes. The step is chosen with it, so that a load going
  /// from 99 % to 100 % does not move the bar to another step and back.
  final double most;
}

/// What the bar holds, and how long each part is, its padding included.
class StripContent {
  const StripContent({
    required this.padding,
    required this.square,
    required this.clock,
    double? clockWithDate,
    this.tray = 0,
    this.workspaces = 0,
    this.workspacesTogether = 0,
    this.mediaTitle,
    this.media = false,
    this.marks = 0,
    this.battery,
    this.load = const [],
  }) : clockWithDate = clockWithDate ?? clock;

  /// The bar's own padding at each end.
  final double padding;

  /// A part that is a glyph or a workspace's number alone.
  final double square;
  final double clock;
  final double clockWithDate;

  /// How many tray items, workspaces and plugin marks there are.
  final int tray;
  final int workspaces;
  final int marks;
  final double workspacesTogether;

  final bool media;

  /// With its title beside the glyph; null where the title never shows.
  final double? mediaTitle;
  final double? battery;
  final List<StripLength> load;
}

/// One part and the stretch of the bar it takes, all of it to hit.
class StripSlot {
  const StripSlot(this.part, this.index, this.start, this.length);

  final StripPart part;

  /// Which of its kind: a tray item's place, a workspace from 1.
  final int index;
  final double start;
  final double length;

  double get end => start + length;

  @override
  String toString() => '${part.name}$index $start+$length';
}

class StripPlan {
  const StripPlan._({
    required this.step,
    required this.slots,
    required this.length,
    required this.fits,
  });

  final StripStep step;

  /// First to last along the bar, touching or apart, never overlapping.
  final List<StripSlot> slots;

  /// The bar's length, or what the parts need where that is more.
  final double length;

  /// False on a bar shorter than the last step needs: it scrolls.
  final bool fits;

  bool get date => !step.gives(StripStep.noDate);
  bool get mediaTitle => !step.gives(StripStep.mediaGlyph);
  bool get loadInMore => step.gives(StripStep.loadInMore);
  bool get trayAndMarksInMore => step.gives(StripStep.trayAndMarksInMore);
  bool get mediaInMore => step.gives(StripStep.mediaInMore);

  StripSlot? slot(StripPart part, [int? index]) {
    for (final slot in slots) {
      if (slot.part == part && (index == null || slot.index == index)) {
        return slot;
      }
    }
    return null;
  }
}

/// The first step whose parts fit [length].
StripPlan planStrip(double length, StripContent content) {
  for (final step in StripStep.values) {
    final (:leading, :trailing) = _partsAt(step, content);
    var need = 2 * content.padding;
    for (final (_, _, size) in leading.followedBy(trailing)) {
      need += size.most;
    }
    final fits = need <= length;
    if (!fits && step != StripStep.values.last) continue;
    final total = fits ? length : need;
    final slots = <StripSlot>[];
    var at = content.padding;
    for (final (part, index, size) in leading) {
      slots.add(StripSlot(part, index, at, size.now));
      at += size.now;
    }
    var back = total - content.padding;
    final last = <StripSlot>[];
    for (final (part, index, size) in trailing.reversed) {
      back -= size.now;
      last.add(StripSlot(part, index, back, size.now));
    }
    return StripPlan._(
      step: step,
      slots: List.unmodifiable(slots.followedBy(last.reversed)),
      length: total,
      fits: fits,
    );
  }
  throw StateError('unreachable: the last step always returns');
}

typedef _Sized = (StripPart, int, StripLength);

({List<_Sized> leading, List<_Sized> trailing}) _partsAt(
  StripStep step,
  StripContent c,
) {
  final square = StripLength(c.square);
  final loadInMore = step.gives(StripStep.loadInMore) && c.load.isNotEmpty;
  final glyphsInMore =
      step.gives(StripStep.trayAndMarksInMore) && c.tray + c.marks > 0;
  final mediaInMore = step.gives(StripStep.mediaInMore) && c.media;
  // One workspace is shorter than the item that would stand for it.
  final together =
      step.gives(StripStep.workspacesTogether) &&
      c.workspacesTogether < c.workspaces * c.square;
  final title = step.gives(StripStep.mediaGlyph) ? null : c.mediaTitle;
  return (
    leading: [
      if (!glyphsInMore)
        for (var i = 0; i < c.tray; i++) (StripPart.tray, i, square),
      if (together)
        (StripPart.workspaces, 0, StripLength(c.workspacesTogether))
      else
        for (var i = 1; i <= c.workspaces; i++)
          (StripPart.workspace, i, square),
    ],
    trailing: [
      if (c.media && !mediaInMore)
        (StripPart.media, 0, title == null ? square : StripLength(title)),
      if (!glyphsInMore)
        for (var i = 0; i < c.marks; i++) (StripPart.mark, i, square),
      if (c.battery case final battery?)
        (StripPart.battery, 0, StripLength(battery)),
      if (!loadInMore)
        for (final (i, load) in c.load.indexed) (StripPart.load, i, load),
      if (loadInMore || glyphsInMore || mediaInMore)
        (StripPart.more, 0, square),
      (
        StripPart.clock,
        0,
        StripLength(step.gives(StripStep.noDate) ? c.clock : c.clockWithDate),
      ),
    ],
  );
}

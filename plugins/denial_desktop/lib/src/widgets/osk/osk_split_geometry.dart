part of 'osk_geometry.dart';

/// Places [data]'s rows for a split [plan] in [size]: each row is laid out
/// as on an unsplit board [OskPlan.pitch] keys wide, then its right half
/// moves right by [OskPlan.shift]. The bottom row gives each half its own
/// space bar. The cluster's keys stand between the halves, in the rows'
/// bands; [topRow], the shortcut row, goes above the keys when the plan
/// shows it.
///
/// A touch between a half and the cluster goes to the nearer; without a
/// cluster, to the nearer half.
OskGeometry oskSplitLayout(
  List<OskRowData> data, {
  required OskPlan plan,
  required Size size,
  OskRowData? topRow,
}) {
  final count = data.length;
  final keyGap = plan.keyGap;
  final rowGap = plan.rowGap;
  final left = plan.padding.left;
  final pitch = plan.pitch;
  final boardWidth = 10 * pitch - keyGap;
  final cluster = plan.cluster;
  double heightOf(int index) =>
      index == count - 1 ? plan.rowHeight : plan.rowHeight * oskTallRow;
  final top =
      size.height -
      plan.padding.bottom -
      rowGap * (count - 1) -
      List.generate(count, heightOf).fold(0.0, (sum, h) => sum + h);
  final showTopRow = topRow != null && plan.shortcutRow;

  final rows = <List<OskPlacedKey>>[];
  final seams = <OskSeam>[];
  var y = top;
  for (var index = 0; index < count; index++) {
    final row = data[index];
    final height = heightOf(index);
    final hitTop = index == 0 && !showTopRow ? 0.0 : y - rowGap / 2;
    final hitBottom = index == count - 1
        ? size.height
        : y + height + rowGap / 2;
    final halves =
        (index == count - 1 ? _ownSpaceBars(row, left, pitch, keyGap) : null) ??
        _halves(row, left, boardWidth, keyGap);
    final lefts = [for (final key in halves.left) _at(key, y, height)];
    final rights = [
      for (final key in halves.right)
        _at(key, y, height).translate(plan.shift, 0),
    ];
    final leftEnd = lefts.isEmpty ? left : lefts.last.right;
    final rightStart = rights.isEmpty ? size.width : rights.first.left;
    final seamLeft = cluster == null
        ? (leftEnd + rightStart) / 2
        : (leftEnd + cluster.left) / 2;
    final seamRight = cluster == null
        ? (leftEnd + rightStart) / 2
        : (cluster.left + cluster.width + rightStart) / 2;
    rows.add([
      ..._hits(
        halves.left.map((k) => k.spec),
        lefts,
        keyGap,
        Rect.fromLTRB(0, hitTop, seamLeft, hitBottom),
      ),
      ..._hits(
        halves.right.map((k) => k.spec),
        rights,
        keyGap,
        Rect.fromLTRB(seamRight, hitTop, size.width, hitBottom),
      ),
    ]);
    seams.add(OskSeam(hitTop, hitBottom, leftEnd, rightStart));
    y += height + rowGap;
  }

  final shortcuts = <OskPlacedKey>[
    if (cluster != null) ..._clusterKeys(cluster, rows, seams, keyGap),
  ];
  if (showTopRow) {
    final height = oskShortcutRowSpace - rowGap;
    shortcuts.addAll(
      OskGeometry._placeRow(
        topRow.keys,
        left: left,
        width: size.width - plan.padding.horizontal,
        inset: 0,
        y: top - rowGap - height,
        height: height,
        keyGap: keyGap,
        hit: Rect.fromLTRB(0, 0, size.width, top - rowGap / 2),
      ),
    );
  }
  final first = rows.first;
  return OskGeometry._(
    rows,
    shortcuts,
    <OskPlacedKey>[for (final row in rows) ...row, ...shortcuts],
    // A finger must leave its key by a quarter key before it slides on.
    first.first.rect.width * 0.25,
    size,
    first.length < 2 ? pitch : first[1].rect.left - first[0].rect.left,
    count < 2 ? plan.rowHeight + rowGap : heightOf(0) + rowGap,
    seams: seams,
    shift: plan.shift,
  );
}

/// A key's spec and where it is across the row, before the row's height
/// is known.
typedef _Span = ({OskKeySpec spec, double left, double width});

Rect _at(_Span key, double y, double height) =>
    Rect.fromLTWH(key.left, y, key.width, height);

/// The row laid out across the unsplit board, cut after its middle key.
({List<_Span> left, List<_Span> right}) _halves(
  OskRowData row,
  double left,
  double boardWidth,
  double keyGap,
) {
  final inset = row.columns > 0
      ? row.sideKeys * (boardWidth + keyGap) / row.columns
      : math.min(row.sideInset, boardWidth * 0.08);
  final spans = _spans(row.keys, left + inset, boardWidth - 2 * inset, keyGap);
  final cut = (spans.length + 1) ~/ 2;
  return (left: spans.sublist(0, cut), right: spans.sublist(cut));
}

/// The bottom row as two rows five pitches wide, each with its own space
/// bar; null for a row without a space bar.
({List<_Span> left, List<_Span> right})? _ownSpaceBars(
  OskRowData row,
  double left,
  double pitch,
  double keyGap,
) {
  final halves = oskSplitBottomRow(row);
  if (halves == null) return null;
  final width = 5 * pitch - keyGap;
  return (
    left: _spans(halves.left, left, width, keyGap),
    right: _spans(halves.right, left + 5 * pitch, width, keyGap),
  );
}

List<_Span> _spans(
  List<OskKeySpec> keys,
  double left,
  double width,
  double keyGap,
) {
  final flex = keys.fold<int>(0, (sum, key) => sum + key.flex);
  final unit = (width - keyGap * (keys.length - 1)) / flex;
  var x = left;
  final spans = <_Span>[];
  for (final spec in keys) {
    final keyWidth = unit * spec.flex;
    spans.add((spec: spec, left: x, width: keyWidth));
    x += keyWidth + keyGap;
  }
  return spans;
}

/// Keys at [rects], their touches reaching out to [hit]'s sides.
List<OskPlacedKey> _hits(
  Iterable<OskKeySpec> specs,
  List<Rect> rects,
  double keyGap,
  Rect hit,
) {
  final list = specs.toList();
  return [
    for (var i = 0; i < list.length; i++)
      OskPlacedKey(
        list[i],
        rects[i],
        Rect.fromLTRB(
          i == 0 ? hit.left : rects[i].left - keyGap / 2,
          hit.top,
          i == list.length - 1 ? hit.right : rects[i].right + keyGap / 2,
          hit.bottom,
        ),
      ),
  ];
}

/// The cluster's keys in the bands of [rows].
Iterable<OskPlacedKey> _clusterKeys(
  OskCluster cluster,
  List<List<OskPlacedKey>> rows,
  List<OskSeam> seams,
  double keyGap,
) sync* {
  final step = cluster.cellWidth + keyGap;
  for (final cell in cluster.cells) {
    if (cell.row >= rows.length || rows[cell.row].isEmpty) continue;
    final band = rows[cell.row].first.rect;
    final seam = seams[cell.row];
    final x = cluster.left + cell.column * step;
    final rect = Rect.fromLTWH(x, band.top, cluster.cellWidth, band.height);
    final seamLeft = (seam.left + cluster.left) / 2;
    final seamRight = (cluster.left + cluster.width + seam.right) / 2;
    yield OskPlacedKey(
      cell.spec,
      rect,
      Rect.fromLTRB(
        cell.column == 0 ? seamLeft : x - keyGap / 2,
        seam.top,
        cell.column == cluster.columns - 1
            ? seamRight
            : x + cluster.cellWidth + keyGap / 2,
        seam.bottom,
      ),
      inCluster: true,
    );
  }
}

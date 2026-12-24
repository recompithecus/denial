part of 'clock_face.dart';

/// Lays [time] out at its own size but takes 1/[factor] of its height, with
/// the baseline scaled to match: type set [factor] times larger lays out like
/// the plain size and grows upward from where it stands, painting above the
/// box. [lead] rides [gap] above the grown time: above its line, or above
/// its digits when [digits] gives their height.
class _GrowUp extends MultiChildRenderObjectWidget {
  _GrowUp({
    required this.factor,
    required this.gap,
    this.digits,
    required Widget time,
    Widget? lead,
  }) : super(children: [time, ?lead]);

  final double factor;
  final double gap;
  final double? digits;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderGrowUp(factor, gap, digits);

  @override
  void updateRenderObject(BuildContext context, _RenderGrowUp renderObject) {
    renderObject
      ..factor = factor
      ..gap = gap
      ..digits = digits;
  }
}

class _GrowUpParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderGrowUp extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _GrowUpParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _GrowUpParentData> {
  _RenderGrowUp(this._factor, this._gap, this._digits);

  double _factor;
  double _gap;
  double? _digits;

  set digits(double? value) {
    if (value == _digits) {
      return;
    }
    _digits = value;
    markNeedsLayout();
  }

  set factor(double value) {
    if (value == _factor) {
      return;
    }
    _factor = value;
    markNeedsLayout();
  }

  set gap(double value) {
    if (value == _gap) {
      return;
    }
    _gap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _GrowUpParentData) {
      child.parentData = _GrowUpParentData();
    }
  }

  BoxConstraints _childConstraints(BoxConstraints constraints) =>
      BoxConstraints(maxWidth: constraints.maxWidth);

  double _widest(double Function(RenderBox child) width) {
    var result = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      result = math.max(result, width(child));
    }
    return result;
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      _widest((child) => child.getMinIntrinsicWidth(double.infinity));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _widest((child) => child.getMaxIntrinsicWidth(double.infinity));

  @override
  double computeMinIntrinsicHeight(double width) =>
      (firstChild?.getMinIntrinsicHeight(width) ?? 0.0) / _factor;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      (firstChild?.getMaxIntrinsicHeight(width) ?? 0.0) / _factor;

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final time = firstChild;
    if (time == null) {
      return constraints.smallest;
    }
    final childConstraints = _childConstraints(constraints);
    final size = time.getDryLayout(childConstraints);
    final width = _widest(
      (child) => child.getDryLayout(childConstraints).width,
    );
    return constraints.constrain(Size(width, size.height / _factor));
  }

  @override
  void performLayout() {
    final time = firstChild;
    if (time == null) {
      size = constraints.smallest;
      return;
    }
    final childConstraints = _childConstraints(constraints);
    time.layout(childConstraints, parentUsesSize: true);
    final lead = childAfter(time);
    lead?.layout(childConstraints, parentUsesSize: true);
    size = constraints.constrain(
      Size(
        math.max(time.size.width, lead?.size.width ?? 0.0),
        time.size.height / _factor,
      ),
    );
    final baseline =
        time.getDistanceToBaseline(TextBaseline.alphabetic, onlyReal: true) ??
        time.size.height;
    final top = baseline / _factor - baseline;
    (time.parentData! as _GrowUpParentData).offset = Offset(
      (size.width - time.size.width) / 2,
      top,
    );
    if (lead != null) {
      final digits = _digits;
      final above = digits == null ? top : top + baseline - digits;
      (lead.parentData! as _GrowUpParentData).offset = Offset(
        (size.width - lead.size.width) / 2,
        above - _gap - lead.size.height,
      );
    }
  }

  @override
  double? computeDistanceToActualBaseline(TextBaseline baseline) =>
      defaultComputeDistanceToFirstActualBaseline(baseline);

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

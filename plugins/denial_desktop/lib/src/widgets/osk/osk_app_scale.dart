import 'package:flutter/widgets.dart';

/// Draws [child] [scale] times larger in the room it is given: the child
/// is laid out in that room divided by [scale] and painted scaled back up,
/// as deniald draws an app at App size. Touches reach it in its own units.
/// The view's size stays as it is (the keyboard decides from it whether to
/// split, as the metrics do); its insets shrink with the child's units.
/// At a scale of 1 [child] is returned as it is.
class OskAppScale extends StatelessWidget {
  const OskAppScale({super.key, required this.scale, required this.child});

  final double scale;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (scale == 1.0) return child;
    final media = MediaQuery.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => FittedBox(
        fit: BoxFit.fill,
        alignment: Alignment.topLeft,
        child: SizedBox(
          width: constraints.maxWidth / scale,
          height: constraints.maxHeight / scale,
          child: MediaQuery(
            data: media.copyWith(
              padding: media.padding / scale,
              viewPadding: media.viewPadding / scale,
              viewInsets: media.viewInsets / scale,
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}

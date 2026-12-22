import 'package:flutter/widgets.dart';

import '../../widgets/back_gesture_layer.dart';

/// The drawer's list over its search field, which sits at the bottom by the
/// thumb and stays while the list scrolls, with the system Back over both:
/// the drawer covers home, which has no Back of its own.
///
/// While a search shows results the list runs from the bottom up
/// ([reverse]): the best match sits next to the field.
class HomeDrawerScrollView extends StatelessWidget {
  const HomeDrawerScrollView({
    super.key,
    required this.top,
    required this.footer,
    required this.onBack,
    required this.onUserScroll,
    this.reverse = false,
    this.controller,
    this.physics,
    required this.slivers,
    this.overlay,
  });

  /// Over the list and the field, under the Back gesture: a photo's
  /// preview.
  final Widget? overlay;

  /// The room the status bar takes, over which the list never scrolls.
  final Widget top;

  /// The field and the space under it, which follows the keyboard.
  final Widget footer;
  final VoidCallback onBack;

  /// A finger started to scroll the list.
  final VoidCallback onUserScroll;

  /// The list starts at the bottom, next to the field.
  final bool reverse;
  final ScrollController? controller;
  final ScrollPhysics? physics;
  final List<Widget> slivers;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Column(
          children: [
            top,
            Expanded(
              child: NotificationListener<ScrollStartNotification>(
                onNotification: (notification) {
                  if (notification.dragDetails != null) onUserScroll();
                  return false;
                },
                child: CustomScrollView(
                  controller: controller,
                  physics: physics,
                  reverse: reverse,
                  slivers: slivers,
                ),
              ),
            ),
            footer,
          ],
        ),
        if (overlay case final overlay?) Positioned.fill(child: overlay),
        MobileBackGestureLayer(onBack: onBack),
      ],
    );
  }
}

import 'package:flutter/widgets.dart';

import '../../widgets/back_gesture_layer.dart';

/// The drawer's list under its search field, which stays while the list
/// scrolls, with the system Back over both: the drawer covers home, which
/// has no Back of its own.
class HomeDrawerScrollView extends StatelessWidget {
  const HomeDrawerScrollView({
    super.key,
    required this.header,
    required this.onBack,
    required this.onUserScroll,
    this.controller,
    this.physics,
    required this.slivers,
  });

  final Widget header;
  final VoidCallback onBack;

  /// A finger started to scroll the list.
  final VoidCallback onUserScroll;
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
            header,
            Expanded(
              child: NotificationListener<ScrollStartNotification>(
                onNotification: (notification) {
                  if (notification.dragDetails != null) onUserScroll();
                  return false;
                },
                child: CustomScrollView(
                  controller: controller,
                  physics: physics,
                  slivers: slivers,
                ),
              ),
            ),
          ],
        ),
        MobileBackGestureLayer(onBack: onBack),
      ],
    );
  }
}

part of 'app_flight_layer.dart';

/// One flight: the window, then the glass a new app opens on, then the icon.
/// The window draws under the glass so its first frame can fade in where
/// the glass was without fading the window itself, which would allocate a
/// layer for a rectangle that changes every frame.
class _FlightView extends StatelessWidget {
  const _FlightView({
    required this.flight,
    required this.split,
    required this.over,
    required this.glass,
  });

  final _Flight flight;
  final SplitWindows? split;

  /// Windows riding on the flying app's card, such as its dialog.
  final List<DenialWindow> over;

  /// The new app's glass, drawn in place under the card's clip.
  final Widget glass;

  @override
  Widget build(BuildContext context) {
    final window = flight.window;
    final icon = flight.icon;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (window != null && !flight.handedOver)
          WindowBackdropMotion(
            motion: flight.pose,
            child: PosedWindow(
              pose: flight.pose,
              child: split != null
                  ? PhoneSplitStage(windows: split!)
                  : over.isEmpty
                  ? WindowSurface(
                      window: window,
                      contentPadding: const EdgeInsets.only(
                        top: ReferenceShellMetrics.statusBarHeight,
                      ),
                    )
                  : Stack(
                      fit: StackFit.expand,
                      children: [
                        for (final shown in [window, ...over])
                          WindowSurface(
                            key: ValueKey<int>(shown.objectId),
                            window: shown,
                            // Glass would hide the app beneath.
                            applyBackdrop: shown == window,
                            contentPadding: const EdgeInsets.only(
                              top: ReferenceShellMetrics.statusBarHeight,
                            ),
                          ),
                      ],
                    ),
            ),
          ),
        if (flight.placeholder)
          ClipRRect(clipper: _PoseClipper(flight.pose), child: glass),
        if (icon != null)
          RectFollower(
            rect: flight.iconRect,
            // Drawn at the home icon's own size, the icon shares home's
            // decoded image and shows on the flight's first frame.
            size: Size.square(
              flight.hasIcon
                  ? HomeTileMetrics.icon
                  : _AppFlightLayerState._placeholderIcon,
            ),
            child: FadeTransition(opacity: flight.iconFade, child: icon),
          ),
      ],
    );
  }
}

class _Flight {
  _Flight({
    required TickerProvider vsync,
    required this.requestId,
    required this.label,
    required this.itemId,
    required this.anchor,
    required this.hasIcon,
    required this.placeholder,
    required this.icon,
    required Rect from,
    this.window,
  }) : rect = motor.MotionController<Rect>(
         motion: ShellSprings.appOpen,
         vsync: vsync,
         converter: const RectCenterSizeConverter(),
         initialValue: from,
       ),
       ready = motor.SingleMotionController(
         motion: ShellSprings.contentFade,
         vsync: vsync,
         initialValue: placeholder ? 0 : 1,
       ),
       pose = ValueNotifier(WindowPose(from, 0, opacity: 0));

  /// The launch flying this app to the screen; null while it flies home.
  int? requestId;

  /// The app the deck handed over to fly home, until it lands.
  int? homeOf;

  /// The app's name while it opens, for assistive technology.
  String? label;

  /// The home item hidden while this flight draws it.
  final String? itemId;

  /// The icon, or card, this flight grows from and returns to.
  final Rect anchor;
  final bool hasIcon;

  /// A new app opens on glass until its first frame arrives.
  final bool placeholder;
  final Widget? icon;
  DenialWindow? window;

  _Heading heading = _Heading.open;
  bool grabbed = false;

  /// How far the card has grown from its anchor, 0 to 1.
  double grown = 0;

  /// The launch is complete and the shell shows the app; only the glass,
  /// if any, is still fading.
  bool handedOver = false;
  bool landed = false;

  final motor.MotionController<Rect> rect;

  /// The new app's first frame replacing its glass, 0 to 1.
  final motor.SingleMotionController ready;

  final ValueNotifier<WindowPose> pose;
  final iconRect = ValueNotifier(Rect.zero);
  final iconOpacity = ValueNotifier(0.0);
  final glassOpacity = ValueNotifier(0.0);
  late final Animation<double> iconFade = Animation.fromValueListenable(
    iconOpacity,
  );
  late final Animation<double> glassFade = Animation.fromValueListenable(
    glassOpacity,
  );

  void dispose() {
    rect.dispose();
    ready.dispose();
    pose.dispose();
    iconRect.dispose();
    iconOpacity.dispose();
    glassOpacity.dispose();
  }
}

class _PoseClipper extends CustomClipper<RRect> {
  _PoseClipper(this.pose) : super(reclip: pose);

  final ValueListenable<WindowPose> pose;

  @override
  RRect getClip(Size size) => RRect.fromRectAndRadius(
    pose.value.rect,
    Radius.circular(pose.value.radius),
  );

  @override
  bool shouldReclip(_PoseClipper oldClipper) =>
      !identical(oldClipper.pose, pose);
}

/// A centre-and-size velocity as the [Rect] the converter normalizes to it.
Rect _velocityRect(List<double> v) => Rect.fromLTRB(
  v[0] - v[2] / 2,
  v[1] - v[3] / 2,
  v[0] + v[2] / 2,
  v[1] + v[3] / 2,
);

double _ease(double t) {
  final x = t.clamp(0.0, 1.0);
  return x * x * (3 - 2 * x);
}

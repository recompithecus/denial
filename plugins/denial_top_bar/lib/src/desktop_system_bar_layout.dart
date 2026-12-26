part of 'desktop_system_bar.dart';

enum _SystemBarPart { tray, workspaces, modules }

/// Places the tray at the bar's start, the modules at its end and the
/// workspaces in its middle.
///
/// On an output too short for that, the workspaces leave the middle by as
/// much as the modules need. When that is not enough either, the modules and
/// the tray keep the room there is and scroll inside it, so that nothing
/// covers anything else or leaves the output.
class _SystemBarLayout extends MultiChildLayoutDelegate {
  _SystemBarLayout({required this.horizontal});

  static const double _gap = _DesktopSystemBarContent._cardGap;

  /// One tray icon and its card.
  static const double _leastTray = 46;

  final bool horizontal;

  @override
  void performLayout(Size size) {
    final length = horizontal ? size.width : size.height;
    final breadth = horizontal ? size.height : size.width;
    double lay(_SystemBarPart part, double room) {
      final longest = math.max(0.0, room);
      final laid = layoutChild(
        part,
        horizontal
            ? BoxConstraints(
                maxWidth: longest,
                minHeight: breadth,
                maxHeight: breadth,
              )
            : BoxConstraints(
                minWidth: breadth,
                maxWidth: breadth,
                maxHeight: longest,
              ),
      );
      return horizontal ? laid.width : laid.height;
    }

    void place(_SystemBarPart part, double start) =>
        positionChild(part, horizontal ? Offset(start, 0) : Offset(0, start));

    final hasTray = hasChild(_SystemBarPart.tray);
    final hasWorkspaces = hasChild(_SystemBarPart.workspaces);
    final trayRoom = hasTray ? _leastTray + _gap : 0.0;
    final workspaces = hasWorkspaces
        ? lay(_SystemBarPart.workspaces, length - trayRoom)
        : 0.0;
    final modules = lay(
      _SystemBarPart.modules,
      length - trayRoom - (hasWorkspaces ? workspaces + _gap : 0),
    );
    place(_SystemBarPart.modules, length - modules);

    var trayEnd = length - modules - _gap;
    if (hasWorkspaces) {
      final start = math.max(
        trayRoom,
        math.min((length - workspaces) / 2, trayEnd - workspaces),
      );
      place(_SystemBarPart.workspaces, start);
      trayEnd = start - _gap;
    }
    if (hasTray) {
      lay(_SystemBarPart.tray, trayEnd);
      place(_SystemBarPart.tray, 0);
    }
  }

  @override
  bool shouldRelayout(_SystemBarLayout oldDelegate) =>
      oldDelegate.horizontal != horizontal;
}

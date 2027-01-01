// The shell components the UI sheet shows, each the real widget with the
// data a person would see. Only the app menu is put together here, of its own
// rows and styles: it draws nothing until a MenuAnchor opens it.
import 'package:denial_desktop/src/desktop/desktop_menu_style.dart';
import 'package:denial_desktop/src/launcher/app_menu_actions.dart';
import 'package:denial_desktop/src/launcher/widgets/app_undo_bar.dart';
import 'package:denial_desktop/src/state/mobile_quick_tile_layout.dart';
import 'package:denial_desktop/src/widgets/shade/liquid_range_bar.dart';
import 'package:denial_desktop/src/widgets/shade/quick_settings_tiles.dart';
import 'package:denial_desktop/src/widgets/notification_banner.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/theme.dart';
import 'package:material_ui/material_ui.dart';

/// The shade's grid at a phone's shade width (350 lp), as the shade lays
/// it out.
final QuickTileGridGeometry shadeGrid = QuickSettingsGridMetrics.forWidth(
  350,
  1,
);

void _none() {}

/// Two wide tiles and two small ones: on and off of each.
Widget quickTiles() {
  final g = shadeGrid;
  Widget sized(double width, Widget child) =>
      SizedBox(width: width, height: g.capsule, child: child);
  return SizedBox(
    width: g.wide * 2 + g.gutter,
    child: Wrap(
      spacing: g.gutter,
      runSpacing: g.gutter,
      children: [
        sized(
          g.wide,
          const QuickTile(
            icon: Icons.wifi_rounded,
            title: 'Wi-Fi',
            subtitle: 'Home',
            active: true,
            wide: true,
            onTap: _none,
            onDetails: _none,
          ),
        ),
        sized(
          g.wide,
          const QuickTile(
            icon: Icons.bluetooth_rounded,
            title: 'Bluetooth',
            subtitle: 'Off',
            active: false,
            wide: true,
            onTap: _none,
            onDetails: _none,
          ),
        ),
        sized(
          g.column,
          const QuickTile(
            icon: Icons.flashlight_on_rounded,
            title: 'Flashlight',
            active: true,
            onTap: _none,
          ),
        ),
        sized(
          g.column,
          const QuickTile(
            icon: Icons.airplanemode_active_rounded,
            title: 'Airplane mode',
            active: false,
            onTap: _none,
          ),
        ),
      ],
    ),
  );
}

/// The shade's round buttons: Settings, Edit, Power.
Widget shadeActions() => const ShadeActions(
  onOpenSettings: _none,
  onEdit: _none,
  onSave: _none,
  onOpenPower: _none,
);

/// The brightness bar at 60 %.
Widget brightnessBar(ShellThemeData theme) => SizedBox(
  width: shadeGrid.wide * 2 + shadeGrid.gutter,
  height: shadeGrid.capsule,
  child: LiquidRangeBar(
    icon: Icons.brightness_6_rounded,
    value: 0.6,
    trackColor: theme.colors.brightnessTrack,
    onChanged: (_) {},
    onChangeEnd: (_) {},
  ),
);

/// The launcher's app menu, App info under the pointer or Uninstall armed.
Widget appMenu({bool pointed = false, bool armed = false}) => Builder(
  builder: (context) {
    final l10n = context.l10n;
    Widget row(String label, {bool pointed = false, bool armed = false}) =>
        MenuItemButton(
          style: desktopMenuButtonStyle(context, destructive: armed),
          statesController: WidgetStatesController({
            if (pointed) WidgetState.hovered,
          }),
          onPressed: _none,
          child: DesktopMenuLabel(label),
        );
    // The panel a MenuAnchor makes of this style.
    final style = desktopMenuStyle(context, viewHeight: 420);
    T of<T extends Object>(WidgetStateProperty<T?>? property) =>
        property!.resolve(const {})!;
    return Material(
      color: of(style.backgroundColor),
      shadowColor: of(style.shadowColor),
      surfaceTintColor: of(style.surfaceTintColor),
      elevation: of(style.elevation),
      shape: of(style.shape).copyWith(side: of(style.side)),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: of(style.padding),
        child: IntrinsicWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              row('New window'),
              const DesktopMenuDivider(),
              row(l10n.homeAppMenuAppInfo, pointed: pointed),
              row(l10n.homeAppMenuHide),
              row(
                armed
                    ? l10n.homeAppMenuClickToUninstall
                    : l10n.homeAppMenuUninstall,
                armed: armed,
              ),
            ],
          ),
        ),
      ),
    );
  },
);

/// The undo bar after an app was hidden.
Widget undoBar() => AppUndoBar(
  undo: ValueNotifier<AppUndo?>(
    AppUndo('Camera is hidden from home', onUndo: _none),
  ),
);

const DesktopNotification _message = DesktopNotification(
  id: 1,
  sender: ':1.42',
  appName: 'Messages',
  appIcon: '',
  summary: 'Laure',
  body: 'Running ten minutes late, start without me',
  actions: [
    DesktopNotificationAction(key: 'default', label: 'Open'),
    DesktopNotificationAction(key: 'reply', label: 'Reply'),
    DesktopNotificationAction(key: 'read', label: 'Mark as read'),
  ],
  urgency: DesktopNotificationUrgency.normal,
  category: 'im.received',
  desktopEntry: '',
  imagePath: '',
  imageData: null,
  resident: false,
  transient: false,
  suppressSound: false,
  actionIcons: false,
  soundName: '',
  soundFile: '',
  x: 0,
  y: 0,
  hasPosition: false,
  progress: 0,
  hasProgress: false,
  expireTimeoutMs: -1,
);

/// A message as the phone's heads-up card shows it.
Widget notificationCard({bool mobile = true}) => SizedBox(
  width: mobile ? 400 - 2 * 12 : 380,
  child: NotificationCard(
    notification: _message,
    mobile: mobile,
    onDismiss: _none,
    onDefaultAction: _none,
    onAction: (_) {},
  ),
);

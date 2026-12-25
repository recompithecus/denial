import 'dart:async';

import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../launcher/app_menu_actions.dart';
import 'desktop_menu_style.dart';

/// What the launcher's app menu did last, with Undo for a hidden app. The
/// launcher shows it at its bottom edge.
final desktopAppMenuUndoProvider = Provider<ValueNotifier<AppUndo?>>((ref) {
  final undo = ValueNotifier<AppUndo?>(null);
  ref.onDispose(undo.dispose);
  return undo;
});

/// The rows [DesktopAppMenu] shows after App info: the app's page in its
/// store or its website, Hide app and Uninstall, each only when the app has
/// something for it to do.
class DesktopAppMenuExtras {
  DesktopAppMenuExtras(this._ref, {required this.onLeave});

  final WidgetRef _ref;

  /// Closes the launcher for what opens in front of it.
  final VoidCallback onLeave;

  DesktopApp? _app;
  DesktopAppDetails _details = DesktopAppDetails.none;

  /// Reads what [app] can do, before its menu opens. False when another app
  /// was asked for meanwhile.
  Future<bool> load(DesktopApp app) async {
    _app = app;
    final details = await loadAppMenuDetails(_ref, app);
    if (!identical(_app, app)) return false;
    _details = details;
    return true;
  }

  List<Widget> rows(DesktopApp app) {
    final page = _details.storePage;
    return [
      if (page != null)
        _MenuRow(
          (l10n) => page is WebsiteLink
              ? l10n.homeAppMenuOpenWebsite
              : l10n.homeAppMenuOpenInStore,
          onPressed: (_) {
            onLeave();
            openStorePage(_ref, _details);
          },
        ),
      _MenuRow(
        (l10n) => l10n.homeAppMenuHide,
        onPressed: (l10n) => unawaited(_hide(app, l10n)),
      ),
      if (_details.installer case final installer?)
        _UninstallRow(
          key: ValueKey(app.id),
          onUninstall: (l10n) => unawaited(_uninstall(app, installer, l10n)),
        ),
    ];
  }

  Future<void> _hide(DesktopApp app, AppLocalizations l10n) async {
    final undo = _ref.read(desktopAppMenuUndoProvider);
    final hidden = await hideApp(_ref, app);
    undo.value = hidden == null
        ? AppUndo(l10n.homeAppMenuHideFailed(app.name))
        : AppUndo(
            l10n.homeAppMenuHidden(app.name),
            onUndo: () => unawaited(showAppAgain(_ref, hidden)),
          );
  }

  Future<void> _uninstall(
    DesktopApp app,
    DesktopAppInstaller installer,
    AppLocalizations l10n,
  ) async {
    final undo = _ref.read(desktopAppMenuUndoProvider);
    undo.value = AppUndo(l10n.homeAppMenuUninstalling(app.name));
    final failure = await uninstallApp(_ref, installer);
    if (failure != null) debugPrint('App menu: $failure');
    undo.value = AppUndo(
      failure == null
          ? l10n.homeAppMenuUninstalled(app.name)
          : l10n.homeAppMenuUninstallFailed(app.name),
    );
  }
}

class _MenuRow extends StatelessWidget {
  const _MenuRow(
    this.label, {
    required this.onPressed,
    this.destructive = false,
    this.closes = true,
  });

  final String Function(AppLocalizations l10n) label;
  final void Function(AppLocalizations l10n) onPressed;
  final bool destructive;
  final bool closes;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return MenuItemButton(
      style: desktopMenuButtonStyle(context, destructive: destructive),
      closeOnActivate: closes,
      onPressed: () => onPressed(l10n),
      child: DesktopMenuLabel(label(l10n)),
    );
  }
}

/// Uninstall asks for a second click, in red, and in no font of a theme
/// package.
class _UninstallRow extends StatefulWidget {
  const _UninstallRow({super.key, required this.onUninstall});

  final void Function(AppLocalizations l10n) onUninstall;

  @override
  State<_UninstallRow> createState() => _UninstallRowState();
}

class _UninstallRowState extends State<_UninstallRow> {
  bool _armed = false;

  @override
  Widget build(BuildContext context) => ShellTrustedControls(
    child: _MenuRow(
      (l10n) =>
          _armed ? l10n.homeAppMenuClickToUninstall : l10n.homeAppMenuUninstall,
      destructive: _armed,
      closes: _armed,
      onPressed: _armed
          ? widget.onUninstall
          : (_) => setState(() => _armed = true),
    ),
  );
}

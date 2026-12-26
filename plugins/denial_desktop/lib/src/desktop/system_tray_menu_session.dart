part of 'system_tray_module.dart';

class _SystemTrayMenuSession {
  const _SystemTrayMenuSession({required this.owner, required this.dismiss});

  final Object owner;
  final VoidCallback dismiss;
}

final _systemTrayMenuSessionProvider =
    NotifierProvider<_SystemTrayMenuSessionController, _SystemTrayMenuSession?>(
      _SystemTrayMenuSessionController.new,
    );

class _SystemTrayMenuSessionController
    extends Notifier<_SystemTrayMenuSession?> {
  final Set<int> _menuPointerDowns = <int>{};

  @override
  _SystemTrayMenuSession? build() => null;

  void show(Object owner, VoidCallback dismiss) {
    final previous = state;
    if (previous != null && !identical(previous.owner, owner)) {
      previous.dismiss();
    }
    state = _SystemTrayMenuSession(owner: owner, dismiss: dismiss);
  }

  void clear(Object owner) {
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      // The item left with its menu open: no provider changes in a build.
      scheduleMicrotask(() {
        if (ref.mounted) clear(owner);
      });
      return;
    }
    if (identical(state?.owner, owner)) {
      state = null;
    }
  }

  void dismiss() {
    final current = state;
    if (current == null) {
      return;
    }
    state = null;
    current.dismiss();
  }

  void noteMenuPointerDown(int pointer) {
    _menuPointerDowns.add(pointer);
  }

  bool takeMenuPointerDown(int pointer) {
    return _menuPointerDowns.remove(pointer);
  }
}

/// Passively observes client and Flutter clicks while an application menu is
/// open.
///
/// This surface owns no pointer area. The compositor reports client clicks
/// ([shellClientPointerPressesProvider]), while Flutter's global pointer route
/// observes shell clicks after hit testing. The original target receives
/// either event without requiring a second click.
class SystemTrayMenuDismissLayer extends ConsumerStatefulWidget {
  const SystemTrayMenuDismissLayer({super.key});

  @override
  ConsumerState<SystemTrayMenuDismissLayer> createState() =>
      _SystemTrayMenuDismissLayerState();
}

class _SystemTrayMenuDismissLayerState
    extends ConsumerState<SystemTrayMenuDismissLayer> {
  late final _SystemTrayMenuSessionController _menuSessions;

  @override
  void initState() {
    super.initState();
    _menuSessions = ref.read(_systemTrayMenuSessionProvider.notifier);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_handlePointerEvent);
  }

  void _handlePointerEvent(PointerEvent event) {
    if (event is! PointerDownEvent ||
        ref.read(_systemTrayMenuSessionProvider) == null) {
      return;
    }
    scheduleMicrotask(() {
      if (!mounted || _menuSessions.takeMenuPointerDown(event.pointer)) {
        return;
      }
      _menuSessions.dismiss();
    });
  }

  @override
  void dispose() {
    GestureBinding.instance.pointerRouter.removeGlobalRoute(
      _handlePointerEvent,
    );
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = ref.watch(_systemTrayMenuSessionProvider) != null;
    ref.listen(shellClientPointerPressesProvider, (_, _) {
      _menuSessions.dismiss();
    });
    return ShellInputRegion(
      debugLabel: 'System tray menu dismissal',
      active: active,
      pointerPolicy: ShellPointerPolicy.none,
      keyboardPolicy: ShellKeyboardPolicy.capture,
      observeClientPointerPresses: true,
      child: const SizedBox.shrink(key: systemTrayMenuDismissLayerKey),
    );
  }
}

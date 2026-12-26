// The phone's home, lock and notification surfaces as scenes a test can
// pump under any theme: home with names on, the app drawer, a folder, the
// hold menus, the home editor, the lock screen (bare, with notifications,
// with its PIN stage), the PIN pad, the notification cards and the shade's
// history. Simon's settings: dark, his accent, roundness 1.2, transparency
// off.
import 'package:denial_desktop/src/features/default_shell/panel_composition.dart';
import 'package:denial_desktop/src/launcher/home_drag_controller.dart';
import 'package:denial_desktop/src/launcher/home_grid_geometry.dart';
import 'package:denial_desktop/src/launcher/home_interactions.dart';
import 'package:denial_desktop/src/launcher/home_resize_controller.dart';
import 'package:denial_desktop/src/launcher/widgets/home_app_drawer.dart';
import 'package:denial_desktop/src/launcher/widgets/home_app_menu_layer.dart';
import 'package:denial_desktop/src/launcher/widgets/home_drawer_recent.dart';
import 'package:denial_desktop/src/launcher/widgets/home_folder_panel.dart';
import 'package:denial_desktop/src/launcher/widgets/home_backdrop.dart';
import 'package:denial_desktop/src/launcher/widgets/home_grid_page.dart';
import 'package:denial_desktop/src/launcher/widgets/home_page_editor.dart';
import 'package:denial_desktop/src/state/osk_shape.dart';
import 'package:denial_desktop/src/state/phone_desk.dart';
import 'package:denial_desktop/src/state/reference_shell_controller.dart';
import 'package:denial_desktop/src/state/reference_shell_profile.dart';
import 'package:denial_desktop/src/state/reference_shell_state.dart';
import 'package:denial_desktop/src/widgets/lock/lock_screen_layer.dart';
import 'package:denial_desktop/src/widgets/notification_banner.dart';
import 'package:denial_desktop/src/widgets/shade/mobile_notification_history.dart';
import 'package:denial_flutter_sdk/applications.dart';
import 'package:denial_flutter_sdk/glass_configuration.dart';
import 'package:denial_flutter_sdk/localization.dart';
import 'package:denial_flutter_sdk/models.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:denial_flutter_sdk/shell_color_scheme.dart';
import 'package:denial_flutter_sdk/shell_theme.dart';
import 'package:denial_flutter_sdk/state.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/gestures.dart' show GestureBinding;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The phone at scale 2.25: upright and turned.
const surfacePortrait = Size(540, 1195);
const surfaceLandscape = Size(1195, 540);

/// The key of the box every scene draws in.
const surfaceBoard = ValueKey('surface-board');

/// One surface: what to pump, and what to do once it is up.
typedef SurfaceScene = ({
  String name,
  Widget Function(Size size, SurfaceProps props) build,
  List<Object> Function() overrides,
  Future<void> Function(WidgetTester tester, Size size, SurfaceProps props)?
  then,
});

/// Things a scene and its follow-up share.
class SurfaceProps {
  final interactions = _Interactions();
}

ShellThemeData surfaceTheme(
  ShellDesignTokens tokens, {
  ShellColorScheme colors = ShellColorScheme.dark,
  ShellTransparencyMode transparency = ShellTransparencyMode.off,
}) => ShellThemeData(
  colors: colors,
  accent: const Color(0xffd0bcff),
  cornerRadiusScale: 1.2,
  windowCornerRadiusScale: 0.5,
  transparencyMode: transparency,
  panelOpacity: 0.5,
  cardOpacity: 0.4421052631578947,
  tokens: tokens,
);

/// Pumps [scene] at [size] under the theme [tokens], dark or in [colors].
/// [face] is the family text with none of its own resolves to, as the
/// phone's fallback list does; null keeps the test font. [textScale] and
/// [locale] set the reader's text size and language, [transparency] the
/// user's material.
Future<void> pumpSurface(
  WidgetTester tester,
  SurfaceScene scene,
  Size size,
  ShellDesignTokens tokens, {
  String? face,
  ShellColorScheme colors = ShellColorScheme.dark,
  double textScale = 1,
  Locale? locale,
  ShellTransparencyMode transparency = ShellTransparencyMode.off,
  Color backdrop = const Color(0xff000000),
  bool resampled = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  // Denial's Flutter resamples a finger's path, in tests by a clock that is
  // not the one they stamp their touches with: a swipe up then ends with a
  // speed down, now and then. test/lock_swipe_test.dart has it as a phone does.
  GestureBinding.instance.resamplingEnabled = resampled;
  addTearDown(() => GestureBinding.instance.resamplingEnabled = true);
  final theme = surfaceTheme(
    tokens,
    colors: colors,
    transparency: transparency,
  );
  final props = SurfaceProps();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        referenceShellProvider.overrideWith(_Shell.new),
        launcherSourcesProvider.overrideWithValue(const []),
        oskShapeProvider.overrideWithValue((split: false, height: 1.0)),
        effectiveShellPresentationProvider.overrideWithValue(
          ReferenceShellProfile.mobile,
        ),
        clockProvider.overrideWith((ref) => Stream.value(_now)),
        ...scene.overrides().cast(),
      ],
      child: MaterialApp(
        locale: locale,
        debugShowCheckedModeBanner: false,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        theme: ThemeData(fontFamily: face),
        home: ShellTheme(
          data: theme,
          child: MediaQuery(
            data: MediaQueryData(
              size: size,
              disableAnimations: true,
              textScaler: textScale == 1
                  ? TextScaler.noScaling
                  : TextScaler.linear(textScale),
            ),
            child: DefaultTextStyle(
              style: theme.text.base.copyWith(fontFamily: face),
              child: RepaintBoundary(
                key: surfaceBoard,
                child: SizedBox.fromSize(
                  size: size,
                  child: ColoredBox(
                    color: backdrop,
                    child: scene.build(size, props),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 600));
  await scene.then?.call(tester, size, props);
}

/// The fingers and mice a scene leaves down, for the next one of a test.
final _pointers = <Future<void> Function()>[];

/// Lets [release] end a pointer that stays for the rest of the scene.
void holdPointer(Future<void> Function() release) {
  if (_pointers.isEmpty) addTearDown(_releasePointers);
  _pointers.add(release);
}

Future<void> _releasePointers() async {
  final held = [..._pointers];
  _pointers.clear();
  for (final release in held) {
    await release();
  }
}

/// Lets the services' timers run out after a scene.
Future<void> settleSurface(WidgetTester tester) async {
  await _releasePointers();
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(minutes: 10));
}

final _now = DateTime(2026, 12, 20, 9, 41);

class _Shell extends ReferenceShellController {
  @override
  ReferenceShellState build() => ReferenceShellState.initial(
    ShellState(
      windows: const [],
      windowSnapshotSequence: 0,
      locked: ref.watch(_lockedProvider),
    ),
  );
}

class _Locked extends Notifier<bool> {
  @override
  bool build() => false;
  void lock() => state = true;
}

final _lockedProvider = NotifierProvider<_Locked, bool>(_Locked.new);

class _Host implements HomeGridHost {
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Interactions implements HomeInteractions {
  @override
  final folders = HomeFolderController();
  @override
  final drag = HomeDragController(_Host());
  @override
  final resize = HomeResizeController(_Host());
  @override
  final hiddenItems = ValueNotifier<Set<String>>(const {});
  @override
  bool get drawerEnabled => true;
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Grid extends HomeGridController {
  _Grid(this.slots);
  final List<HomeGridItem?> slots;
  @override
  Future<HomeGridState> build() async => HomeGridState(slots: slots, pages: 1);
}

/// What a scene asked the notifications to clear or hide, in order:
/// `dismiss:id`, `history:id`, `group:key` or `hide:id`. A test clears it.
final surfaceCleared = <String>[];

/// The replies a scene handed to deniald, and whether it can take them. A test
/// clears it.
final surfaceReplies = <(int, String)>[];
bool surfaceTakesReplies = true;

class _Notes extends DesktopNotificationsController {
  _Notes(
    this.notes, {
    this.preview = NotificationPreviewMode.full,
    this.banners = const [],
  });
  final List<DesktopNotification> notes;
  final NotificationPreviewMode preview;

  /// The IDs of those that show as a banner.
  final List<int> banners;

  /// Deniald shows [note], new or once more. It takes the banner when it alerts.
  void shows(DesktopNotification note) {
    final others = state.history.where((it) => it.notification.id != note.id);
    state = state.copyWith(
      active: {...state.active, note.id: note},
      history: [
        DesktopNotificationRecord(notification: note, sequence: 99, unread: true),
        ...others,
      ],
      bannerQueue: [
        if (note.alert) note.id,
        ...state.bannerQueue.where((id) => !note.alert || id != note.id),
      ],
    );
  }

  /// Deniald closes one.
  void closes(int id) => state = state.copyWith(
    active: {...state.active}..remove(id),
    history: [
      ...state.history.where((it) => it.notification.id != id),
    ],
    bannerQueue: [...state.bannerQueue.where((other) => other != id)],
  );

  @override
  bool invokeAction(int notificationId, String actionKey) {
    surfaceCleared.add('action:$notificationId:$actionKey');
    return true;
  }

  @override
  bool invokeDefaultAction(int notificationId) {
    surfaceCleared.add('open:$notificationId');
    return true;
  }

  @override
  bool reply(int notificationId, String text) {
    if (surfaceTakesReplies) surfaceReplies.add((notificationId, text));
    return surfaceTakesReplies;
  }

  @override
  bool dismiss(int notificationId) {
    surfaceCleared.add('dismiss:$notificationId');
    return true;
  }

  @override
  bool dismissFromHistory(int notificationId) {
    surfaceCleared.add('history:$notificationId');
    return true;
  }

  @override
  bool dismissGroupFromHistory(String groupKey) {
    surfaceCleared.add('group:$groupKey');
    return true;
  }

  @override
  void hideBanner(int notificationId) {
    surfaceCleared.add('hide:$notificationId');
    super.hideBanner(notificationId);
  }

  @override
  DesktopNotificationsState build() => DesktopNotificationsState(
    lockPreview: preview,
    bannerQueue: banners,
    active: {for (final note in notes) note.id: note},
    history: [
      for (final (index, note) in notes.indexed)
        DesktopNotificationRecord(
          notification: note,
          sequence: notes.length - index,
          unread: false,
        ),
    ],
  );
}

/// Locked, with a six-digit PIN and a fingerprint reader.
class _Auth extends AuthenticationController {
  @override
  AuthenticationState build() {
    super.build();
    return const AuthenticationState(
      synchronized: true,
      locked: true,
      available: true,
      busy: false,
      attemptId: 0,
      cooldown: Duration.zero,
      statusMessage: null,
      prompt: null,
      resultMessage: null,
      resultIsError: false,
      pinLength: 6,
      fingerprintReader: true,
      fingerprintAvailable: true,
      fingerprintWanted: true,
    );
  }
}

HomeGridItem _app(String name) => HomeGridItem.app(
  DesktopApp(
    id: '$name.desktop',
    name: name,
    exec: name,
    desktopPath: '/x/$name.desktop',
    categories: const [],
  ),
);

const _names = [
  'Calls', 'Camera', 'Clock', 'Files', 'Firefox', 'Korri', 'Maps', //
  'Markup', 'Messages', 'Music', 'Packages', 'Photos', 'Settings',
  'Terminal', 'Weather', 'Wikipedia',
];

List<HomeGridItem> get _apps => [for (final name in _names) _app(name)];

final _folder = HomeGridItem.folder(
  id: 'folder-games',
  name: 'Games',
  apps: _apps.take(7).toList(),
);

DesktopNotification _note(
  int id,
  String app,
  String summary,
  String body, {
  int expireTimeoutMs = 0,
  String groupKey = '',
  List<DesktopNotificationAction> actions = const [],
  int minutesAgo = 0,
  bool alert = true,
  int answered = 0,
}) => DesktopNotification(
  id: id,
  sender: app,
  appName: app,
  appIcon: '',
  summary: summary,
  body: body,
  actions: actions,
  urgency: DesktopNotificationUrgency.normal,
  category: '',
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
  expireTimeoutMs: expireTimeoutMs,
  alert: alert,
  answered: answered,
  groupKey: groupKey,
  timeMs: _now.subtract(Duration(minutes: minutesAgo)).millisecondsSinceEpoch,
);

final _messages = _note(1, 'Messages', 'Laure', 'Dinner at 7? I booked it.');
final _shot = _note(2, 'Screenshots', 'Screenshot saved', 'Tap to share');
final _mail = _note(3, 'Mail', 'Your order has shipped', 'Arriving Tuesday.');

/// A message that pops up as a banner: it expires, so it is not history only.
final _popup = _note(
  4,
  'Messages',
  'Laure',
  'Dinner at 7? I booked it.',
  expireTimeoutMs: -1,
);

List<Object> _none() => const [];

/// The id a launch of [app] leaves in the history.
String recentIdOf(HomeGridItem app) => homeDrawerRecentId(app)!;

/// A launch history in memory.
class _Recents implements ApplicationRecentsStore {
  const _Recents(this.entries);
  final List<String> entries;
  @override
  Future<List<String>> readEntries() async => entries;
  @override
  Future<void> saveEntries(List<String> entries) async {}
}

/// The drawer's state: the grid with its choices, a launch history of
/// three apps, and no hidden apps.
List<Object> _drawerState() => [
  homeGridControllerProvider.overrideWith(() => _Grid(_apps)),
  applicationRecentsStoreProvider.overrideWithValue(
    _Recents([for (final app in _apps.take(3)) recentIdOf(app)]),
  ),
  homeDrawerHiddenAppsProvider.overrideWith((ref) async => const []),
];

List<Object> _locked({bool notes = false}) => [
  authenticationProvider.overrideWith(_Auth.new),
  desktopNotificationsProvider.overrideWith(
    () => _Notes(notes ? [_messages, _shot, _mail] : const []),
  ),
];

Widget _drawer(Size size) => HomeAppDrawer(
  openness: const AlwaysStoppedAnimation<double>(1),
  slots: _apps,
  offHome: const [],
  columns: size.width > size.height ? 7 : 4,
  onLaunch: (_, _) {},
  onHold: (_, _, _) {},
  onDrag: (_) {},
  onDragEnd: (_) {},
);

/// An app held in its folder: the menu has a way out of it.
SurfaceScene get folderHoldScene => _hold(fromDrawer: false, inFolder: true);

SurfaceScene _hold({required bool fromDrawer, bool inFolder = false}) => (
  name: fromDrawer ? 'drawer-hold' : 'home-hold',
  overrides: fromDrawer ? _drawerState : _none,
  build: (size, props) => HomeInteractionScope(
    interactions: props.interactions,
    child: Stack(
      fit: StackFit.expand,
      children: [if (fromDrawer) _drawer(size), const HomeAppMenuLayer()],
    ),
  ),
  then: (tester, size, props) async {
    props.interactions.drag.drag.value = HomeDrag(
      item: _app('Firefox'),
      iconSize: HomeTileMetrics.icon,
      source: fromDrawer ? -1 : 4,
      inFolder: inFolder,
      fromDrawer: fromDrawer,
      size: const Size(110, 134),
      grip: const Offset(55, 46),
      held: true,
      resting: true,
      anchor: Offset(size.width * 0.3, size.height * 0.45),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
  },
);

/// Home's first page with names on over a wallpaper of two tones (dark at
/// the top, light at the bottom) under home's own scrim: eight apps in the
/// top rows, and three apps and a folder in the bottom row.
Widget _home(Size size, SurfaceProps props) => HomeInteractionScope(
  interactions: props.interactions,
  child: Stack(
    fit: StackFit.expand,
    children: [
      const DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xff3d4a5c), Color(0xffb9a58c)],
          ),
        ),
      ),
      const CustomPaint(painter: HomeBackdropPainter()),
      Padding(
        padding: const EdgeInsets.only(top: 48, bottom: 72),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final geometry = HomeGridGeometry.forViewport(
              constraints.biggest,
              inset: 22,
            );
            final columns = geometry.columns;
            final top = _apps.take(columns * 2).toList();
            final bottom = [
              ..._apps.skip(top.length).take(columns - 1),
              _folder,
            ];
            return HomeGridPage(
              slots: [
                ...top,
                for (var i = top.length; i < (geometry.rows - 1) * columns; i++)
                  null,
                ...bottom,
              ],
              page: 0,
              geometry: geometry,
            );
          },
        ),
      ),
    ],
  ),
);

Widget _lock(Size size, SurfaceProps props) =>
    const LockScreenLayer(unlockProgress: kAlwaysDismissedAnimation);

/// Every scene, in the order a contact sheet shows them.
final List<SurfaceScene> surfaceScenes = [
  (
    name: 'drawer',
    overrides: _drawerState,
    build: (size, props) => _drawer(size),
    then: null,
  ),
  (
    name: 'folder',
    overrides: () => [
      homeGridControllerProvider.overrideWith(() => _Grid([_folder])),
    ],
    build: (size, props) => HomeInteractionScope(
      interactions: props.interactions,
      child: const HomeFolderPanel(),
    ),
    then: (tester, size, props) async {
      props.interactions.folders.show(
        _folder.id,
        Rect.fromCenter(
          center: Offset(size.width / 2, size.height / 4),
          width: 85,
          height: 85,
        ),
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    },
  ),
  (name: 'home', overrides: _none, build: _home, then: null),
  _hold(fromDrawer: false),
  _hold(fromDrawer: true),
  (
    name: 'editor',
    overrides: _none,
    build: (size, props) => HomeInteractionScope(
      interactions: props.interactions,
      child: HomePageEditor(
        slots: _apps.take(6).toList(),
        geometry: HomeGridGeometry.forViewport(
          Size(size.width, size.height - 120),
          inset: 22,
        ),
        pageCount: 2,
        page: 0,
        drawer: true,
        newAppsOnHome: false,
        keyboardOnOpen: false,
        showLabels: true,
        sharedBottomRow: true,
        onOpenPage: (_) {},
        onAddPage: () {},
        onRemovePage: (_) {},
        onDrawer: (_) {},
        onNewAppsOnHome: (_) {},
        onKeyboardOnOpen: (_) {},
        onShowLabels: (_) {},
        onSharedBottomRow: (_) {},
        onOpenWidgets: () {},
        onDone: () {},
      ),
    ),
    then: null,
  ),
  (name: 'lock', overrides: _locked, build: _lock, then: null),
  (
    name: 'lock-notes',
    overrides: () => _locked(notes: true),
    build: _lock,
    then: null,
  ),
  (
    name: 'lock-pin',
    overrides: () => _locked(notes: true),
    build: _lock,
    then: (tester, size, props) async {
      // From above the clock: a drag on a list of cards with more to show
      // scrolls it instead.
      await tester.flingFrom(
        Offset(size.width * 0.25, size.height * 0.1),
        Offset(0, -size.height * 0.6),
        2000,
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
    },
  ),
  (
    name: 'pinpad',
    overrides: _none,
    build: (size, props) => Center(
      child: SizedBox(
        width: 360,
        height: 520,
        child: PinKeypad(
          length: 6,
          filled: 2,
          ink: const Color(0xffffffff),
          deleteLabel: 'Delete',
          onDigit: (_) {},
          onDelete: () {},
          onClear: () {},
        ),
      ),
    ),
    then: null,
  ),
  (
    name: 'cards',
    overrides: _none,
    build: (size, props) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 80, 16, 0),
      child: Column(
        children: [
          MobileNotificationCard(
            notification: _messages,
            onDefaultAction: () {},
          ),
          const SizedBox(height: 10),
          MobileNotificationCard(notification: _shot, onDefaultAction: () {}),
        ],
      ),
    ),
    then: null,
  ),
  (
    name: 'banner',
    overrides: () => [
      desktopNotificationsProvider.overrideWith(
        () => _Notes([_popup], banners: [_popup.id]),
      ),
    ],
    build: (size, props) => const NotificationBannerLayer(mobile: true),
    then: (tester, size, props) async {
      // The banner comes in the frame after it is built.
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    },
  ),
  (
    name: 'history',
    overrides: () => _locked(notes: true),
    build: (size, props) => const Padding(
      padding: EdgeInsets.only(top: 120),
      child: MobileNotificationHistory(
        progress: kAlwaysCompleteAnimation,
        closed: false,
      ),
    ),
    then: null,
  ),
];

/// The lock screen with its notifications, its clock in [style].
SurfaceScene lockNotesScene(LockClockStyle style) => (
  name: 'lock-notes-${style.name}',
  overrides: () => [
    ..._locked(notes: true),
    shellSettingsProvider.overrideWith(() => _LockSettings(style)),
  ],
  build: _lock,
  then: null,
);

class _LockSettings extends ShellSettingsController {
  _LockSettings(this.style);
  final LockClockStyle style;
  @override
  ShellSettings build() =>
      ShellSettings(lockScreen: ShellLockScreenSettings(clockStyle: style));
}

/// The shade's history and the lock screen with one app's four
/// notifications and two single ones: a theme that groups per app draws a
/// group with its row limit and the rest counted. Not in [surfaceScenes]:
/// Denial's goldens draw the single cards only.
final List<SurfaceScene> notificationGroupScenes = [
  (
    name: 'history-grouped',
    overrides: _lockedChat,
    build: (size, props) => const Padding(
      padding: EdgeInsets.only(top: 120),
      child: MobileNotificationHistory(
        progress: kAlwaysCompleteAnimation,
        closed: false,
      ),
    ),
    then: null,
  ),
  (name: 'lock-grouped', overrides: _lockedChat, build: _lock, then: null),
];

const _replies = [
  DesktopNotificationAction(key: 'reply', label: 'Reply'),
  DesktopNotificationAction(key: 'read', label: 'Mark as read'),
];

DesktopNotification _laure(int id, String body, int minutesAgo) => _note(
  id,
  'Messages',
  'Laure',
  body,
  groupKey: 'Messages',
  actions: _replies,
  minutesAgo: minutesAgo,
);

/// One app that sent four, newest first, and two apps that sent one each:
/// a group with its row limit and a line for the rest, and groups of one.
final _chat = [
  _laure(11, 'Running ten minutes late, start without me', 0),
  _laure(12, 'Table by the window, the one with the plant', 1),
  _laure(13, 'Ordered you a flat white', 3),
  _laure(14, 'Are we still on for 11?', 9),
  _note(
    15,
    'Terminal',
    'Build finished on aka',
    'denial integration: 3,412 tests passed, 0 failed. The goldens match.',
    minutesAgo: 4,
  ),
  _mail,
];

/// Locked, with [_chat] in the history.
List<Object> _lockedChat() => [
  authenticationProvider.overrideWith(_Auth.new),
  desktopNotificationsProvider.overrideWith(() => _Notes(_chat)),
];

/// The lock screen with the first [count] of the grouped scenes'
/// notifications: one is a single card that fits.
SurfaceScene lockChatScene(int count) => (
  name: 'lock-chat-$count',
  overrides: () => [
    authenticationProvider.overrideWith(_Auth.new),
    desktopNotificationsProvider.overrideWith(
      () => _Notes(_chat.take(count).toList()),
    ),
  ],
  build: _lock,
  then: null,
);

/// The shade's history with [notes], unlocked.
SurfaceScene historyOfScene(String name, List<DesktopNotification> notes) => (
  name: name,
  overrides: () => [
    authenticationProvider.overrideWith(_Auth.new),
    desktopNotificationsProvider.overrideWith(() => _Notes(notes)),
  ],
  build: (size, props) => const Padding(
    padding: EdgeInsets.only(top: 120),
    child: MobileNotificationHistory(
      progress: kAlwaysCompleteAnimation,
      closed: false,
    ),
  ),
  then: null,
);

/// The lock screen with [notes], their content shown or [hidden].
SurfaceScene lockOfScene(
  String name,
  List<DesktopNotification> notes, {
  bool hidden = false,
}) => (
  name: name,
  overrides: () => [
    authenticationProvider.overrideWith(_Auth.new),
    desktopNotificationsProvider.overrideWith(
      () => _Notes(
        notes,
        preview: hidden
            ? NotificationPreviewMode.hidden
            : NotificationPreviewMode.full,
      ),
    ),
  ],
  build: _lock,
  then: null,
);

/// A note from [app] with [actions], [minutesAgo] old; one that [opens]
/// its app has a default action.
DesktopNotification surfaceNote(
  int id,
  String app,
  String summary,
  String body, {
  List<String> actions = const [],
  int minutesAgo = 0,
  bool opens = false,
}) => _note(
  id,
  app,
  summary,
  body,
  actions: [
    if (opens) const DesktopNotificationAction(key: 'default', label: ''),
    for (final (index, label) in actions.indexed)
      DesktopNotificationAction(key: 'a$index', label: label),
  ],
  minutesAgo: minutesAgo,
);

/// A chat that he can answer on its card.
DesktopNotification surfaceChatNote(
  int id,
  String summary,
  String body, {
  bool alert = true,
  int answered = 0,
}) => _note(
  id,
  'Messages',
  summary,
  body,
  expireTimeoutMs: -1,
  groupKey: summary,
  alert: alert,
  answered: answered,
  actions: const [
    DesktopNotificationAction(
      key: DesktopNotificationAction.replyKey,
      label: 'Reply',
    ),
    DesktopNotificationAction(key: 'done', label: 'Done'),
  ],
);

/// The shell's own banner, with nothing on it before [surfaceShows].
SurfaceScene get bannerLayer => (
  name: 'banner-layer',
  overrides: () => [
    authenticationProvider.overrideWith(_Auth.new),
    desktopNotificationsProvider.overrideWith(() => _Notes(const [])),
  ],
  build: (size, props) => const NotificationBannerLayer(mobile: true),
  then: null,
);

_Notes _notesOf(WidgetTester tester) =>
    ProviderScope.containerOf(
          tester.element(find.byKey(surfaceBoard)),
        ).read(desktopNotificationsProvider.notifier)
        as _Notes;

/// Deniald shows [note] in the scene on screen.
Future<void> surfaceShows(WidgetTester tester, DesktopNotification note) async {
  _notesOf(tester).shows(note);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// The keyboard stands [extent] pixels up in the scene on screen.
Future<void> surfaceKeyboard(WidgetTester tester, double extent) async {
  ProviderScope.containerOf(
    tester.element(find.byKey(surfaceBoard)),
  ).read(referenceShellProvider.notifier).reportEdgePanelExtent(extent);
  await tester.pump();
  await tester.pump();
}

/// The session of the scene on screen locks.
Future<void> surfaceLocks(WidgetTester tester) async {
  ProviderScope.containerOf(
    tester.element(find.byKey(surfaceBoard)),
  ).read(_lockedProvider.notifier).lock();
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// Deniald closes [id] in the scene on screen.
Future<void> surfaceCloses(WidgetTester tester, int id) async {
  _notesOf(tester).closes(id);
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

/// One notification from each of [apps] apps, the first the newest.
List<DesktopNotification> surfaceApps(int apps) => [
  for (var i = 0; i < apps; i++)
    surfaceNote(
      100 + i,
      'App $i',
      'Note from app $i',
      'Body $i',
      minutesAgo: i,
    ),
];

/// The grouped scenes' notifications: one app's four and two single ones.
List<DesktopNotification> get surfaceChat => _chat;

/// A banner wired as the shell wires it: "Hide" and the swipe up hide it,
/// a swipe aside clears it.
SurfaceScene get bannerOfScene => (
  name: 'banner-wired',
  overrides: () => [
    authenticationProvider.overrideWith(_Auth.new),
    desktopNotificationsProvider.overrideWith(
      () => _Notes([_popup, _mail], banners: [_popup.id]),
    ),
  ],
  build: (size, props) => const NotificationBannerLayer(mobile: true),
  then: (tester, size, props) async {
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
  },
);

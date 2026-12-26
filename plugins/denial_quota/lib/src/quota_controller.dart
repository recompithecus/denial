import 'dart:async';

import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'quota_overlay.dart';
import 'quota_reading.dart';
import 'quota_router.dart';

const defaultRouterAddress =
    'https://cliproxyapi.hummingbird-lake.ts.net/quota';

const routerAddressOption = TextOption(
  'denial_quota.routerUrl',
  initial: defaultRouterAddress,
);

/// The router's address; null when what the user typed is none.
final routerAddressProvider = Provider<Uri?>(
  (ref) => parseRouterAddress(
    ref.watch(shellSettingsProvider.select(routerAddressOption.read)),
  ),
);

/// Nothing typed is the default.
Uri? parseRouterAddress(String typed) {
  final text = typed.trim();
  final uri = Uri.tryParse(text.isEmpty ? defaultRouterAddress : text);
  return uri != null &&
          const {'http', 'https'}.contains(uri.scheme) &&
          uri.host.isNotEmpty
      ? Uri(
          scheme: uri.scheme,
          userInfo: uri.userInfo,
          host: uri.host,
          port: uri.hasPort ? uri.port : null,
          path: uri.path,
        )
      : null;
}

/// How requests go out.
final routerTransportProvider = Provider<RouterTransport>(
  (ref) => sendOverHttp,
);

/// The time on this device.
final quotaClockProvider = Provider<DateTime Function()>(
  (ref) =>
      () => DateTime.now().toUtc(),
);

enum QuotaLink {
  /// Nothing was asked yet.
  starting,
  online,

  /// The last reading failed.
  offline,

  /// The address is none.
  badAddress,
}

/// What this plugin knows, and when.
@immutable
final class QuotaState {
  const QuotaState({
    required this.link,
    required this.now,
    this.read,
    this.readAt,
    this.pinChanges = const {},
    this.spent = const {},
  });

  final QuotaLink link;

  /// Moves on while somebody looks.
  final DateTime now;

  /// The last reading as the router gave it, and when it came.
  final QuotaReading? read;
  final DateTime? readAt;

  /// Changes and refills the router confirmed since.
  final Map<String, PinChange> pinChanges;
  final Map<String, List<DateTime>> spent;

  /// The last reading with what the user did since.
  QuotaReading? get reading => switch (read) {
    null => null,
    final read => withoutSpent(withPinChanges(read, pinChanges), spent),
  };

  /// The router cannot be reached: its address may be why.
  bool get unreached => switch (link) {
    QuotaLink.offline || QuotaLink.badAddress => true,
    QuotaLink.starting || QuotaLink.online => false,
  };

  /// The router answers, but its own reading had stopped when it did.
  bool get stalled {
    final read = this.read, readAt = this.readAt;
    return read != null &&
        readAt != null &&
        readAt.difference(read.updatedAt) >= const Duration(minutes: 5);
  }

  /// The reading is current enough to act on.
  bool get live => link == QuotaLink.online && !stalled;

  QuotaState copyWith({
    QuotaLink? link,
    DateTime? now,
    QuotaReading? read,
    DateTime? readAt,
    Map<String, PinChange>? pinChanges,
    Map<String, List<DateTime>>? spent,
  }) => QuotaState(
    link: link ?? this.link,
    now: now ?? this.now,
    read: read ?? this.read,
    readAt: readAt ?? this.readAt,
    pinChanges: pinChanges ?? this.pinChanges,
    spent: spent ?? this.spent,
  );
}

final quotaProvider = NotifierProvider<QuotaController, QuotaState>(
  QuotaController.new,
);

/// Reads the router every two minutes for as long as something watches this:
/// the tile while quick settings shows, the page while Settings does.
final quotaPollProvider = Provider.autoDispose<void>((ref) {
  ref.watch(routerAddressProvider);
  final quota = ref.watch(quotaProvider.notifier);
  final timers = [
    // After the build that opened this: it may not change the state.
    Timer(Duration.zero, quota.readIfOld),
    Timer.periodic(const Duration(minutes: 2), (_) => quota.refresh()),
    // The countdowns and the reading's age.
    Timer.periodic(const Duration(seconds: 30), (_) => quota.tick()),
  ];
  ref.onDispose(() {
    for (final timer in timers) {
      timer.cancel();
    }
  });
});

/// A refill as it was first sent.
typedef _SentRefill = ({String group, String email, bool restarts});

final class QuotaController extends Notifier<QuotaState> {
  /// A shade opened twice in a row asks once.
  static const _fresh = Duration(seconds: 30);

  /// Confirmations remembered for a retry.
  static const _rememberedRefills = 32;

  Future<void>? _refreshing;
  final Map<String, _SentRefill> _sent = {};

  /// Those the router confirmed, so that a retry counts none twice.
  final Set<String> _confirmed = {};

  @override
  QuotaState build() {
    ref.listen(routerAddressProvider, (_, address) {
      // Another router has other accounts.
      _refreshing = null;
      state = _empty(address);
    });
    return _empty(ref.read(routerAddressProvider));
  }

  QuotaState _empty(Uri? address) => QuotaState(
    link: address == null ? QuotaLink.badAddress : QuotaLink.starting,
    now: _now,
  );

  DateTime get _now => ref.read(quotaClockProvider)();

  QuotaRouter? get _router => switch (ref.read(routerAddressProvider)) {
    null => null,
    final address => QuotaRouter(
      address,
      transport: ref.read(routerTransportProvider),
    ),
  };

  /// What is known now, for a press.
  QuotaState get current => state;

  /// An answer that sends the user to the address needs its row on the page.
  void _askAddress() =>
      state = state.copyWith(link: QuotaLink.badAddress, now: _now);

  void tick() => state = state.copyWith(now: _now);

  Future<void> readIfOld() async {
    final readAt = state.readAt;
    if (state.link == QuotaLink.online &&
        readAt != null &&
        _now.difference(readAt) < _fresh) {
      return tick();
    }
    await refresh();
  }

  /// Reads the router now; a call during a reading waits for that one.
  Future<void> refresh() async {
    final router = _router;
    if (router == null) return;
    await (_refreshing ??= _read(router));
  }

  Future<void> _read(QuotaRouter router) async {
    QuotaReading? reading;
    try {
      reading = await router.read();
    } on Exception {
      reading = null;
    }
    // Another address since: its own reading counts.
    if (!ref.mounted || ref.read(routerAddressProvider) != router.address) {
      return;
    }
    _refreshing = null;
    final now = _now;
    state = reading == null
        ? state.copyWith(link: QuotaLink.offline, now: now)
        : state.copyWith(
            link: QuotaLink.online,
            now: now,
            read: reading,
            readAt: now,
          );
  }

  /// Reads again after a change, past a reading that began before it.
  void _follow() => unawaited(
    Future<void>(() async {
      await _refreshing;
      if (ref.mounted) await refresh();
    }),
  );

  Future<PinOutcome> pin(String group, String email, PinMode mode) =>
      _change(group, (router) => router.pin(group, email, mode));

  Future<PinOutcome> unpin(String group) =>
      _change(group, (router) => router.unpin(group));

  Future<PinOutcome> _change(
    String group,
    Future<PinOutcome> Function(QuotaRouter router) send,
  ) async {
    final router = _router;
    if (router == null) {
      _askAddress();
      return const PinRefused(PinRefusal.noAddress);
    }
    final outcome = await send(router);
    if (!ref.mounted || ref.read(routerAddressProvider) != router.address) {
      return outcome;
    }
    final change = switch (outcome) {
      PinHeld(:final pin, :final applied) => PinSet(pin, applied: applied),
      PinGone() => PinCleared(_now),
      PinRefused() || PinUncertain() => null,
    };
    if (change != null) {
      state = state.copyWith(
        now: _now,
        pinChanges: {...state.pinChanges, group: change},
      );
    }
    _follow();
    return outcome;
  }

  /// Whether [requestId] was sent before: then it must go out again as it
  /// was, whatever the reading says now.
  bool sentRefill(String requestId) => _sent.containsKey(requestId);

  /// Spends one refill. A retry of [requestId] goes out as it first did.
  Future<RefillOutcome> refill({
    required String group,
    required String email,
    required bool restarts,
    required String requestId,
  }) async {
    final router = _router;
    if (router == null) {
      _askAddress();
      return const RefillRefused(RefillRefusal.noAddress);
    }
    final refill = _sent.putIfAbsent(
      requestId,
      () => (group: group, email: email, restarts: restarts),
    );
    if (_sent.length > _rememberedRefills) _sent.remove(_sent.keys.first);
    if (refill.group != group || refill.email != email) {
      return const RefillRefused(RefillRefusal.requestConflict);
    }
    final outcome = await router.refill(
      group: refill.group,
      email: refill.email,
      restarts: refill.restarts,
      requestId: requestId,
    );
    if (!ref.mounted || ref.read(routerAddressProvider) != router.address) {
      return outcome;
    }
    if (outcome is RefillSpent && _confirmed.add(requestId)) {
      final key = accountKey(group, email);
      state = state.copyWith(
        now: _now,
        spent: {
          ...state.spent,
          key: [...?state.spent[key], _now],
        },
      );
    }
    _follow();
    return outcome;
  }
}

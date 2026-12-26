import 'dart:async';

import 'package:denial_flutter_sdk/plugin_settings.dart';
import 'package:denial_flutter_sdk/settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'quota_overlay.dart';
import 'quota_reading.dart';
import 'quota_router.dart';

/// Empty until someone sets it: the router is on the user's own network.
const routerAddressOption = TextOption('denial_quota.routerUrl');

/// Where the router is, as far as the user has said.
@immutable
sealed class RouterAddress {
  const RouterAddress();
}

final class RouterUnset extends RouterAddress {
  const RouterUnset();
}

/// What was typed is no address.
final class RouterInvalid extends RouterAddress {
  const RouterInvalid();
}

final class RouterAt extends RouterAddress {
  const RouterAt(this.uri);

  final Uri uri;

  @override
  bool operator ==(Object other) => other is RouterAt && other.uri == uri;

  @override
  int get hashCode => uri.hashCode;
}

final routerAddressProvider = Provider<RouterAddress>(
  (ref) => parseRouterAddress(
    ref.watch(shellSettingsProvider.select(routerAddressOption.read)),
  ),
);

RouterAddress parseRouterAddress(String typed) {
  final text = typed.trim();
  if (text.isEmpty) return const RouterUnset();
  final uri = Uri.tryParse(text);
  if (uri == null ||
      !const {'http', 'https'}.contains(uri.scheme) ||
      uri.host.isEmpty) {
    return const RouterInvalid();
  }
  return RouterAt(
    Uri(
      scheme: uri.scheme,
      userInfo: uri.userInfo,
      host: uri.host,
      port: uri.hasPort ? uri.port : null,
      path: uri.path,
    ),
  );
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
  /// The user has given no address.
  noAddress,

  /// Nothing was asked yet.
  starting,
  online,

  /// The last reading failed.
  offline,

  /// What the user gave is no address.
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
    QuotaLink.noAddress || QuotaLink.offline || QuotaLink.badAddress => true,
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
/// the tile while quick settings shows, the page while Settings does. Without
/// an address there is nothing to read.
final quotaPollProvider = Provider.autoDispose<void>((ref) {
  if (ref.watch(routerAddressProvider) is! RouterAt) return;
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

  QuotaState _empty(RouterAddress address) => QuotaState(
    link: switch (address) {
      RouterUnset() => QuotaLink.noAddress,
      RouterInvalid() => QuotaLink.badAddress,
      RouterAt() => QuotaLink.starting,
    },
    now: _now,
  );

  DateTime get _now => ref.read(quotaClockProvider)();

  QuotaRouter? get _router => switch (ref.read(routerAddressProvider)) {
    RouterAt(:final uri) => QuotaRouter(
      uri,
      transport: ref.read(routerTransportProvider),
    ),
    RouterUnset() || RouterInvalid() => null,
  };

  /// Another address was set since [router] was asked: its answer is about
  /// accounts that no longer show.
  bool _left(QuotaRouter router) =>
      !ref.mounted ||
      ref.read(routerAddressProvider) != RouterAt(router.address);

  /// What is known now, for a press.
  QuotaState get current => state;

  /// An answer that sends the user to the address needs its row on the page.
  void _askAddress() =>
      state = _empty(ref.read(routerAddressProvider));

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
    if (_left(router)) return;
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
    if (_left(router)) return outcome;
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
    if (_left(router)) return outcome;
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

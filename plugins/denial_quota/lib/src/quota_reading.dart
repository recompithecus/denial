/// What the quota router's `GET /quota` says: the contract, and no judgement.
/// The rules came from Forgerie's account meters (`quotaData.ts`).
library;

/// A reading this plugin cannot use.
final class QuotaFormatException implements Exception {
  const QuotaFormatException(this.what);

  final String what;

  @override
  String toString() => 'The router sent a reading with a bad $what.';
}

final class QuotaReading {
  const QuotaReading({required this.updatedAt, required this.groups});

  /// Reads the body of `GET /quota`. A broken window or account refuses the
  /// whole reading. A broken pin or refill is left out of it.
  factory QuotaReading.fromJson(Object? json) {
    if (json is! Map || json['version'] != 1) {
      throw const QuotaFormatException('version');
    }
    return QuotaReading(
      updatedAt: _instant(json['updatedAt'], 'updatedAt'),
      groups: [
        for (final group in _list(json['providers'], 'providers'))
          QuotaGroup._fromJson(_map(group, 'provider')),
      ],
    );
  }

  final DateTime updatedAt;
  final List<QuotaGroup> groups;

  /// The groups whose account the user can pin. Antigravity routes for each
  /// model family, and a rotating pool has no account to pin.
  Iterable<QuotaGroup> get pinnable => groups.where(
    (group) => const {'claude', 'codex'}.contains(group.id) && !group.rotating,
  );

  QuotaGroup? group(String id) =>
      groups.where((group) => group.id == id).firstOrNull;

  QuotaReading map(QuotaGroup Function(QuotaGroup group) change) =>
      QuotaReading(updatedAt: updatedAt, groups: groups.map(change).toList());
}

/// The accounts of one service, of which the router uses one at a time.
final class QuotaGroup {
  const QuotaGroup({
    required this.id,
    required this.name,
    this.rotating = false,
    this.pin,
    required this.accounts,
  });

  factory QuotaGroup._fromJson(Map<Object?, Object?> json) => QuotaGroup(
    id: _text(json['id'], 'provider id'),
    name: _text(json['name'], 'provider name'),
    rotating: json['routing'] == 'rotating',
    pin: QuotaPin.tryRead(json['override']),
    accounts: [
      for (final account in _list(json['accounts'], 'accounts'))
        QuotaAccount._fromJson(_map(account, 'account')),
    ],
  );

  final String id;
  final String name;

  /// Requests go round all its accounts.
  final bool rotating;
  final QuotaPin? pin;
  final List<QuotaAccount> accounts;

  /// The account the router sends work to now.
  QuotaAccount? get inUse =>
      accounts.where((account) => account.selected).firstOrNull;

  QuotaAccount? account(String email) =>
      accounts.where((account) => account.isAt(email)).firstOrNull;

  QuotaGroup withPin(QuotaPin? pin) => QuotaGroup(
    id: id,
    name: name,
    rotating: rotating,
    pin: pin,
    accounts: accounts,
  );

  QuotaGroup map(QuotaAccount Function(QuotaAccount account) change) =>
      QuotaGroup(
        id: id,
        name: name,
        rotating: rotating,
        pin: pin,
        accounts: accounts.map(change).toList(),
      );
}

final class QuotaAccount {
  const QuotaAccount({
    required this.email,
    required this.available,
    required this.selected,
    required this.windows,
    this.refills,
  });

  factory QuotaAccount._fromJson(Map<Object?, Object?> json) => QuotaAccount(
    email: _text(json['email'], 'email'),
    available: _flag(json['available'], 'available'),
    selected: _flag(json['selected'], 'selected'),
    windows: [
      for (final window in _list(json['windows'], 'windows'))
        QuotaWindow._fromJson(_map(window, 'window')),
    ],
    refills: QuotaRefills._tryRead(json['resets']),
  );

  final String email;

  /// The router can send work to it.
  final bool available;
  final bool selected;
  final List<QuotaWindow> windows;
  final QuotaRefills? refills;

  bool isAt(String email) => this.email.toLowerCase() == email.toLowerCase();

  QuotaAccount copyWith({bool? selected, QuotaRefills? Function()? refills}) =>
      QuotaAccount(
        email: email,
        available: available,
        selected: selected ?? this.selected,
        windows: windows,
        refills: refills == null ? this.refills : refills(),
      );
}

/// An allowance that is spent and comes back.
final class QuotaWindow {
  const QuotaWindow({
    required this.id,
    required this.name,
    required this.remaining,
    this.resetsAt,
    this.length,
  });

  factory QuotaWindow._fromJson(Map<Object?, Object?> json) {
    _percent(json['usedPercent'], 'usedPercent');
    return QuotaWindow(
      id: _text(json['id'], 'window id'),
      name: _text(json['name'], 'window name'),
      remaining: _percent(json['remainingPercent'], 'remainingPercent'),
      resetsAt: json['resetsAt'] == null
          ? null
          : _instant(json['resetsAt'], 'resetsAt'),
      length: switch (json['lengthSeconds']) {
        final num seconds when seconds > 0 && seconds.isFinite => Duration(
          milliseconds: (seconds * 1000).round(),
        ),
        _ => null,
      },
    );
  }

  final String id;
  final String name;

  /// What is left, 0 to 100.
  final double remaining;
  final DateTime? resetsAt;

  /// How long it runs, when the router says so.
  final Duration? length;

  QuotaWindow refilled({required DateTime? resetsAt}) => QuotaWindow(
    id: id,
    name: name,
    remaining: 100,
    resetsAt: resetsAt,
    length: length,
  );
}

/// Banked resets of an account's windows. The router calls them resets; the
/// user reads "refills".
final class QuotaRefills {
  const QuotaRefills({
    required this.expiresAt,
    this.clears,
    required this.restartsWindows,
    this.applicableCount,
    this.cooldownUntil,
  });

  static QuotaRefills? _tryRead(Object? json) {
    if (json is! Map) return null;
    try {
      final expiresAt = [
        for (final at in _list(json['expiresAt'], 'resets.expiresAt'))
          _instant(at, 'resets.expiresAt'),
      ];
      if (expiresAt.isEmpty) return null;
      return QuotaRefills(
        expiresAt: expiresAt,
        clears: json['clears'] == null
            ? null
            : {
                for (final id in _list(json['clears'], 'resets.clears'))
                  _text(id, 'resets.clears'),
              },
        restartsWindows: _flag(json['restartsWindows'], 'restartsWindows'),
        applicableCount: switch (json['applicableCount']) {
          final int count when count >= 0 => count,
          _ => null,
        },
        cooldownUntil: tryInstant(json['cooldownUntil']),
      );
    } on QuotaFormatException {
      return null;
    }
  }

  /// One for each refill, the first to expire first.
  final List<DateTime> expiresAt;

  /// The windows one refills; null for all of them.
  final Set<String>? clears;

  /// Codex starts the windows over. Claude keeps their dates.
  final bool restartsWindows;

  /// How many the service would take now; null when it did not say.
  final int? applicableCount;

  /// The service takes none before this.
  final DateTime? cooldownUntil;

  QuotaRefills withExpiries(List<DateTime> expiresAt) => QuotaRefills(
    expiresAt: expiresAt,
    clears: clears,
    restartsWindows: restartsWindows,
    applicableCount: applicableCount,
    cooldownUntil: cooldownUntil,
  );
}

enum PinMode {
  /// Until the account's week is spent.
  untilDrained('until_drained'),
  hours12('hours12');

  const PinMode(this.wire);

  final String wire;

  static PinMode? of(Object? wire) =>
      values.where((mode) => mode.wire == wire).firstOrNull;
}

/// The account the user chose for a group.
sealed class QuotaPin {
  const QuotaPin({
    required this.email,
    required this.mode,
    required this.setAt,
    this.expiresAt,
  });

  /// The router's `override`; null when there is none, or none that can be
  /// read. A router from before the modes sends only pins for 12 hours.
  static QuotaPin? tryRead(Object? json) {
    if (json is! Map) return null;
    final email = json['email'];
    final setAt = tryInstant(json['setAt']);
    final expiresAt = tryInstant(json['expiresAt']);
    final mode = json.containsKey('mode')
        ? PinMode.of(json['mode'])
        : PinMode.hours12;
    if (email is! String || email.isEmpty || setAt == null || mode == null) {
      return null;
    }
    final endless = mode == PinMode.untilDrained && json['expiresAt'] == null;
    if (expiresAt == null && !endless) return null;
    return json['state'] == 'resting'
        ? RestingPin(
            email: email,
            mode: mode,
            setAt: setAt,
            expiresAt: expiresAt,
            backAt: tryInstant(json['backAt']),
          )
        : ActivePin(
            email: email,
            mode: mode,
            setAt: setAt,
            expiresAt: expiresAt,
          );
  }

  final String email;
  final PinMode mode;
  final DateTime setAt;
  final DateTime? expiresAt;

  /// The router drops a pin past its end at its next poll.
  bool inForce(DateTime now) => expiresAt?.isAfter(now) ?? true;
}

/// The group uses the account.
final class ActivePin extends QuotaPin {
  const ActivePin({
    required super.email,
    required super.mode,
    required super.setAt,
    super.expiresAt,
  });
}

/// The account's 5 hours are spent: the group uses others until they are
/// back.
final class RestingPin extends QuotaPin {
  const RestingPin({
    required super.email,
    required super.mode,
    required super.setAt,
    super.expiresAt,
    this.backAt,
  });

  /// When it is used again; null when the router cannot say.
  final DateTime? backAt;
}

DateTime? tryInstant(Object? value) =>
    value is String ? DateTime.tryParse(value)?.toUtc() : null;

DateTime _instant(Object? value, String what) =>
    tryInstant(value) ?? (throw QuotaFormatException(what));

String _text(Object? value, String what) =>
    value is String ? value : throw QuotaFormatException(what);

bool _flag(Object? value, String what) =>
    value is bool ? value : throw QuotaFormatException(what);

double _percent(Object? value, String what) =>
    value is num && value >= 0 && value <= 100
    ? value.toDouble()
    : throw QuotaFormatException(what);

List<Object?> _list(Object? value, String what) =>
    value is List ? value : throw QuotaFormatException(what);

Map<Object?, Object?> _map(Object? value, String what) =>
    value is Map ? value : throw QuotaFormatException(what);

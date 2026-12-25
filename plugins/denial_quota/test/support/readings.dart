import 'package:denial_quota/src/quota_reading.dart';
import 'package:denial_quota/src/quota_words.dart';

/// The clock every fixture reads at: 10:45 PM on Thursday, Oct 8, in [words].
final now = DateTime.utc(2026, 10, 9, 4, 45);

/// Denver in October, on every machine.
final words = QuotaWords(
  local: (at) => at.toUtc().subtract(const Duration(hours: 6)),
);

const week = 604800;

Map<String, Object?> window(
  String id,
  num remaining,
  String? resetsAt, {
  int? length = week,
}) => {
  'id': id,
  'name': switch (id) {
    'five_hour' => 'Five-hour',
    'seven_day' => 'Seven-day',
    'weekly_fable' => 'Fable',
    _ => id,
  },
  'usedPercent': 100 - remaining,
  'remainingPercent': remaining,
  'resetsAt': resetsAt,
  'lengthSeconds': ?length,
};

Map<String, Object?> account(
  String email, {
  bool available = true,
  bool selected = false,
  List<Map<String, Object?>> windows = const [],
  Map<String, Object?>? resets,
}) => {
  'email': email,
  'available': available,
  'selected': selected,
  'priority': 100,
  'windows': windows,
  'resets': ?resets,
};

Map<String, Object?> pin(
  String email, {
  String mode = 'until_drained',
  String setAt = '2026-10-09T04:00:00Z',
  String? expiresAt,
  String state = 'active',
  String? backAt,
}) => {
  'email': email,
  'mode': mode,
  'setAt': setAt,
  'expiresAt': expiresAt,
  'state': state,
  'backAt': backAt,
};

/// Claude refills and keeps its dates; Codex starts its windows over.
Map<String, Object?> claudeResets({
  List<String> expiresAt = const ['2026-10-22T16:00:00Z'],
  int? applicable = 1,
  String? cooldownUntil,
  List<String> clears = const [
    'five_hour',
    'seven_day',
    'seven_day_overage_included',
  ],
}) => {
  'status': 'known',
  'clockPolicy': 'preserve',
  'expiresAt': expiresAt,
  'clears': clears,
  'restartsWindows': false,
  'applicableCount': applicable,
  'cooldownUntil': cooldownUntil,
};

Map<String, Object?> codexResets({
  List<String> expiresAt = const [
    '2026-10-10T20:00:00Z',
    '2026-10-29T18:51:16Z',
  ],
  int? applicable = 1,
}) => {
  'status': 'known',
  'clockPolicy': 'restart',
  'expiresAt': expiresAt,
  'clears': ['five_hour', 'seven_day'],
  'restartsWindows': true,
  'applicableCount': applicable,
};

/// The reading behind the pictures of the page, as the router sends it: two
/// Claude and two Codex accounts, and the groups the page leaves out.
Map<String, Object?> reading({
  Map<String, Object?>? claudePin,
  Map<String, Object?>? codexPin,
  String claudeInUse = 'work@example.com',
  String codexInUse = 'team@example.com',
  num workFiveHour = 73,
  bool workAvailable = true,
  Map<String, Object?>? workResets,
  Map<String, Object?>? teamResets,
  String updatedAt = '2026-10-09T04:44:12Z',
}) => {
  'version': 1,
  'updatedAt': updatedAt,
  'providers': [
    {
      'id': 'antigravity',
      'name': 'Antigravity',
      'routing': 'pinned',
      'accounts': [
        account(
          'first@example.com',
          selected: true,
          windows: [
            window(
              'antigravity_gemini',
              0,
              '2026-10-09T23:31:55Z',
              length: null,
            ),
          ],
        ),
      ],
    },
    {
      'id': 'claude',
      'name': 'Claude',
      'routing': 'pinned',
      'override': ?claudePin,
      'accounts': [
        account(
          'work@example.com',
          available: workAvailable,
          selected: claudeInUse == 'work@example.com',
          resets: workResets,
          windows: [
            // Out of order, as an older router may send them.
            window('seven_day', 17, '2026-10-10T13:59:59Z'),
            window(
              'five_hour',
              workFiveHour,
              '2026-10-09T07:39:59Z',
              length: 18000,
            ),
            window('weekly_fable', 55, '2026-10-10T13:59:59Z'),
          ],
        ),
        account(
          'home@example.com',
          selected: claudeInUse == 'home@example.com',
          windows: [window('seven_day', 100, '2026-10-16T04:45:00Z')],
        ),
      ],
    },
    {
      'id': 'codex',
      'name': 'Codex',
      'override': ?codexPin,
      'accounts': [
        account(
          'team@example.com',
          selected: codexInUse == 'team@example.com',
          resets: teamResets,
          windows: [window('seven_day', 62, '2026-10-14T03:44:59Z')],
        ),
        account(
          'spare@example.com',
          selected: codexInUse == 'spare@example.com',
          windows: [window('seven_day', 100, '2026-10-16T04:45:00Z')],
        ),
        account('old@example.com', available: false),
      ],
    },
    {
      'id': 'openrouter',
      'name': 'OpenRouter',
      'routing': 'rotating',
      'accounts': [
        account(
          'sk-or-v1-545…',
          selected: true,
          windows: [window('openrouter_credits', 36, null, length: null)],
        ),
      ],
    },
  ],
};

QuotaAccount accountOf(QuotaReading reading, String group, String email) =>
    reading.group(group)!.account(email)!;

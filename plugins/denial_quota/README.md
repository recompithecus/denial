# AI Quota

What is left of the Claude and Codex accounts behind a
[CLIProxyAPI](https://github.com/router-for-me/CLIProxyAPI) quota router.

- **Tile** (`ShellQuickTile`): "AI" over a bar with the least that is left of a
  week among the accounts in use. Amber: a banked refill expires within three
  days. Accent: a refill is banked. Lit: an account is pinned. A tap opens the
  page.
- **Settings page** (`ShellSettingsPage`): the windows of each account, its pin
  (until its week is spent, or for 12 hours) and its refills.
- **Router URL** (`denial_quota.routerUrl`): where `GET /quota` is. It is empty
  until you set it, and nothing is read before that. The page shows it only
  while the router cannot be reached.

The plugin reads the router every two minutes while quick settings or a plugin
page in Settings shows, and never otherwise. It sends `Origin: denial://quota`
with every change; the router must allow that origin.

| File | What it has |
|---|---|
| `denial_quota.dart` | The tile and the page as Denial finds them |
| `quota_reading.dart` | The router's reading |
| `quota_pace.dart`, `quota_refill.dart`, `quota_level.dart` | What it means |
| `quota_overlay.dart` | What the user changed since the reading |
| `quota_router.dart` | Requests, and what their answers mean |
| `quota_controller.dart` | The state, and when it is read |
| `quota_rows.dart`, `quota_press.dart` | The Settings page |
| `quota_tile.dart`, `quota_glyphs.dart` | The tile |

`tool/quota_level_font.py` draws the tile's font. The rules came from
Forgerie's account meters, with their tests in `test/`. The tests of the tile
and the page are in `dart_shell/test/quota`.

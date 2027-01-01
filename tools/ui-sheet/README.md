# UI sheet

A one-page reference for the shell's and the apps' look, built from the
theme code so it cannot drift. Published at
<https://recompithecus.github.io/denial/>.

## Where each part comes from

| Part | Source | Kind |
|---|---|---|
| Shell tokens | `dart_shell/test/ui_sheet/ui_sheet_tokens_test.dart` dumps every theme in `ShellThemeCatalog` (Denial's and the contributed ones, `contributed_themes.dart`) through `ShellThemeData` | exported |
| Shell components | `dart_shell/test/ui_sheet/ui_sheet_renders_test.dart` renders the real widgets under each theme, dark and light | Flutter renders |
| App tokens and accent presets | nutus `tools/ui-sheet` dumps `denial_look::theme::THEMES` and Settings' `ACCENTS` | exported |
| Settings | `stills.sh` draws the GPUI app in a headless sway, in software | GPUI stills |
| Type, spacing and shape drawings | `lib/sections_form.dart`, from the exported values | drawn, and marked so |
| The rules in 07 | the design language spec, written into `lib/sections_rules.dart`, each checked against every theme's tokens | computed |
| Beside the glass guide | `content/glass-compare.html`, written by hand; flagged stale when `docs/GLASS_UI_DESIGN_SKILL.md` changes | written |

Every theme is drawn under one user layer (Simon's: accent #d0bcff,
roundness 1.2, transparency off), in `user_layer.dart` and `stills.sh`.

## Build it

The fork has no theme of its own beside Denial's. `add-themes.sh` compiles a
theme repository's themes into both checkouts first, as the shell and apps
builds would (CI uses simonwjackson/acceptance):

```sh
tools/ui-sheet/add-themes.sh path:$PWD/../acceptance . ../nutus
THEMES=../acceptance NUTUS=../nutus ADWAITA=/path/to/fonts/Adwaita \
SETTINGS=$(nix build --impure --no-link --print-out-paths \
  -f tools/ui-sheet/settings.nix --arg nutusPath "$PWD/../nutus")/lib/denial-apps/settings \
  tools/ui-sheet/build.sh site
```

`build.sh` lists what it needs. Its Flutter must have Denial's engine and
draw real faces, not the test font: `flutter-kit.sh DIR` makes one from the
plugin build kit in Denial's newest matching release (set `FLUTTER` to the
command it prints).

## When it rebuilds

`.github/workflows/ui-sheet.yml` runs on each `integration/*` tag (every
rebuild of the fork), on a push to `local/ui-sheet`, and on a push to a
`scratch/ui-sheet-*` branch, which publishes under `preview/<name>/`. Settings
is built and drawn again only when nutus, the themes or the stills' tools
changed.

#!/usr/bin/env bash
# build.sh SITE: the UI sheet, from this denial checkout and a nutus one.
#
#   1. nutus' tools/ui-sheet exports the apps' themes and Settings' presets;
#   2. dart_shell/test/ui_sheet exports the shell's themes and renders its
#      widgets under each theme;
#   3. stills.sh draws Settings under each theme (when SETTINGS is set);
#   4. generate.dart writes the static page into SITE.
#
# Environment:
#   NUTUS        the nutus checkout (default: ../nutus beside this checkout)
#   ADWAITA      a directory holding AdwaitaSans-Regular.ttf (required)
#   FLUTTER      the flutter command (default: flutter). Its flutter_tester
#                must draw real faces: set UI_SHEET_PATCH_TESTER to the path
#                of a flutter_tester to wrap it so (this edits that SDK).
#   SETTINGS     a built Settings binary (tools/ui-sheet/settings.nix)
#   STILLS_FROM  instead of SETTINGS, stills drawn before (stills.sh's OUT)
#   WORK         a scratch directory (default: a new temporary one)
# Needs on PATH: cargo, dart, fonttools, git; for stills sway, grim, dbus.
set -euo pipefail
site=${1:?usage: build.sh SITE}
here=$(cd "$(dirname "$0")" && pwd)
denial=$(cd "$here/../.." && pwd)
nutus=$(cd "${NUTUS:-$denial/../nutus}" && pwd)
flutter=${FLUTTER:-flutter}
work=${WORK:-$(mktemp -d)}
: "${ADWAITA:?set ADWAITA to a directory holding AdwaitaSans-Regular.ttf}"
mkdir -p "$work" "$site"
work=$(cd "$work" && pwd)
site=$(cd "$site" && pwd)

"$here/fonts.sh" "$work" "$ADWAITA"
icons=$(dirname "$(command -v "$flutter")")/cache/artifacts/material_fonts/MaterialIcons-Regular.otf
cp "$icons" "$work/fonts/MaterialIcons__Regular.otf"
# Text that names no face gets the system's: Adwaita Sans alone.
export FONTCONFIG_FILE="$work/fonts.conf"

if [ -n "${UI_SHEET_PATCH_TESTER:-}" ] && [ ! -e "$UI_SHEET_PATCH_TESTER.real" ]; then
  mv "$UI_SHEET_PATCH_TESTER" "$UI_SHEET_PATCH_TESTER.real"
  cat >"$UI_SHEET_PATCH_TESTER" <<EOF
#!/bin/sh
# The UI sheet draws with real faces: drop the test font.
for a; do shift; [ "\$a" = --use-test-fonts ] || set -- "\$@" "\$a"; done
exec "$UI_SHEET_PATCH_TESTER.real" "\$@"
EOF
  chmod +x "$UI_SHEET_PATCH_TESTER"
fi

echo "== apps' tokens (nutus $(git -C "$nutus" rev-parse --short HEAD))"
cargo run -q --manifest-path "$nutus/tools/ui-sheet/Cargo.toml" -- \
  "$nutus/apps/settings/src/catalog.rs" "$work/app-tokens.json"

echo "== shell tokens and renders (denial $(git -C "$denial" rev-parse --short HEAD))"
rm -rf "$work/renders"
(
  cd "$denial/dart_shell"
  "$flutter" pub get >/dev/null
  UI_SHEET_OUT="$work" UI_SHEET_ACCENTS="$work/app-tokens.json" UI_SHEET_FONTS="$work/fonts" \
    "$flutter" test test/ui_sheet/ui_sheet_tokens_test.dart test/ui_sheet/ui_sheet_renders_test.dart
)

rm -rf "$work/stills"
if [ -n "${SETTINGS:-}" ]; then
  echo "== Settings stills"
  "$here/stills.sh" "$work/stills" "$SETTINGS" "$nutus"
elif [ -f "${STILLS_FROM:-/nonexistent}/index.json" ]; then
  cp -r "$STILLS_FROM" "$work/stills"
fi

"$here/provenance.sh" "$denial" "$nutus" "$("$flutter" --version 2>/dev/null | head -1)" >"$work/provenance.json"
dart "$here/generate.dart" "$work" "$site"

#!/usr/bin/env bash
# add-themes.sh FLAKE DENIAL NUTUS: compiles a theme repository's themes into
# a denial and a nutus checkout, so the sheet exports and draws them beside
# Denial's own. FLAKE is a flake reference (e.g. path:/abs/acceptance) whose
# outputs give:
#   lib.localPlugins.<name>  Denial plugins in the shape mountainous's shell
#                            build takes ({ name; src; themes = [ "Call()" ]; … }):
#                            each joins dart_shell as a path dependency and its
#                            `themes` fill dart_shell/test/ui_sheet/contributed_themes.dart.
#   lib.denialLookThemes     (optional) a contributed.rs for nutus' denial-look,
#                            copied over libraries/denial-look/src/contributed.rs.
# Needs nix, jq and yq on PATH.
set -euo pipefail
flake=${1:?usage: add-themes.sh FLAKE DENIAL NUTUS}
denial=$(cd "${2:?}" && pwd)
nutus=$(cd "${3:?}" && pwd)

plugins=$(nix eval --json "$flake#lib.localPlugins" --apply \
  'ps: builtins.mapAttrs (_: p: { inherit (p) name; src = "${p.src}"; themes = p.themes or [ ]; }) ps')

imports=""
calls=""
for key in $(jq -r 'keys[]' <<<"$plugins"); do
  name=$(jq -r --arg k "$key" '.[$k].name' <<<"$plugins")
  src=$(jq -r --arg k "$key" '.[$k].src' <<<"$plugins")
  themes=$(jq -r --arg k "$key" '.[$k].themes | join(", ")' <<<"$plugins")
  [ -n "$themes" ] || continue
  # Const constructor calls only, as mountainous's shell build allows.
  [[ "$themes" =~ ^[A-Za-z0-9_.(),\ ]+$ ]] || { echo "$name: themes must be const constructor calls: $themes" >&2; exit 1; }
  rm -rf "$denial/plugins/$name"
  cp -R "$src" "$denial/plugins/$name"
  chmod -R u+w "$denial/plugins/$name"
  yq -i ".dependencies.$name = {\"path\": \"../plugins/$name\"}" "$denial/dart_shell/pubspec.yaml"
  imports+="import 'package:$name/$name.dart';"$'\n'
  calls+="${calls:+, }$themes"
  echo "theme plugin $name: $themes"
done

slot="$denial/dart_shell/test/ui_sheet/contributed_themes.dart"
cat >"$slot" <<EOF
// Written by tools/ui-sheet/add-themes.sh from $flake.
import 'package:denial_flutter_sdk/themes.dart';
$imports
const List<ShellThemeContribution> contributedThemes = [$calls];
EOF

if look=$(nix eval --raw "$flake#lib.denialLookThemes" 2>/dev/null); then
  cp "$look" "$nutus/libraries/denial-look/src/contributed.rs"
  chmod u+w "$nutus/libraries/denial-look/src/contributed.rs"
  echo "denial-look themes: $look"
fi

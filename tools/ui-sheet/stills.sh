#!/usr/bin/env bash
# stills.sh OUT SETTINGS NUTUS: stills of Settings, the GPUI app, under each
# theme and appearance, for the UI sheet's components. SETTINGS is the
# built binary (tools/ui-sheet/settings.nix); NUTUS the checkout whose
# tools/headless/still.sh draws one still in a headless sway, in software.
# Needs sway, grim, dbus-run-session and LVP_ICD (Mesa's lavapipe ICD).
set -euo pipefail
out=$1 settings=$2 nutus=$3
here=$(cd "$(dirname "$0")" && pwd)
mkdir -p "$out"
work=$(mktemp -d)
# dbus-run-session reads /etc/dbus-1, which only NixOS fills: name dbus's own.
DBUS_SESSION_CONF=${DBUS_SESSION_CONF:-$(dirname "$(readlink -f "$(command -v dbus-daemon)")")/../share/dbus-1/session.conf}
export DBUS_SESSION_CONF
trap 'rm -rf "$work"' EXIT

# Where: phone is the phone's window (540 x 1123 app units at APP_ZOOM 0.9)
# laid out for a finger; desk a desk window laid out for a pointer.
# where | page id | title | what it shows | the sheet's components it covers, by ;
pages=(
  "phone||Home|The page list under the search field, for a finger.|Row;Text field"
  "phone|style|Wallpaper and style|An accent row, a switch, the Surfaces choice and two sliders, for a finger.|Row;Switch, whole-track accent;Segmented choice"
  "phone|sound|Sound and vibration|Sliders and switches on and off, for a finger.|Switch, whole-track accent"
  "desk|style|Wallpaper and style, desk|The page beside the page list, for a pointer.|Row"
)
index="{"
for theme in denial design-language; do
  for appearance in dark light; do
    prefer=preferDark; [ "$appearance" = light ] && prefer=preferLight
    settings_json="$work/$theme-$appearance.json"
    # Simon's layer, as dart_shell/test/ui_sheet/user_layer.dart has it.
    cat >"$settings_json" <<EOF
{"appearance": {"theme": "$theme", "colorSchemePreference": "$prefer",
  "accentSource": "custom", "customAccentColor": 4291869951,
  "interfaceCornerRadiusScale": 1.2, "windowCornerRadiusScale": 0.5,
  "transparencyMode": "off", "fontFamily": ""}, "apps": {"scale": 1.25}}
EOF
    for entry in "${pages[@]}"; do
      IFS='|' read -r where page title shows covers <<<"$entry"
      name="settings-$where-${page:-home}--$theme--$appearance"
      args=()
      [ -n "$page" ] && args=(--page="$page")
      # Settings lays itself out for a finger only in the phone's shell.
      if [ "$where" = phone ]; then
        width=486 height=1011 profile=mobile
      else
        width=800 height=560 profile=desktop
      fi
      DENIAL_SHELL_PROFILE=$profile SETTLE="${SETTLE:-5}" \
        "$nutus/tools/headless/still.sh" "$out/$name.png" "$width" "$height" 2 -- \
        sh -c 'for d in "$XDG_RUNTIME_DIR" "$XDG_CONFIG_HOME"; do mkdir -p "$d/denial" && cp "$0" "$d/denial/settings.json"; done && exec dbus-run-session --config-file="$DBUS_SESSION_CONF" -- "$@"' \
        "$settings_json" "$settings" "${args[@]}"
      covers_json=$(printf "%s" "$covers" | awk -v RS=";" -v ORS="," '{ printf "%s\"%s\"", (NR>1?",":""), $0 }')
      [ "$index" = "{" ] || index+=","
      index+="\"$name\": {\"theme\": \"$theme\", \"appearance\": \"$appearance\", \"page\": \"$where-${page:-home}\", \"title\": \"$title\", \"shows\": \"$shows\", \"covers\": [$covers_json], \"width\": $width, \"height\": $height}"
      echo "$name"
    done
  done
done
printf '%s}\n' "$index" >"$out/index.json"

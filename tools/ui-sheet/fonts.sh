#!/usr/bin/env bash
# fonts.sh WORK ADWAITA: the faces the sheet draws with, from ADWAITA (a
# directory holding Adwaita Sans' variable AdwaitaSans-Regular.ttf):
#   WORK/fonts         static weights, named for Flutter's FontLoader
#   WORK/system-fonts  the same, as the only faces fontconfig knows
#   WORK/fonts.conf    that fontconfig, Adwaita Sans as sans-serif
#   WORK/site-fonts    the variable face, for the page itself
# Static instances let a weight pick a face in Flutter and in GPUI alike.
# Needs fonttools.
set -euo pipefail
work=$1 adwaita=$2
mkdir -p "$work/fonts" "$work/system-fonts" "$work/site-fonts"
work=$(cd "$work" && pwd)
variable="$adwaita/AdwaitaSans-Regular.ttf"
cp "$variable" "$work/site-fonts/"
for w in 300 400 500 600 700 800; do
  fonttools varLib.instancer --static --update-name-table -q \
    -o "$work/fonts/Adwaita Sans__$w.ttf" "$variable" "wght=$w"
  cp "$work/fonts/Adwaita Sans__$w.ttf" "$work/system-fonts/AdwaitaSans-$w.ttf"
done
cat >"$work/fonts.conf" <<EOF
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <dir>$work/system-fonts</dir>
  <cachedir>$work/fc-cache</cachedir>
  <alias><family>sans-serif</family><prefer><family>Adwaita Sans</family></prefer></alias>
</fontconfig>
EOF

#!/usr/bin/env bash
# flutter-kit.sh DIR: a Flutter that can run the shell's tests, in DIR,
# printing its flutter command last. Denial's Flutter needs Denial's engine
# (its dart:ui has the glass and window layers), which the plugin build kit
# in Denial's release packages carries. This takes the newest release whose
# kit was built from this checkout's engine lock
# (prebuilt/flutter-engine/SOURCE_LOCK.json), then adds what tests need
# that a kit leaves out: the Dart SDK in its cache, and Flutter's stock
# flutter_tester for the same engine revision, wrapped to draw real faces.
# Needs curl, jq, tar with zstd, unzip, sha256sum.
set -euo pipefail
dir=$1
here=$(cd "$(dirname "$0")" && pwd)
lock=$(sha256sum "$here/../../prebuilt/flutter-engine/SOURCE_LOCK.json" | cut -d' ' -f1)
mkdir -p "$dir"
dir=$(cd "$dir" && pwd)
kit=$dir/usr/lib/denial/plugin-build-kit

if [ ! -f "$kit/kit.json" ] || ! grep -q "\"engine_source_lock_sha256\": \"$lock\"" "$kit/kit.json"; then
  rm -rf "$dir/usr"
  found=
  # GH_TOKEN, when set, lifts the API's limit for anonymous callers.
  auth=()
  if [ -n "${GH_TOKEN:-}" ]; then auth=(-H "Authorization: Bearer $GH_TOKEN"); fi
  for tag in $(curl -fsSL "${auth[@]}" 'https://api.github.com/repos/denialwm/denial/releases?per_page=6' | jq -r '.[].tag_name'); do
    version=${tag#v}
    curl -fsSL -o "$dir/pm.pkg.tar.zst" \
      "https://github.com/denialwm/denial/releases/download/$tag/denial-plugin-manager-$version-1-x86_64.pkg.tar.zst" || continue
    tar --zstd -xf "$dir/pm.pkg.tar.zst" -C "$dir" usr/lib/denial/plugin-build-kit usr/lib/denial/dart-sdk
    rm -f "$dir/pm.pkg.tar.zst"
    if grep -q "\"engine_source_lock_sha256\": \"$lock\"" "$kit/kit.json"; then
      found=$tag
      break
    fi
    rm -rf "$dir/usr"
  done
  [ -n "$found" ] || { echo "flutter-kit.sh: no release kit has engine lock $lock" >&2; exit 1; }
  echo "flutter-kit.sh: the kit from denial $found" >&2
fi

ln -sfn "$dir/usr/lib/denial/dart-sdk" "$kit/flutter/bin/cache/dart-sdk"
# The tool also looks for it beside the local engine.
ln -sfn "$dir/usr/lib/denial/dart-sdk" "$kit/engine/out/denial_host_release/dart-sdk"
tester=$kit/engine/out/denial_host_release/flutter_tester
if [ ! -x "$tester.real" ]; then
  engine=$(cat "$kit/flutter/bin/internal/engine.version")
  curl -fsSL -o "$dir/artifacts.zip" \
    "https://storage.googleapis.com/flutter_infra_release/flutter/$engine/linux-x64/artifacts.zip"
  unzip -q -o "$dir/artifacts.zip" flutter_tester -d "$dir"
  mv "$dir/flutter_tester" "$tester.real"
  chmod +x "$tester.real"
  rm -f "$dir/artifacts.zip"
fi
# Material's icons, which the shell's widgets draw; a kit has only their
# code points. The font revision is the one Denial's Nix pins.
icons=$kit/flutter/bin/cache/artifacts/material_fonts
if [ ! -f "$icons/MaterialIcons-Regular.otf" ]; then
  revision=$(jq -r .material_fonts.revision "$here/../../nix/flutter-engine-lock.json")
  curl -fsSL -o "$dir/fonts.zip" \
    "https://storage.googleapis.com/flutter_infra_release/flutter/fonts/$revision/fonts.zip"
  unzip -q -o -j "$dir/fonts.zip" '*MaterialIcons-Regular.otf' -d "$icons"
  rm -f "$dir/fonts.zip"
fi
cat >"$tester" <<EOF
#!/bin/sh
# The UI sheet draws with real faces: drop the test font.
for a; do shift; [ "\$a" = --use-test-fonts ] || set -- "\$@" "\$a"; done
exec "$tester.real" "\$@"
EOF
chmod +x "$tester"
echo "$kit/flutter/bin/flutter"

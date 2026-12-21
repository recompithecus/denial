#!/usr/bin/env bash
# provenance.sh DENIAL NUTUS FLUTTER_VERSION: where the sheet's inputs came
# from, as JSON: each checkout's commit, branch, tag and subject (the theme
# repository's too when THEMES names its checkout), the time, the host and
# the hash of upstream's glass guide.
set -euo pipefail
denial=$1 nutus=$2 flutter=$3

json_string() { printf '"%s"' "$(printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g')"; }

repo() {
  local dir=$1 name=$2 url=$3
  local commit branch tag subject
  commit=$(git -C "$dir" rev-parse HEAD)
  # In CI the checkout is detached: GITHUB_REF_NAME names the branch.
  branch=$(git -C "$dir" symbolic-ref --short -q HEAD || true)
  [ -n "$branch" ] || branch=${4:-detached}
  tag=$(git -C "$dir" tag --points-at HEAD | head -1)
  subject=$(git -C "$dir" log -1 --format=%s)
  printf '{"repo": "%s", "url": "%s", "commit": "%s", "short": "%s", "branch": %s, "tag": %s, "subject": %s}' \
    "$name" "$url" "$commit" "${commit:0:8}" "$(json_string "$branch")" \
    "$( [ -n "$tag" ] && json_string "$tag" || echo null)" "$(json_string "$subject")"
}

printf '{\n "denial": %s,\n "nutus": %s,\n' \
  "$(repo "$denial" recompithecus/denial https://github.com/recompithecus/denial "${DENIAL_BRANCH:-}")" \
  "$(repo "$nutus" recompithecus/nutus https://github.com/recompithecus/nutus "${NUTUS_BRANCH:-}")"
if [ -n "${THEMES:-}" ]; then
  themes_repo=${THEMES_REPO:-simonwjackson/acceptance}
  printf ' "themes": %s,\n' "$(repo "$THEMES" "$themes_repo" "https://github.com/$themes_repo" main)"
fi
printf ' "generated": "%s",\n "host": %s,\n "flutter": %s,\n "glassDocSha256": "%s"\n}\n' \
  "$(date -u +%Y-%m-%dT%H:%MZ)" "$(json_string "${UI_SHEET_HOST:-a local build}")" \
  "$(json_string "$flutter")" \
  "$(sha256sum "$denial/docs/GLASS_UI_DESIGN_SKILL.md" | cut -d' ' -f1)"

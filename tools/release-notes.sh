#!/usr/bin/env bash
# Print GitHub release notes (Markdown) for one version, taken from CHANGELOG.adoc.
# Usage: tools/release-notes.sh <version> <owner/repo> <tag>
# The changelog has one `== <version> - <date>` section per release. Its `===`
# subsections become `###` headings and `link:` macros become Markdown links
# (relative targets point at the tag on GitHub). If the version has no section,
# the notes say so and point at the changelog, so a release is never empty.
set -euo pipefail

version="${1:?version}"
repo="${2:?owner/repo}"
tag="${3:?tag}"
changelog="${CHANGELOG:-CHANGELOG.adoc}"
base="https://github.com/${repo}/blob/${tag}"

section="$(awk -v v="$version" '
  /^== / { if (on) exit; if ($2 == v) { on = 1; next } }
  on { print }
' "$changelog")"

if [ -z "$(printf '%s' "$section" | tr -d '[:space:]')" ]; then
  echo "release-notes: no '== ${version}' section in ${changelog}" >&2
  printf '## plush %s\n\nSee [CHANGELOG.adoc](%s/CHANGELOG.adoc).\n' "$version" "$base"
  exit 0
fi

printf '## plush %s\n\n' "$version"
printf '%s\n' "$section" \
  | sed '/./,$!d' \
  | sed -E \
      -e 's/^=== (.*)$/### \1/' \
      -e "s|link:(https?://[^[]+)\[([^]]*)\]|[\2](\1)|g" \
      -e "s|link:([^[:space:]\[]+)\[([^]]*)\]|[\2](${base}/\1)|g" \
  | cat -s

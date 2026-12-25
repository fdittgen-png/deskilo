#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Says which build a live site serves and whether it serves it whole. Run by hand, without any
# access: it only reads public addresses, two files at a time, and rests when the host asks for it.
# A whole package has about 3,000 files and takes some minutes to half an hour.
#
#   scripts/live_site_check.sh https://www.deskilo.org
#
# Exit 0: whole. 1: not whole, or nothing to compare it with. 2: not reached, or a wrong call.
set -euo pipefail
base=${1:-}
base=${base%/}
[[ "$base" =~ ^https?://[A-Za-z0-9.-]+(:[0-9]+)?$ ]] || { echo 'usage: live_site_check.sh https://HOST' >&2; exit 2; }
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
# shellcheck source=scripts/site_entry_scripts.sh
. "$here/site_entry_scripts.sh"
scratch=$(mktemp -d -t deskilo-live-site.XXXXXX)
trap 'rm -rf "$scratch"' EXIT
whole=yes

# Notes something that is not as it was built, and goes on.
fault() {
  echo "NOT WHOLE: $1"
  whole=no
}
# Reads the address $1 into the file $2 and its headers into $2.headers; prints the HTTP status,
# 000 when there was no answer.
read_page() {
  curl -sS --max-time 60 -D "$2.headers" -o "$2" -w '%{http_code}' "$1" 2>> "$scratch/errors" || true
}
# Prints what the headers in the file $1 let a browser keep.
cache_header() {
  local kept
  kept=$(tr -d '\r' < "$1" | grep -i '^cache-control:' | paste -sd ' ' - || true)
  echo "${kept:-no Cache-Control}"
}

code=$(read_page "$base/BUILD.txt" "$scratch/build.txt")
if [ "$code" = 000 ]; then
  echo "$base was not reached: $(tail -1 "$scratch/errors")" >&2
  exit 2
fi
[ "$code" = 200 ] || { fault "/BUILD.txt answers $code, so nobody can say which build this is"; exit 1; }
tr -d '\r' < "$scratch/build.txt" > "$scratch/note.txt"
sha=$(sed -nE 's/^source: fdittgen-png\/deskilo@([0-9a-f]{40})$/\1/p' "$scratch/note.txt" | head -1)
built=$(sed -nE 's/^built: ([0-9TZ:.+-]+)$/\1/p' "$scratch/note.txt" | head -1)
[ -n "$sha" ] || { fault '/BUILD.txt names no commit'; exit 1; }
echo "$base serves the commit $sha, packed ${built:-at an unknown time}"

code=$(read_page "$base/app/" "$scratch/index.html")
if [ "$code" != 200 ]; then
  fault "/app/ answers $code"
else
  echo "/app/ -> $(cache_header "$scratch/index.html.headers")"
  entry_scripts "$scratch/index.html" > "$scratch/named.txt"
  [ -s "$scratch/named.txt" ] || fault '/app/ names no script'
  first=''
  while IFS= read -r name; do
    case "$name" in
      *://* | //*) continue ;; # of another host
      /*) first=${first:-$name} ;;
      *) first=${first:-/app/$name} ;;
    esac
    [[ "$name" == *"?v=$sha" ]] || fault "/app/ names $name without the commit: a returning visitor may keep an older one"
  done < "$scratch/named.txt"
  if [ -n "$first" ]; then
    code=$(read_page "$base$first" "$scratch/script")
    [ "$code" = 200 ] || fault "$first answers $code"
    echo "$first -> $(cache_header "$scratch/script.headers")"
  fi
fi

code=$(read_page "$base/FILES.txt" "$scratch/files.txt")
if [ "$code" = 404 ]; then
  fault 'this package is older than the list of files (FILES.txt), so its files cannot be compared'
elif [ "$code" != 200 ]; then
  fault "/FILES.txt answers $code"
else
  node "$here/../tool/site/check_files.mjs" --base "$base" --list "$scratch/files.txt" --note "$scratch/build.txt" \
    --at-once 2 2>&1 || fault 'the files do not match the list (see above)'
fi
[ "$whole" = yes ] || exit 1
echo "$base serves the build whole."

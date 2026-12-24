#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Smoke the preserved GoDaddy server and its actual package, without touching a host.
# The last step asks for every file FILES.txt of the package lists and compares its digest.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
site=${1:?usage: godaddy_site_smoke.sh site-dir source-sha}
source_sha=${2:?usage: godaddy_site_smoke.sh site-dir source-sha}
[[ "$source_sha" =~ ^[0-9a-f]{40}$ ]] || { echo 'invalid source SHA' >&2; exit 1; }
site=$(cd "$site" && pwd)
scratch=$(mktemp -d -t deskilo-godaddy-smoke.XXXXXX)
log="$scratch/server.log"
PORT=0 node "$site/server.js" > "$log" 2>&1 &
server=$!
cleanup() {
  kill "$server" 2>/dev/null || true
  wait "$server" 2>/dev/null || true
  rm -rf "$scratch"
}
trap cleanup EXIT
port=''
for _ in {1..100}; do
  port=$(sed -n 's/^DesKilo site on \([0-9][0-9]*\).*/\1/p' "$log" | head -1)
  [ -n "$port" ] && break
  kill -0 "$server" 2>/dev/null || { cat "$log" >&2; exit 1; }
  sleep 0.1
done
[ -n "$port" ] || { echo 'server did not become ready' >&2; exit 1; }
base="http://127.0.0.1:$port"
code=$(curl -sS --max-time 5 -o /dev/null -w '%{http_code}' "$base/")
[ "$code" = 302 ] || { echo "root: expected 302, got $code" >&2; exit 1; }
curl -fsS --max-time 5 -D "$scratch/root.headers" -o /dev/null "$base/"
tr -d '\r' < "$scratch/root.headers" > "$scratch/root.normalized"
if ! grep -qi '^Location: /welcome/#top$' "$scratch/root.normalized"; then
  echo 'root redirect does not target the welcome page' >&2
  exit 1
fi
# Asks the server for one path and stops unless it answers with a file.
answers() {
  local code
  code=$(curl -sS --max-time 5 -o /dev/null -w '%{http_code}' "$base$1")
  echo "$1 -> $code"
  [ "$code" = 200 ] || { echo "$1: expected 200, got $code" >&2; exit 1; }
}
for path in /welcome/ /guide/en.html /guide/setup-en.html /app/ /app/money /healthz /BUILD.txt; do
  answers "$path"
done
curl -fsS --max-time 5 "$base/app/" > "$scratch/index.html"
if ! grep -Fq '<base href="/app/">' "$scratch/index.html"; then
  echo 'app base href is not /app/' >&2
  exit 1
fi
# The host lets browsers keep a script or a stylesheet for 31 days: only an address
# that carries the build brings a returning visitor the new one.
tr '\n' ' ' < "$scratch/index.html" | grep -oE '<(script|link)[[:space:]][^>]*>' \
  | sed -nE "s/.*[[:space:]](src|href)=[\"']([^\"']+)[\"'].*/\2/p" \
  | grep -E '^[^?#]*\.(css|m?js)([?#]|$)' > "$scratch/named.txt" || true
[ -s "$scratch/named.txt" ] || { echo 'the app entry names no script' >&2; exit 1; }
while IFS= read -r name; do
  [[ "$name" == *"?v=$source_sha" ]] || { echo "$name: the app entry names it without the commit $source_sha" >&2; exit 1; }
  case "$name" in
    /*) answers "$name" ;;
    *) answers "/app/$name" ;;
  esac
done < "$scratch/named.txt"
# The program, a part it loads later and an asset lie in the folder of the build.
folder="b/$source_sha"
part=$(find "$site/public/$folder" -maxdepth 1 -name 'main.dart.js_*.part.js' 2>/dev/null | sort | sed -n '1s|.*/||p' || true)
[ -n "$part" ] || { echo "no part of the program in $folder/" >&2; exit 1; }
for path in main.dart.js "$part" assets/FontManifest.json; do
  answers "/app/$folder/$path"
done
curl -fsS --max-time 5 "$base/app/money" > "$scratch/deep-link.html"
cmp -s "$scratch/index.html" "$scratch/deep-link.html" || { echo 'app deep link did not return the app entry' >&2; exit 1; }
curl -fsS --max-time 5 "$base/BUILD.txt" > "$scratch/build.txt"
if ! grep -Fxq "source: fdittgen-png/deskilo@$source_sha" "$scratch/build.txt"; then
  echo 'package source SHA does not match the requested build' >&2
  exit 1
fi
[ "$(curl -fsS --max-time 5 "$base/healthz")" = ok ]
code=$(curl -sS --max-time 5 -o /dev/null -w '%{http_code}' "$base/app/asset-that-does-not-exist.js")
[ "$code" = 404 ] || { echo "missing asset: expected 404, got $code" >&2; exit 1; }
curl -fsS --max-time 5 "$base/FILES.txt" > "$scratch/files.txt" || { echo 'the package serves no FILES.txt' >&2; exit 1; }
cmp -s "$site/public/FILES.txt" "$scratch/files.txt" || { echo 'the served FILES.txt is not the one of the package' >&2; exit 1; }
node "$here/../tool/site/check_files.mjs" --base "$base" --list "$site/public/FILES.txt" --note "$scratch/build.txt"
echo "GoDaddy package smoke passed for $source_sha; host deployment not checked."

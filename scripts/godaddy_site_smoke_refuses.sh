#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# Proves that the smoke test sees an exchanged file: in a copy of a package that passes, one byte
# of the program is changed, and the smoke test has to be red and to name that file. The package
# itself is only read. Exit 0: it was refused; 1: the smoke test stayed green, or was red for another reason.
set -euo pipefail
site=${1:?usage: godaddy_site_smoke_refuses.sh site-dir source-sha}
source_sha=${2:?usage: godaddy_site_smoke_refuses.sh site-dir source-sha}
[[ "$source_sha" =~ ^[0-9a-f]{40}$ ]] || { echo 'invalid source SHA' >&2; exit 1; }
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
scratch=$(mktemp -d -t deskilo-godaddy-refuses.XXXXXX)
trap 'rm -rf "$scratch"' EXIT
mkdir "$scratch/site"
cp -R "$site/server.js" "$site/public" "$scratch/site/"
program="b/$source_sha/main.dart.js"
node -e 'const fs = require("node:fs"); const bytes = fs.readFileSync(process.argv[1]); bytes[0] ^= 1;
  fs.writeFileSync(process.argv[1], bytes);' "$scratch/site/public/$program"
if bash "$here/godaddy_site_smoke.sh" "$scratch/site" "$source_sha" > "$scratch/output.txt" 2>&1; then
  echo "the smoke test stayed green although $program was exchanged" >&2
  exit 1
fi
if ! grep -Fxq "$program: another content than built" "$scratch/output.txt"; then
  cat "$scratch/output.txt" >&2
  echo "the smoke test was red, but not because $program was exchanged" >&2
  exit 1
fi
echo "The smoke test refuses the package when $program is exchanged."

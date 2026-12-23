#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A different credential in an allowlisted fixture must still fail; a removed
# credential must remain detectable in the PR's commit range.
set -euo pipefail
scanner=${GITLEAKS_BIN:?pinned scanner path required}
config="$(pwd)/.gitleaks.toml"
scratch=$(mktemp -d)
partial=$(mktemp -d)
trap 'rm -rf "$scratch" "$partial"' EXIT
git -C "$scratch" init --quiet
git -C "$scratch" config user.name "Scanner fixture"
git -C "$scratch" config user.email "scanner@example.test"
mkdir -p "$scratch/test/features/money"
file="$scratch/test/features/money/accounting_connection_test.dart"
printf 'baseline\n' > "$file"
git -C "$scratch" add .
git -C "$scratch" commit --quiet -m baseline
base=$(git -C "$scratch" rev-parse HEAD)
prefix=ghp_
printf "token = '%s%s';\n" "$prefix" 'AbCdEf0123456789GhIjKlMnOpQrStUvWxYz' > "$file"
set +e
"$scanner" dir "$scratch" --config "$config" --redact=100 --no-banner --ignore-gitleaks-allow > "$scratch/scan.log" 2>&1
code=$?
set -e
[[ "$code" == 1 ]] || { echo "A new credential escaped the fixture exception" >&2; exit 1; }
git -C "$scratch" add test
git -C "$scratch" commit --quiet -m introduced
printf 'baseline\n' > "$file"
git -C "$scratch" add test
git -C "$scratch" commit --quiet -m removed
"$scanner" dir "$scratch/test" --config "$config" --redact=100 --no-banner --ignore-gitleaks-allow > "$scratch/scan.log" 2>&1
set +e
"$scanner" git "$scratch" --config "$config" --redact=100 --no-banner --ignore-gitleaks-allow --log-opts="$base..HEAD" > "$scratch/scan.log" 2>&1
code=$?
set -e
[[ "$code" == 1 ]] || { echo "The PR range missed a removed credential" >&2; exit 1; }
# A checkout without file contents finds it too, and asks for the range's
# contents at once: none is left for the scan to fetch commit by commit.
here="$(pwd)/scripts/secret_scan.sh"
git -C "$scratch" config uploadpack.allowFilter true
git -C "$scratch" config uploadpack.allowAnySHA1InWant true
git clone --quiet --filter=blob:none "file://$scratch" "$partial/clone"
cp "$config" "$partial/clone/.gitleaks.toml"
head=$(git -C "$scratch" rev-parse HEAD)
set +e
(cd "$partial/clone" && env -u GITHUB_EVENT_NAME bash "$here" "$base" "$head") > "$partial/scan.log" 2>&1
code=$?
set -e
[[ "$code" == 1 ]] || { echo "The PR range missed a removed credential in a checkout without file contents" >&2; exit 1; }
if grep -q 'could not be fetched at once' "$partial/scan.log" \
  || git -C "$partial/clone" rev-list --objects --missing=print "$base..$head" | grep -q '^?'; then
  echo "The scan left contents of the range to be fetched one by one" >&2; exit 1
fi
# A generated file whose text a diff leaves out (`-diff` in .gitattributes) is read all the same.
cp "$config" "$scratch/.gitleaks.toml"
printf 'generated.arb -diff\n' > "$scratch/.gitattributes"
printf 'baseline\n' > "$scratch/generated.arb"
git -C "$scratch" add .gitattributes generated.arb
git -C "$scratch" commit --quiet -m generated
base=$(git -C "$scratch" rev-parse HEAD)
printf "token = '%s%s';\n" "$prefix" 'AbCdEf0123456789GhIjKlMnOpQrStUvWxYz' > "$scratch/generated.arb"
git -C "$scratch" commit --quiet -am introduced
printf 'baseline\n' > "$scratch/generated.arb"
git -C "$scratch" commit --quiet -am removed
head=$(git -C "$scratch" rev-parse HEAD)
set +e
(cd "$scratch" && env -u GITHUB_EVENT_NAME bash "$here" "$base" "$head") > "$partial/scan.log" 2>&1
code=$?
set -e
[[ "$code" == 1 ]] || { echo "The PR range missed a removed credential in a generated file" >&2; exit 1; }
echo "Secret-scanner refusal and removed-credential checks passed"

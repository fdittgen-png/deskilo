#!/usr/bin/env bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# A different credential in an allowlisted fixture must still fail; a removed
# credential must remain detectable in the PR's commit range.
set -euo pipefail
scanner=${GITLEAKS_BIN:?pinned scanner path required}
config="$(pwd)/.gitleaks.toml"
# The run that these cases are part of is not theirs: neither its summary nor its host.
unset GITHUB_STEP_SUMMARY GITHUB_REPOSITORY SCAN_REPOSITORY SCAN_BRANCH GH_TOKEN
scratch=$(mktemp -d)
partial=$(mktemp -d)
batches=$(mktemp -d)
trap 'rm -rf "$scratch" "$partial" "$batches"' EXIT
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
# Contents that never come are commits that nobody read: never green.
git clone --quiet --filter=blob:none "file://$scratch" "$partial/cut"
cp "$config" "$partial/cut/.gitleaks.toml"
git -C "$partial/cut" remote set-url origin "file://$partial/gone"
set +e
(cd "$partial/cut" && env -u GITHUB_EVENT_NAME bash "$here" "$base" "$head") > "$partial/scan.log" 2>&1
code=$?
set -e
[[ "$code" != 0 ]] && grep -q 'Not every commit was read' "$partial/scan.log" \
  || { echo "A scan whose commits could not be read ended green" >&2; cat "$partial/scan.log" >&2; exit 1; }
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

# #5856 -- a batch reads what is new. Two batches as they are really made
# (tool/factory/lead/after_merge.sh): the first is squashed into master, and the
# second stands on the first one's head and is linked to master by a commit with
# two parents. The first batch holds a credential that it took out again and
# that nobody would let through; it shows here whether its commits are read again.
rules=(.gitleaks.toml scripts/secret_scan.sh scripts/install_gitleaks.sh)
repo="$batches/repo"
git init --quiet --initial-branch=master "$repo"
git -C "$repo" config user.name "Scanner fixture"
git -C "$repo" config user.email "scanner@example.test"
mkdir -p "$repo/scripts" "$repo/lib" "$batches/bin"
for file in "${rules[@]}"; do cp "$file" "$repo/$file"; done
commit() { # FILE TEXT MESSAGE
  printf '%s\n' "$2" > "$repo/$1"
  git -C "$repo" add "$1"
  git -C "$repo" commit --quiet -m "$3"
}
credential() { printf "token = '%s%s';" "$prefix" "$1"; }
git -C "$repo" add .
commit lib/a.dart 'baseline' "master"
git -C "$repo" checkout --quiet -b milestone/v3-r1
commit lib/a.dart "$(credential 'AbCdEf0123456789GhIjKlMnOpQrStUvWxYz')" "the first batch: introduced"
first_in=$(git -C "$repo" rev-parse HEAD)
commit lib/a.dart 'first' "the first batch: removed"
first=$(git -C "$repo" rev-parse HEAD)
squash=$(git -C "$repo" commit-tree "$first^{tree}" -p master -m "v3 batch 1")
git -C "$repo" branch --quiet --force master "$squash"
link=$(git -C "$repo" commit-tree "$first^{tree}" -p "$first" -p "$squash" -m "merge: batch 1 squashed into master")
git -C "$repo" checkout --quiet -b milestone/v3-r2 "$link"
commit lib/b.dart 'second' "the second batch: clean"
clean=$(git -C "$repo" rev-parse HEAD)
commit lib/b.dart "$(credential 'ZyXwVu9876543210TsRqPoNmLkJiHgFeDcBa')" "the second batch: introduced"
commit lib/b.dart 'second' "the second batch: removed"
second=$(git -C "$repo" rev-parse HEAD)
git -C "$repo" checkout --quiet --detach "$clean"
commit .gitleaks.toml "$(cat .gitleaks.toml; echo '# wider')" "master changes a rule"
other_rules=$(git -C "$repo" rev-parse HEAD)
wider=$(git -C "$repo" commit-tree "$other_rules^{tree}" -p "$squash" -m "master changes a rule")
taken_back=$(git -C "$repo" commit-tree "$squash^{tree}" -p "$wider" -m "master takes it back")

# The weekly run reads the commits of master and of every open batch.
git -C "$repo" checkout --quiet master
git clone --quiet "$repo" "$batches/history"
set +e
(cd "$batches/history" && bash scripts/secret_scan.sh --history) > "$batches/scan.log" 2>&1
code=$?
set -e
[[ "$code" == 1 ]] && grep -qF "leaks found: 2" "$batches/scan.log" \
  || { echo "The whole history does not hold the credentials of both batches" >&2; cat "$batches/scan.log" >&2; exit 1; }
git clone --quiet --single-branch --branch milestone/v3-r1 "$repo" "$batches/no-master"
set +e
(cd "$batches/no-master" && bash scripts/secret_scan.sh --history) > "$batches/scan.log" 2>&1
code=$?
set -e
[[ "$code" == 2 ]] || { echo "A history without master was taken for the whole one" >&2; exit 1; }

# The answers of the host, one file each; a file that is not there is a question
# the host does not answer. The filters are the script's own.
cat > "$batches/bin/gh" <<'FAKE'
#!/usr/bin/env bash
[[ "$1" == api ]] || exit 2
shift
filter=. path=
while (($#)); do
  case "$1" in
    --jq) filter=$2; shift 2 ;;
    *) path=$1; shift ;;
  esac
done
case "$path" in
  repos/o/r/pulls\?*state=closed*base=master*) file=pulls.json ;;
  repos/o/r/actions/workflows/quality.yml/runs\?*) file=runs-${path##*head_sha=}; file=${file%%&*}.json ;;
  repos/o/r/actions/runs/*/jobs\?*) file=${path#repos/o/r/actions/runs/}; file=jobs-${file%%/*}.json ;;
  *) echo "the stand-in knows no $path" >&2; exit 1 ;;
esac
[[ -f "$HOST_ANSWERS/$file" ]] || { echo "HTTP 502" >&2; exit 1; }
jq -r "$filter" "$HOST_ANSWERS/$file"
FAKE
# For the cases below that ask only which commits are read: red when the first
# batch's credential is among them, in no time. The scanner itself judged the
# first three.
cat > "$batches/bin/reader" <<'FAKE'
#!/usr/bin/env bash
[[ "$1" == git ]] || exit 0
for option in "$@"; do
  # shellcheck disable=SC2086 # the words of the range are separate arguments
  [[ "$option" != --log-opts=* ]] || ! git rev-list ${option#--log-opts=--text } | grep -qx "$FIRST_BATCH_COMMIT" || exit 1
done
FAKE
chmod +x "$batches/bin/gh" "$batches/bin/reader"
job='quality · secret scan'
answers() { # the first batch is the last one merged, and its scan was green on its last commit
  rm -rf "$batches/host" && mkdir "$batches/host"
  pull 7 "$squash" milestone/v3-r0 o/r '"2026-12-30T09:40:37Z"' 1 "$first" milestone/v3-r1 o/r '"2026-12-31T09:40:37Z"' \
    9 "$squash" fix/9-its-own o/r '"2026-12-31T10:40:37Z"' > "$batches/host/pulls.json"
  printf '{"workflow_runs":[{"id":71,"event":"pull_request"}]}' > "$batches/host/runs-$first.json"
  printf '{"jobs":[{"name":"quality · static gates","conclusion":"failure"},{"name":"%s","conclusion":"success"}]}' "$job" > "$batches/host/jobs-71.json"
}
pull() { # NUMBER HEAD BRANCH REPOSITORY MERGED_AT...
  local list=""
  while (($#)); do
    list+="${list:+,}{\"number\":$1,\"merged_at\":$5,\"merge_commit_sha\":\"$squash\",\"head\":{\"sha\":\"$2\",\"ref\":\"$3\",\"repo\":{\"full_name\":\"$4\"}}}"
    shift 5
  done
  printf '[%s]' "$list"
}
scan() { # HEAD, then settings: the scan of a pull request from the branch of a batch
  local head=$1; shift
  git -C "$repo" checkout --quiet --detach "${lies_here:-$head}"
  : > "$batches/summary"
  set +e
  (cd "$repo" && env PATH="$batches/bin:$PATH" HOST_ANSWERS="$batches/host" GITHUB_EVENT_NAME=pull_request \
    GITHUB_REPOSITORY=o/r GITHUB_STEP_SUMMARY="$batches/summary" SCAN_BRANCH=milestone/v3-r2 SCAN_REPOSITORY=o/r SCAN_ASK_WAIT=0 \
    "$@" bash scripts/secret_scan.sh "${onto:-$squash}" "$head") > "$batches/scan.log" 2>&1
  code=$?
  set -e
}
refuse() { echo "$1" >&2; cat "$batches/scan.log" >&2; exit 1; }
# Everything of the range is read: the first batch's credential is found.
whole() { # WHAT, a word of the reason
  [[ "$code" == 1 ]] || refuse "$1: the whole range was not read"
  grep -qF "the whole range is read: " "$batches/scan.log" && grep -qF "$2" "$batches/scan.log" \
    || refuse "$1: the log does not say why the whole range is read"
}

answers
scan "$clean"
[[ "$code" == 0 ]] || refuse "A commit of the first batch was read again"
# The link and the one commit of its own; the first batch's two are left out.
grep -qF "2 of 4 commits are read" "$batches/scan.log" || refuse "The log does not say how many commits are read"
grep -qF "starts after ${first:0:12}, the last commit of pull request #1" "$batches/scan.log" \
  || refuse "The log does not say where the scan starts and why"
grep -qF "${first:0:12}" "$batches/summary" || refuse "The summary of the run does not name the commit the scan starts after"
scan "$second"
[[ "$code" == 1 ]] || refuse "A credential that the second batch brought in and took out again was missed"
grep -qF "leaks found: 1" "$batches/scan.log" || refuse "The first batch's credential was read again beside the second batch's"
# The same in a checkout without file contents: only the new commits' contents are asked for.
git -C "$repo" config uploadpack.allowFilter true
git -C "$repo" config uploadpack.allowAnySHA1InWant true
git -C "$repo" checkout --quiet --detach "$clean"
git -c advice.detachedHead=false clone --quiet --filter=blob:none "file://$repo" "$batches/clone"
(cd "$batches/clone" && env PATH="$batches/bin:$PATH" HOST_ANSWERS="$batches/host" GITHUB_EVENT_NAME=pull_request \
  GITHUB_REPOSITORY=o/r SCAN_BRANCH=milestone/v3-r2 SCAN_REPOSITORY=o/r \
  bash scripts/secret_scan.sh "$squash" "$clean") > "$batches/scan.log" 2>&1 || refuse "The new commits were not read in a checkout without file contents"
git -C "$batches/clone" rev-list --objects --missing=print --all | grep -qF "?$(git -C "$repo" rev-parse "$first_in:lib/a.dart")" \
  || refuse "The contents of the first batch were fetched again"

# Each condition that is not met, and each question without an answer: first with
# the scanner, then with the reader above.
answers
scan "$clean" SCAN_BRANCH=fix/1-its-own; whole "A pull request of a branch of its own" "not a batch"
grep -qF "leaks found: 1" "$batches/scan.log" || refuse "The whole range does not hold the first batch's credential"
export GITLEAKS_BIN="$batches/bin/reader" FIRST_BATCH_COMMIT="$first_in"
scan "$clean"
[[ "$code" == 0 ]] || refuse "The reader takes a range without the first batch for the whole one"
answers; rm "$batches/host/pulls.json"
scan "$clean"; whole "The host does not answer" "could not be asked"
answers; printf '[]' > "$batches/host/pulls.json"
scan "$clean"; whole "No batch is merged" "no merged batch"
answers; pull 1 "$first" milestone/v3-r1 o/r null > "$batches/host/pulls.json"
scan "$clean"; whole "The pull request was closed without a merge" "no merged batch"
answers; pull 1 "$first" milestone/v3-r1 fork/r '"2026-12-31T09:40:37Z"' > "$batches/host/pulls.json"
scan "$clean"; whole "The merged pull request came from another repository" "no merged batch"
answers; pull 2 "$second" milestone/v3-r9 o/r '"2026-12-31T11:10:51Z"' 1 "$first" milestone/v3-r1 o/r '"2026-12-31T09:40:37Z"' > "$batches/host/pulls.json"
scan "$clean"; whole "The last merged batch is not part of this one" "is not part of this one"
answers; rm "$batches/host/runs-$first.json"
scan "$clean"; whole "The host does not answer for the runs" "could not be asked"
answers; printf '{"workflow_runs":[]}' > "$batches/host/runs-$first.json"
scan "$clean"; whole "No run of a pull request read that commit" "no green scan"
answers; printf '{"workflow_runs":[{"id":71,"event":"workflow_dispatch"}]}' > "$batches/host/runs-$first.json"
scan "$clean"; whole "The run was started by hand and read no commits" "no green scan"
answers; printf '{"jobs":[{"name":"%s","conclusion":"failure"},{"name":"quality · report","conclusion":"success"}]}' "$job" > "$batches/host/jobs-71.json"
scan "$clean"; whole "The scan of that commit was red" "no green scan"
answers; rm "$batches/host/jobs-71.json"
scan "$clean"; whole "The host does not answer for the jobs" "could not be asked"
answers
scan "$clean" SCAN_REPOSITORY=fork/r; whole "A pull request of a fork" "another repository"
scan "$clean" SCAN_REPOSITORY=; whole "The repository of the pull request is not known" "another repository"
scan "$first" SCAN_BRANCH=milestone/v3-r1; whole "The merged batch itself is scanned once more" "is this one"
for file in "${rules[@]}" .gitleaksignore; do
  git -C "$repo" checkout --quiet --detach "$clean"
  printf '# changed\n' >> "$repo/$file"
  git -C "$repo" add "$file"
  git -C "$repo" commit --quiet -m "a rule of the scan changes"
  scan "$(git -C "$repo" rev-parse HEAD)"; whole "$file changed" "changed since"
done
lies_here=$other_rules scan "$clean"; whole "The merge with master has other rules than the batch" "changed since"
onto=$taken_back scan "$clean"; whole "Master changed a rule and took it back" "changed since"
echo "Secret-scanner refusal, removed-credential and batch-range checks passed"

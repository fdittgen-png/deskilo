#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""since_green.py INT SHA BRANCH OUTDIR: does this branch need another run in CI after its last green one?

A second CI run after a green one of the same branch found nothing in 26 of 26 cases of 22 and 23 December: what came after
the green one was a merge of the integration branch or a small repair, and the merge run repeats every test anyway.

Exit 0 and one line of evidence: the last green lint preview stands on an earlier commit of this branch, and what the branch
itself changed since is small enough to be proved on this machine. The file OUTDIR/tests then names the changed test files.
Exit 1 and the reason: ask CI as before.
Small: at most 20 files written by hand, at most 5 of them tests, nothing under lib/core or lib/app, which every page uses,
and no part of the app that the green run has not tested for this branch.
What a merge brought in from the integration branch is not counted: the merge run tests that together with the branch.
"""
import json, os, re, subprocess, sys

GENERATED = re.compile(r"(^lib/l10n/app_|[.](g|freezed)[.]dart$|^assets/(help|instance)/|^web/guide/|^docs/wiki/|^docs/design/CODE_HEALTH_BASELINE|^docs/database/)")
# The schema number moves with every migration and says nothing about a page.
SHARED = re.compile(r"^lib/(core|app)/(?!instance/schema_compatibility[.]dart$)")
FILES, TESTS = 20, 5


def git(*args):
    return subprocess.run(["git", *args], capture_output=True, text=True).stdout


def own_files(old, new):
    """The files the branch's own commits and its conflict repairs changed between two of its commits."""
    files = set()
    for line in git("log", "--first-parent", "--format=%H %P", f"{old}..{new}").splitlines():
        commit, *parents = line.split()
        merge = len(parents) > 1
        shown = git("diff-tree", "--cc", "--name-only", "--format=", commit) if merge else git("diff-tree", "--no-commit-id", "-r", "--name-only", commit)
        files |= {f for f in shown.splitlines() if f}
    return files


def parts(files):
    """The parts of the app these files belong to: a feature, a package, or the server."""
    found = (re.match(r"lib/features/[^/]+|packages/[^/]+|supabase/(migrations|functions)", f) for f in files)
    return {m.group(0) for m in found if m}


def verdict(integration, old, new):
    """The reason to ask CI again, or None; and the files written by hand since the green commit."""
    files = {f for f in own_files(old, new) if not GENERATED.search(f)}
    tests = sorted(f for f in files if f.endswith("_test.dart"))
    shared = sorted(f for f in files if SHARED.search(f))
    base = git("merge-base", old, integration).strip()
    fresh = sorted(parts(files) - parts(git("diff", "--name-only", base, old).splitlines()))
    if shared:
        return f"{shared[0]} is used by every page", files
    if fresh:
        return f"{fresh[0]} is new since then", files
    if len(files) > FILES:
        return f"{len(files)} files changed since", files
    if len(tests) > TESTS:
        return f"{len(tests)} test files changed since", files
    return None, files


def last_green(branch, sha):
    """The newest green lint preview of the branch whose commit is an ancestor of sha: (run, commit) or None."""
    head = "lane/pv-" + branch.replace("/", "-")[:40] + "-"
    out = subprocess.run(["gh", "run", "list", "--workflow", "lint-preview.yml", "--limit", "120", "--json", "databaseId,headBranch,headSha,conclusion"], capture_output=True, text=True).stdout
    for run in json.loads(out or "[]"):
        if run["conclusion"] == "success" and run["headBranch"].startswith(head):
            if subprocess.run(["git", "merge-base", "--is-ancestor", run["headSha"], sha], capture_output=True).returncode == 0:
                return run["databaseId"], run["headSha"]
    return None


def main():
    if len(sys.argv) != 5:
        print(__doc__, file=sys.stderr)
        return 2
    _, integration, sha, branch, out = sys.argv
    green = last_green(branch, sha)
    if not green:
        print("no green run of this branch yet")
        return 1
    run, commit = green
    why, files = verdict(integration, commit, sha)
    if why:
        print(f"LINT-PREVIEW {run} was green for {commit[:10]}, but {why}")
        return 1
    os.makedirs(out, exist_ok=True)
    with open(os.path.join(out, "tests"), "w") as f:
        f.write("".join(t + "\n" for t in sorted(files) if t.endswith("_test.dart") and os.path.exists(t)))
    print(f"{run} {commit[:10]} {len(files)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

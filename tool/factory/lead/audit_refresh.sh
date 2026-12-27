#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# audit_refresh.sh: Sourced by merge_queue.sh and merge_item_regen.sh.
# docs/testing/L10N_AUDIT.md names the lines of other files. #5250 and #5407 were each green in a train of their own, both
# had moved lines of one file it names, git merged them without a conflict, and the file was stale on int: batch 283
# would have been red. It can only go stale when BOTH sides changed the same file it names, or the file itself.
AUDIT=docs/testing/L10N_AUDIT.md
audit_needs() { # $1 = a worktree or the repository, $2 = our commit, $3 = their commit → 0 when it must be rebuilt
  local b; b=$(git -C "$1" merge-base "$2" "$3" 2>/dev/null) && [ -n "$b" ] || return 1
  comm -12 <(git -C "$1" diff --name-only --no-renames "$b" "$2" | sort) <(git -C "$1" diff --name-only --no-renames "$b" "$3" | sort) \
    | grep -qxFf <(echo "$AUDIT"; { git -C "$1" show "$2:$AUDIT"; git -C "$1" show "$3:$AUDIT"; } 2>/dev/null | grep -oE '(lib|packages)/[^`: ]+\.dart' | sort -u)
}
audit_build() { # $1 = worktree of the merged tree; the caller defines gen() → 0 when it is rebuilt and added
  ( cd "$1" && { flutter pub get --offline >/dev/null 2>&1 || flutter pub get >/dev/null 2>&1; git checkout -q pubspec.lock 2>/dev/null
      gen dart run tool/l10n_audit.dart >/dev/null 2>&1; } ) && git -C "$1" add "$AUDIT"
}

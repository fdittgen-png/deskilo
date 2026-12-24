#!/usr/bin/env bash
[[ -e "$GUARD_KILLED" ]] && exit 99
"$HOME/.claude/hooks/guarded-flutter-test.sh" "$@"; code=$?
[[ $code == 99 ]] && : > "$GUARD_KILLED"
exit $code

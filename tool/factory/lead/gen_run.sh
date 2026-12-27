#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# gen_run.sh <why-file> COMMAND...: One generator of the merge queue inside this Mac's
# memory budget (ram.py). They held up to 819 MB and asked nobody; one that died for lack of memory read as a conflict.
# Exit: 0; 75 no room within GEN_WAIT seconds, stopped for the others or grown without bound (no verdict: the item stays
# READY); else the generator's own exit. The why-file then holds one line: "no room: ..." or "failed: ...".
why=${1:?why-file}; shift
python3 "${RAM_PY:-$HOME/.claude/lane-tools/ram.py}" run generators "${GEN_MB:-900}" "${GEN_WAIT:-180}" -- "$@"; rc=$?
case $rc in
  0) ;;
  75|99) echo "no room: $* (ram.py exit $rc)" > "$why"; exit 75 ;;
  *) echo "failed: $* (exit $rc)" > "$why" ;;
esac
exit $rc

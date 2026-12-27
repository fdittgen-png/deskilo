# SPDX-License-Identifier: AGPL-3.0-or-later
# num10.sh — sourced by the Lead scripts that do arithmetic on migration numbers (coordinator 20 Dec 16:15).
# Twice in one day (06:45, 16:07) an item name reached "10#…" in place of a number and bash killed
# merge_queue.sh. Every site now goes through num10, so a bad value is logged and skipped instead.

# num10 <value> [site] — prints the base-10 value of a migration number such as "0123" or "1240".
# An empty or non-numeric value prints nothing, appends a NONNUM line to the queue log and returns 1;
# callers write `$(num10 "$x" site || echo -1)`, and -1 matches no real number, so a comparison fails
# safely ("not the next number") where the old code crashed.
num10() {
  case "$1" in
    ''|*[!0-9]*)
      printf '%s NONNUM %s: "%s" is not a migration number, skipped\n' "$(date '+%m-%d %H:%M')" "${2:-?}" "$1" \
        >> "${NUM10_LOG:-$HOME/.claude/lead-tools/merge_queue.log}"
      return 1 ;;
  esac
  echo $((10#$1))
}

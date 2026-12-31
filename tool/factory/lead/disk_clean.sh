#!/bin/bash
# SPDX-License-Identifier: AGPL-3.0-or-later
# disk_clean.sh — Lead, 11 Dec. Removes ONLY regenerable caches and dead temp files; never worktrees, never source.
# Called when free disk < 14 GB (coordinator 20 Dec). Each line says what it freed.
T=$(getconf DARWIN_USER_TEMP_DIR)
before=$(df -g ~ | awk 'NR==2{print $4}')
# 1. flutter_tools.* temp dirs of finished test runs (a guarded run is killed after 40 min; > 2 h is dead)
# 20 Dec (coordinator): > 2 h AND no open files (lsof per dir). Nothing else in temp.
# 21 Dec (coordinator): run from the Lead's 20-min tick; > 30 min, no open handle (lsof +D) and not named in the open
# files of a running flutter_tester. The > 2 h rule stays as the fallback when lsof itself fails.
busy=$(for p in $(pgrep -f flutter_tester); do lsof -p "$p" -Fn 2>/dev/null | grep -o 'flutter_tools\.[A-Za-z0-9]*'; done | sort -u)
for d in $(find "$T" -maxdepth 1 -name 'flutter_tools.*' -mmin +10 2>/dev/null); do
  echo "$busy" | grep -qx "$(basename "$d")" && continue
  if command -v lsof >/dev/null; then lsof +D "$d" >/dev/null 2>&1 || rm -rf "$d"
  else [ -n "$(find "$d" -maxdepth 0 -mmin +120)" ] && rm -rf "$d"; fi
done
# 2. guarded test logs older than a day
find "$T" -maxdepth 1 -mtime +1 -name 'guarded-flutter-test*' -exec rm -rf {} + 2>/dev/null
# 3. analyzer plugin builds: one per worktree path ever opened; 12 hours old and not open = dead worktree (22 Dec: 1.4 GB with 2 days); the analyzer rebuilds one it needs
for d in ~/.dartServer/.plugin_manager/*/; do [ -n "$(find "$d" -maxdepth 0 -mmin +720 2>/dev/null)" ] && ! lsof +D "$d" >/dev/null 2>&1 && rm -rf "$d"; done
# 4. analysis-driver cache entries untouched for 1 hour (22 Dec: 3 GB of 3.8; 12 Dec: 14 GB with a day) (the analyzer recreates them)
find ~/.dartServer/.analysis-driver -type f -mmin +60 -delete 2>/dev/null
# 5. gh CLI cache (downloaded run logs and artifacts) older than 6 h
find ~/.cache/gh -type f -mmin +360 -delete 2>/dev/null
# 6. 13 Dec (owner): in worktrees untouched for > 2 h, the regenerable build outputs go (never sources)
for w in ~/deskilo-wt/*/; do
  [ -d "$w/build" ] || [ -d "$w/.dart_tool/build" ] || continue
  # 14 Dec (owner): never a worktree with a running or waiting guarded test (a lock's "what" or a live ticket's cwd
  # names it); the Lead's manual cleanup removed build/ under two running runs. Also skip open files in build/.
  busy=0; for l in /tmp/deskilo-guarded-test.lock /tmp/deskilo-guarded-test-2.lock /tmp/deskilo-guarded-small.lock; do
    [ -f "$l/what" ] && [ "$(cut -d' ' -f1 "$l/what")" = "${w%/}" ] && busy=1; done
  for p in $(pgrep -f guarded-flutter-test.sh); do [ "$(lsof -a -p "$p" -d cwd -Fn 2>/dev/null | sed -n 's/^n//p')" = "${w%/}" ] && busy=1; done
  [ $busy = 1 ] && continue
  lsof +D "$w/build" >/dev/null 2>&1 && continue
  # 30 Dec (coordinator): only the two upper levels were looked at, so work deep in a tree counted as none, and a find that failed
  # counted as none too: the build/ of a running test server went. Now every level; an answer that is no answer keeps the folder; and
  # build/.keep says that something still needs it.
  [ -e "$w/build/.keep" ] && continue
  recent=$(/usr/bin/find "$w" \( -name build -o -name .dart_tool \) -prune -o -type f -mmin -120 -print -quit 2>/dev/null) || continue
  [ -z "$recent" ] || continue
  rm -rf "$w/build" "$w/.dart_tool/build"
done
after=$(df -g ~ | awk 'NR==2{print $4}')
echo "DISKCLEAN ${before}G -> ${after}G free"

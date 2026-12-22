#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
# lane_map_picks.py MAP CHANGED_LIST — the tests lane_map.txt adds for the changed paths (one per line, deduplicated).
# Shared by lane_ready.sh and preview.sh (18 Dec). A rule prefix with * is an fnmatch glob (prefix + anything).
import fnmatch, os, subprocess, sys
rules = []
for line in open(sys.argv[1], encoding='utf-8'):
    line = line.split('#', 1)[0].split()
    if len(line) >= 2: rules.append((line[0], line[1:]))
def hit(path, prefix):
    return fnmatch.fnmatch(path, prefix + '*') if '*' in prefix else path.startswith(prefix)
out = []
for path in (p.strip() for p in open(sys.argv[2], encoding='utf-8')):
    for prefix, targets in rules:
        if not path or not hit(path, prefix): continue
        for t in targets:
            if t == 'FAST': continue
            if t == 'MENTIONS':
                stem = os.path.basename(path).rsplit('.', 1)[0]
                if not stem: continue
                out += subprocess.run(['git', 'grep', '-l', '-w', '-F', stem, '--', 'test/*_test.dart'],
                                      capture_output=True, text=True).stdout.split()
            else:
                out.append(t)
seen = set()
for t in out:
    if t not in seen: seen.add(t); print(t)

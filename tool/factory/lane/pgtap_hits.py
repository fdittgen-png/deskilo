#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
# pgtap_hits.py <base-ref>  (run inside a worktree) -- the pgTAP files a branch's migrations may break by changing a refusal.
# For each migration the branch adds or changes:
#   * every refusal message it raises (raise exception '<msg>', public.refuse(code, detail, '<msg>')): a pgTAP file quoting the
#     first 30 characters of the message expects that refusal, maybe under an older code;
#   * every column a trigger it creates guards (before insert or update of <cols> on public.<table>): a pgTAP file that names the
#     table and the column and expects 23503 / ERR 23503 / P0001 / 22023 in the same statement may now meet a DK code instead.
#   * every function it restates (one an earlier migration defines): a pgTAP file calling it.
# Prints one path per line. Run them on dev in the same rolled-back chain as the branch's own pgTAP before READY (Lead, 30 Nov).
import glob, re, subprocess, sys
base = sys.argv[1]
changed = subprocess.run(['git', 'diff', base, '--name-only', '--diff-filter=AM', '--', 'supabase/migrations/*.sql'],
                         capture_output=True, text=True).stdout.split()
tests = {f: open(f, encoding='utf-8', errors='replace').read() for f in glob.glob('supabase/tests/database/*.sql')}
own = set(subprocess.run(['git', 'diff', base, '--name-only', '--diff-filter=AM', '--', 'supabase/tests/database/*.sql'],
                         capture_output=True, text=True).stdout.split())
hits = set()
generic = re.compile(r"23503|ERR 23503|'P0001|'22023|P0001 |22023 ")
for m in changed:
    sql = open(m, encoding='utf-8', errors='replace').read()
    messages = re.findall(r"raise exception '((?:[^']|'')+)'", sql, re.I) + re.findall(r"refuse\(\s*'DK\w+'[^;]*?,\s*'((?:[^']|'')+)'\s*\)", sql)
    for msg in {x.replace("''", "'") for x in messages}:
        needle = msg.replace('%', '')[:30].strip()
        if len(needle) < 12:
            continue
        hits |= {f for f, t in tests.items() if needle in t or needle.replace("'", "''") in t}
    for cols, table in re.findall(r'before\s+(?:insert\s+or\s+)?update\s+of\s+([\w,\s]+?)\s+on\s+public\.(\w+)', sql, re.I):
        for col in [c.strip() for c in cols.split(',') if c.strip() and c.strip() != 'workspace_id']:
            # the expectation must sit in the same statement that writes the column (a throws_ok or a door around it)
            for f, t in tests.items():
                if table not in t or col not in t:
                    continue
                if any(table in st and col in st and generic.search(st) for st in t.split(';')):
                    hits.add(f)
# a function the branch restates (defined by an earlier migration too): every pgTAP file calling it, since a restatement
# may change a refusal's code or sentence the test quotes in its OLD words (#4165, 1042: 527 quoted 0901's sentence)
older = [f for f in glob.glob('supabase/migrations/*.sql') if f not in changed]
defined_before = set()
for f in older:
    defined_before |= set(re.findall(r'create\s+(?:or\s+replace\s+)?function\s+public\.(\w+)\s*\(', open(f, encoding='utf-8', errors='replace').read(), re.I))
for m in changed:
    for fn in set(re.findall(r'create\s+(?:or\s+replace\s+)?function\s+public\.(\w+)\s*\(', open(m, encoding='utf-8', errors='replace').read(), re.I)) & defined_before:
        hits |= {f for f, t in tests.items() if re.search(r'\b' + fn + r'\s*\(', t)}
for f in sorted(hits - own):
    print(f)

#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
# baseline_merge.py:
# CODE_HEALTH_BASELINE.json is a ratchet: every counter may only fall. When int and an item both change it,
# merge_item_regen.sh regenerates it on the merged tree instead of hand-merging it:
#   max    OURS THEIRS        → stdout: every counter at the higher of the two values (union of keys); the start
#                               file for `code_health.dart --baseline`, which only ever lowers from there
#   strip  OURS THEIRS MERGED → rewrites MERGED without held functions that neither side held: `--baseline` also
#                               holds functions excused elsewhere, which `--check` rejects as REDUNDANT (a genuinely
#                               new over-limit function then fails `--check`, which the merge requires)
#   verify OURS THEIRS MERGED → exit 1 and one line per counter that came out HIGHER than the higher of int's and
#                               the item's value, or a held function / budget entry that neither side had
#                               (a ratchet must not rise through a merge)
import json, sys

def load(p):
    with open(p) as f:
        return json.load(f)

def fn_index(d):
    return {f['id']: f for f in d.get('functions', [])}

FN_KEYS = ('cog', 'cyc', 'len', 'params')

def merge_max(a, b):
    if isinstance(a, dict) and isinstance(b, dict):
        return {k: (merge_max(a[k], b[k]) if k in a and k in b else (a[k] if k in a else b[k]))
                for k in list(a) + [k for k in b if k not in a]}
    if isinstance(a, (int, float)) and isinstance(b, (int, float)):
        return max(a, b)
    return a

def do_max(ours, theirs):
    o, t = load(ours), load(theirs)
    out = dict(o)
    out['budgets'] = merge_max(o.get('budgets', {}), t.get('budgets', {}))
    fo, ft = fn_index(o), fn_index(t)
    fns = []
    for fid in list(fo) + [k for k in ft if k not in fo]:
        if fid in fo and fid in ft:
            m = dict(fo[fid])
            for k in FN_KEYS:
                if k in fo[fid] and k in ft[fid]:
                    m[k] = max(fo[fid][k], ft[fid][k])
            fns.append(m)
        else:
            fns.append(fo.get(fid) or ft[fid])
    out['functions'] = fns
    json.dump(out, sys.stdout, indent=2)
    sys.stdout.write('\n')

def walk(path, m, o, t, bad):
    if isinstance(m, dict):
        for k, v in m.items():
            walk(path + [k], v, o.get(k) if isinstance(o, dict) else None, t.get(k) if isinstance(t, dict) else None, bad)
    elif isinstance(m, (int, float)):
        cands = [x for x in (o, t) if isinstance(x, (int, float))]
        name = '.'.join(path)
        if not cands:
            bad.append(f'{name}: new entry {m} (neither int nor the item had it)')
        elif m > max(cands):
            bad.append(f'{name}: {m} > max(int {o}, item {t})')

def do_verify(ours, theirs, merged):
    o, t, m = load(ours), load(theirs), load(merged)
    bad = []
    walk(['budgets'], m.get('budgets', {}), o.get('budgets', {}), t.get('budgets', {}), bad)
    fo, ft = fn_index(o), fn_index(t)
    for fid, f in fn_index(m).items():
        if fid not in fo and fid not in ft:
            bad.append(f'functions[{fid}]: newly held (neither int nor the item held it)')
            continue
        for k in FN_KEYS:
            cands = [x[k] for x in (fo.get(fid), ft.get(fid)) if x and k in x]
            if k in f and cands and f[k] > max(cands):
                bad.append(f'functions[{fid}].{k}: {f[k]} > {max(cands)}')
    if m.get('thresholds') != o.get('thresholds'):
        bad.append('thresholds differ from int')
    for line in bad:
        print(line)
    sys.exit(1 if bad else 0)

def do_strip(ours, theirs, merged):
    # line-wise, so the tool's own one-function-per-line format stays byte-identical elsewhere
    import re
    keep = set(fn_index(load(ours))) | set(fn_index(load(theirs)))
    with open(merged) as f:
        lines = f.read().split('\n')
    out = []
    for l in lines:
        m = re.match(r'\s*\{"id":\s*"((?:[^"\\]|\\.)*)"', l)
        if m and json.loads('"' + m.group(1) + '"') not in keep:
            continue
        out.append(l)
    text = '\n'.join(out)
    text = re.sub(r',(\s*\n\s*\])', r'\1', text)   # a removed last entry leaves a trailing comma
    json.loads(text)                                    # still valid JSON, or stop
    with open(merged, 'w') as f:
        f.write(text)

if __name__ == '__main__':
    mode = sys.argv[1]
    if mode == 'max':
        do_max(sys.argv[2], sys.argv[3])
    elif mode == 'strip':
        do_strip(sys.argv[2], sys.argv[3], sys.argv[4])
    elif mode == 'verify':
        do_verify(sys.argv[2], sys.argv[3], sys.argv[4])
    else:
        sys.exit(f'unknown mode {mode}')

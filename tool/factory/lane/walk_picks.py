#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""The journeys of the browser walk that tap or read a word whose place in the app a change removes or moves.

The journeys (tool/web/walk/journeys/*.mjs) name everything on the screen by the key of its text: t('stockItemsTitle'). A
change that takes a line with such a key out of a file of lib/, or gives the key other words, can stop a journey, and the
walk itself runs only at night. One line per journey: its name, a tab, the keys.

Usage: walk_picks.py BASE [HEAD]     (inside the working copy, work committed)
"""
import json, re, subprocess, sys

WALK = 'tool/web/walk/'
# A key that stands in more files of lib/ than this is a general word ("Save", "Customer") and names no place.
MOST = 8


def git(*args):
    r = subprocess.run(['git', *args], capture_output=True)
    return r.stdout.decode('utf-8', 'replace') if r.returncode == 0 else ''


def keys(source):
    return set(re.findall(r"\bt\(\s*'(\w+)'", source)) | set(re.findall(r"'((?:feature|perm|nav|uxNav)\w+)'", source))


def functions(source):
    """The exported functions of ways.mjs, each with its text."""
    parts = re.split(r'^export (?:async )?function (\w+)', source, flags=re.M)
    return {parts[i]: parts[i + 1] for i in range(1, len(parts) - 1, 2)}


def journeys(ref):
    ways = functions(git('show', ref + ':' + WALK + 'ways.mjs'))
    own = {n: keys(b) for n, b in ways.items()}
    calls = {n: {m for m in ways if m != n and re.search(r'\b' + m + r'\(', b)} for n, b in ways.items()}

    def reach(name, seen):
        if name in seen:
            return set()
        seen.add(name)
        return own[name] | set().union(*[reach(m, seen) for m in calls[name]] or [set()])

    found = {}
    for path in git('ls-tree', '-r', '--name-only', ref, WALK + 'journeys').split():
        source = git('show', ref + ':' + path)
        used = keys(source)
        for name in ways:
            if re.search(r'\b' + name + r'\b', source):
                used |= reach(name, set())
        found[path.rsplit('/', 1)[1][:-4]] = used
    return found


TEXTS = {}


def stands(ref, path, key):
    """How often [key] stands in the file at [ref]; 0 where the file is not."""
    if (ref, path) not in TEXTS:
        TEXTS[ref, path] = git('show', ref + ':' + path)
    return len(re.findall(r'\.' + key + r'\b', TEXTS[ref, path]))


def changed_keys(base, head, wanted):
    """The wanted keys that stand on a removed line of lib/, and those whose English words changed."""
    diff = git('diff', '-U0', '-M', base, head, '--', 'lib', ':!lib/l10n', ':!*.g.dart', ':!*.freezed.dart')
    out, path = {}, ''
    for line in diff.split('\n'):
        if line.startswith('--- '):
            path = line[6:]
        elif line.startswith('-') and not line.startswith('---'):
            for k in re.findall(r'\.(\w+)', line):
                if k in wanted and stands(head, path, k) < stands(base, path, k):
                    out.setdefault(k, set()).add(path)
    for k in list(out):
        if len(git('grep', '-lP', '-e', r'\.' + k + r'\b', head, '--', 'lib', ':!lib/l10n', ':!*.g.dart').split()) > MOST:
            del out[k]
    words = [json.loads(git('show', r + ':lib/l10n/app_en.arb') or '{}') for r in (base, head)]
    for k in wanted:
        if words[0].get(k) != words[1].get(k) and k in words[0]:
            out.setdefault(k, set()).add('words')
    return out


base, head = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else 'HEAD'
all_journeys = journeys(head)
gone = changed_keys(base, head, set().union(*all_journeys.values()))
for name, used in sorted(all_journeys.items()):
    hit = sorted(k for k in gone if k in used)
    if hit:
        print(name + '\t' + ' '.join(k + '(' + ','.join(sorted(p.rsplit('/', 1)[-1] for p in gone[k])) + ')' for k in hit))

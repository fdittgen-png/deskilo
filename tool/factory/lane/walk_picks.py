#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""The journeys of the browser walk that tap or read a word whose place in the app a change removes or moves.

The journeys (tool/web/walk/journeys/*.mjs) name everything on the screen by the key of its text: t('stockItemsTitle'). A
change that takes a line with such a key out of a file of lib/, or gives the key other words, can stop a journey, and the
walk itself runs only at night. So can a change of the creation of a business and of what lies around every page. One line per journey: its name, a tab, the keys.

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
# Every journey creates a business first. A new step or another order there stops them all and takes no word away, so a
# change of those files names the two journeys that go through every screen of the creation, whatever its texts are.
CREATION = re.compile(r'^lib/features/workspace/(domain/(business_start\w*|ready_made)|data/\w*business_start\w*|'
                      r'presentation/(.*/)?(onboarding\w*|start_plan_card|template_picker)|'
                      r'presentation/screens/onboarding/\w+)\.dart$')
creation = sorted(p.rsplit('/', 1)[-1] for p in git('diff', '--name-only', '-M', base, head).split('\n') if CREATION.match(p))
# What lies around every page can stop any journey and takes no word away either. lib/app/app.dart puts these parts around
# the pages, so it is asked which of the changed files hold one; two long journeys through many forms then run.
APP = 'lib/app/app.dart'
WIDGET = re.compile(r'^class (\w+)(?:<[^{]*?>)? extends \w*Widget\b', re.M)


def around_every_page():
    """The changed files of lib/ that hold a part which the app puts around every page, and the file that does so."""
    frame, found = git('show', head + ':' + APP), []
    for path in git('diff', '--name-only', '-M', base, head, '--', 'lib', ':!lib/l10n', ':!*.g.dart').split('\n'):
        if path == APP or path and any(re.search(r'\b' + w + r'\(', frame) for w in WIDGET.findall(git('show', head + ':' + path))):
            found.append(path.rsplit('/', 1)[-1])
    return sorted(found)


around = around_every_page()
for name, used in sorted(all_journeys.items()):
    hit = [k + '(' + ','.join(sorted(p.rsplit('/', 1)[-1] for p in gone[k])) + ')' for k in sorted(gone) if k in used]
    if creation and name in ('start', 'approve'):
        hit.append('creation(' + ','.join(creation) + ')')
    if around and name in ('supply', 'books'):
        hit.append('around every page(' + ','.join(around) + ')')
    if hit:
        print(name + '\t' + ' '.join(hit))

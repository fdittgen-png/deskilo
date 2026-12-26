#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""anchor_check.py <migration.sql>...: finds patches of old functions that the hosted database may refuse (22 Dec 2026).

A migration can patch a function by looking for a piece of its text (an anchor). CI builds every function from the
files, so an anchor copied from a file always matches there. On the hosted database the functions of the first months
wrap their lines differently: 1277 looked for several lines of feature_effective_in, was green in CI and was refused
when its batch was applied.

A finding is an anchor over more than one line, or one that is a comment line, on a function last stated in full before
OLD_BEFORE. The comments of the first functions are missing there: 1400 looked for one inside register_my_nfc_badge and was
refused (26 Dec 2026); none of the 255 other anchors on such functions since 0600 was a comment line alone. That number is
proven by what was applied: of the migrations 0940 to 1276 many hold such an anchor on functions stated in 0527 and
later, and the hosted database took every one of them. Run it from the worktree.
Exit: 0 nothing found, 1 findings, 2 wrong use.
"""
import pathlib
import re
import subprocess
import sys

OLD_BEFORE = 527
FOLDER = pathlib.Path('supabase/migrations')
QUOTED = re.compile(r'\$(\w*)\$(.*?)\$\1\$', re.S)
NAMED = r"functiondef\(\s*'(?:public\.)?(\w+)"
FULL = re.compile(r'create\s+(?:or\s+replace\s+)?function\s+public\.(\w+)\s*\(', re.I)
# What a patch does, in the order of the file: it names its function, or gives the text to look for.
STEP = re.compile(NAMED + r'|(?<!function pg_temp\.)\banchor_replace\(|\bv_old\w*(?:\s+text)?\s*:=\s*(?=\$)', re.I)


def number(path):
    found = re.match(r'(\d+)', path.name)
    return int(found.group(1)) if found else 0


def stated(before):
    """The last migration below [before] that states each function in full."""
    last = {}
    for path in sorted(FOLDER.glob('*.sql'), key=number):
        if number(path) >= before:
            break
        for name in FULL.findall(path.read_text()):
            last[name.lower()] = number(path)
    return last


def on_master(path):
    """The text of [path] on master as last fetched, or None when it is not there."""
    shown = subprocess.run(['git', 'show', f'origin/master:{path}'], capture_output=True, text=True)
    return shown.stdout if shown.returncode == 0 else None


def anchors(text):
    """Each (function, anchor, line) that [text] patches."""
    name = None
    for step in STEP.finditer(text):
        if step.group(1):
            name = step.group(1).lower()
            continue
        quoted = QUOTED.search(text, step.end())
        if not quoted:
            continue
        for inner in re.finditer(NAMED, text[step.end():quoted.start()], re.I):
            name = inner.group(1).lower()
        yield name, quoted.group(2), text.count('\n', 0, quoted.start()) + 1


def main(paths):
    if not paths:
        print(__doc__, file=sys.stderr)
        return 2
    findings = 0
    for path in map(pathlib.Path, paths):
        text = path.read_text()
        if on_master(path) == text:
            continue  # merged and applied as it stands: nobody can answer a finding there
        helper = re.search(r'function\s+pg_temp\.anchor_replace.*?\$(\w*)\$(.*?)\$\1\$', text, re.S | re.I)
        if helper and r'\s' in helper.group(2):
            continue  # this helper takes any line breaks
        last = stated(number(path))
        own = {name.lower() for name in FULL.findall(text)}
        for name, anchor, line in anchors(text):
            if name in own or last.get(name, OLD_BEFORE) >= OLD_BEFORE:
                continue
            if re.match(r'--[^\n]*$', anchor.strip()):
                findings += 1
                print(f'{path}:{line}: the anchor on {name} is a comment line, and {name} was last stated in full in '
                      f'{last[name]:04d}: the hosted database may hold it without that comment and refuse the migration. '
                      'Name a piece of the code (pg_temp.place_replace of 1277 and 1400 takes any line breaks).')
                continue
            if '\n' not in anchor.strip():
                continue
            findings += 1
            print(f'{path}:{line}: the anchor on {name} spans several lines, and {name} was last stated in full in '
                  f'{last[name]:04d}: the hosted database may wrap it differently and refuse the migration. State the '
                  'function in full, or look for a piece that stands on one line.')
    return 1 if findings else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""anchor_check.py <migration.sql>...: finds patches of old functions that the hosted database may refuse (22 Dec 2026).

A migration can patch a function by looking for a piece of its text (an anchor). CI builds every function from the
files, so an anchor copied from a file always matches there. On the hosted database the functions of the first months
wrap their lines differently: 1277 looked for several lines of feature_effective_in, was green in CI and was refused
when its batch was applied.

A finding is any plain anchor on a function last stated in full before OLD_BEFORE. Its lines, its indentation and its
comments may all be different there: 1277 looked for several lines, 1400 for a comment (26 Dec 2026), 1454 for one line with
its two leading blanks (27 Dec 2026), and all three were refused. Name the place by the words of its code
(pg_temp.place_replace), or state the function in full. The number of OLD_BEFORE is proven by what was applied: of the
migrations 0940 to 1276 many hold an anchor of several lines on functions stated in 0527 and later, and the hosted database
took every one of them. Anchors are read where they stand in a call, in a variable v_old, and in a list of rows that begin
with the name of the function.

A place named by its words (pg_temp.place_replace) is a finding on such a function too when its pattern holds a line break
or two spaces in a row as they stand: 1470 looked over an empty line that way and was refused (28 Dec 2026). Run it from the worktree.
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
STEP = re.compile(NAMED + r'|(?<!function pg_temp\.)\b(?:anchor|(place))_replace\(|\bv_old\w*(?:\s+text)?\s*:=\s*(?=\$)', re.I)


# A row of a list of patches: ('public.name', $a$the text to look for$a$, ...
ROW = re.compile(r"\(\s*'(?:public\.)?(\w+)(?:\([^']*\))?'(?:::\w+)?\s*,\s*(?=\$)")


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


def blank(quoted):
    """A quoted text of the same length without a word in it."""
    return ' ' * len(quoted.group(0))


def anchors(text):
    """Each (function, anchor, line, by words) that [text] patches."""
    name = None
    for step in STEP.finditer(text):
        if step.group(1):
            name = step.group(1).lower()
            continue
        quoted = QUOTED.search(text, step.end())
        if not quoted:
            continue
        if step.group(2) and ';' in text[step.end():quoted.start()]:
            continue  # the call of a list: its rows are read below
        for inner in re.finditer(NAMED, text[step.end():quoted.start()], re.I):
            name = inner.group(1).lower()
        yield name, quoted.group(2), text.count('\n', 0, quoted.start()) + 1, bool(step.group(2))
    for row in ROW.finditer(text):
        # The first helper that is called after the row is the one that works through the list.
        call = re.compile(r'pg_temp\.(\w+)\(|(?<![\w.])(replace)\(', re.I).search(QUOTED.sub(blank, text[row.end():]))
        words = bool(call and call.group(1) and call.group(1).lower() == 'place_replace')
        quoted = QUOTED.match(text, row.end())
        if quoted and call:
            yield row.group(1).lower(), quoted.group(2), text.count('\n', 0, quoted.start()) + 1, words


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
        for name, anchor, line, words in anchors(text):
            if name in own or last.get(name, OLD_BEFORE) >= OLD_BEFORE:
                continue
            if words:
                if '\n' in anchor or '  ' in anchor:
                    findings += 1
                    print(f'{path}:{line}: the place on {name} holds a line break or several spaces as they stand, and {name} '
                          f'was last stated in full in {last[name]:04d}: the hosted database may hold other blanks there and '
                          'refuse the migration. Use the whole statement, with its line in test/lint/anchored_patch_reviewed.')
                continue
            findings += 1
            piece = anchor.strip()
            kind = ('is a comment line' if re.match(r'--[^\n]*$', piece) else 'spans several lines' if '\n' in piece else
                    'holds an indentation' if '  ' in anchor or anchor != anchor.strip() else 'is plain text')
            print(f'{path}:{line}: the anchor on {name} {kind}, and {name} was last stated in full in {last[name]:04d}: the '
                  'hosted database may hold it with other lines, blanks and comments and refuse the migration. Two ways '
                  'out: name the place by its words with pg_temp.place_replace (helper in 1277 and 1400), or state the whole '
                  'function, with its line in test/lint/anchored_patch_reviewed.')
    return 1 if findings else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

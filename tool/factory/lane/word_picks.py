#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""The test files that still hold an English text the change took away, one path per line.

A test that looks for words on the screen ('Payment received late') is red as soon as those words change, and it may stand
in any folder. So for every English text whose words a commit changes or removes, this names the tests that still hold the
old ones. Tests under test/lint and test/i18n are left out: every preview runs them whole.

Usage: word_picks.py <file with the changed paths, one per line> <base sha>     (inside the worktree, work committed)
"""
import json, re, subprocess, sys

# A shorter piece ("Save", "Open") stands in tests that never look for this text.
SHORTEST = 12
# Text that stands in more tests than this is a common phrase and says nothing about one of them.
MOST = 25


def git(*args):
    r = subprocess.run(['git', *args], capture_output=True)
    return r.stdout.decode('utf-8', 'replace') if r.returncode == 0 else ''


def texts(ref, path):
    try:
        return {k: v for k, v in json.loads(git('show', ref + ':' + path) or '{}').items()
                if isinstance(v, str) and not k.startswith('@')}
    except ValueError:
        return {}


def pieces(text):
    """The parts of a text between its placeholders, as a test would write them."""
    return [p.strip() for p in re.split(r'\{[^{}]*\}|[{}]|\n', text.replace("''", "'")) if len(p.strip()) >= SHORTEST]


def plain(source):
    """Dart source with the pieces of a split string joined and the escapes of a quote taken out."""
    source = re.sub(r"""(['"])[ \t]*\n\s*(?:\1)""", '', source)
    return source.replace("\\'", "'").replace('\\"', '"').replace('\\$', '$')


head = sys.argv[3] if len(sys.argv) > 3 else 'HEAD'
base = sys.argv[2]
changed = [l.strip() for l in open(sys.argv[1]) if re.match(r'lib/l10n/_fragments/\w+_en\.arb$', l.strip())]
if not changed:
    sys.exit(0)
old, new = {}, {}
for path in changed:
    old.update(texts(base, path))
    new.update(texts(head, path))
gone = {p for k, v in old.items() if new.get(k) != v for p in pieces(v)} - {p for v in new.values() for p in pieces(v)}
if not gone:
    sys.exit(0)
names = [f for f in git('ls-tree', '-r', '--name-only', head, 'test').split('\n')
         if f.endswith('_test.dart') and not f.startswith(('test/lint/', 'test/i18n/'))]
blobs = subprocess.run(['git', 'cat-file', '--batch'], input='\n'.join(head + ':' + n for n in names).encode(),
                       capture_output=True).stdout
hits, at = {}, 0
for name in names:
    end = blobs.index(b'\n', at)
    size = int(blobs[at:end].split()[-1])
    source = plain(blobs[end + 1:end + 1 + size].decode('utf-8', 'replace'))
    at = end + 2 + size
    for piece in gone:
        if piece in source:
            hits.setdefault(piece, []).append(name)
for f in sorted({f for fs in hits.values() if len(fs) <= MOST for f in fs}):
    print(f)
if '--why' in sys.argv:
    for piece, fs in sorted(hits.items()):
        print('#', len(fs), repr(piece[:80]), fs[:4], file=sys.stderr)

#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""The test files outside its own area that a changed file reaches by its name, one path per line.

A test reaches a file when it imports it, directly or through other Dart files, or when it or a file it reaches names the
path in its text ('tool/x.dart', 'scripts/x.sh', '.github/workflows/x.yml'), which is how a test starts a program or
reads a workflow. One that names only the folder ('.github/workflows', or
'.github/workflows/$name') reads whatever is in it. Tests under test/lint and
test/i18n are left out: every preview runs them whole.

A source file of the app (lib/, packages/) reaches the tests that read it as text, directly or through a helper: a test
that looks for a line in 'lib/features/money/domain/invoice_pdf.dart' is red when that line moves to another file, and it
may stand in any folder. Tests that only import it have the picks by area; those under test/tool name such files as
examples and are left out.

The data of the Demo is the exception: tests of every area count with it, so a test that imports a changed file under
lib/core/demo/data runs wherever it stands (26 Dec 2026: with one item more in the Demo's shop a walk at the till no
longer found its key, and only the merge run said so; about 30 files more for an item that changes the Demo).

A feature's file is often tested in the folder of another feature. A test that imports it, or imports a file that imports
it, is named when at most 30 tests do so; what more of them reach is common ground and has the picks by area (30 Dec 2026:
lib/features/workspace/domain/member_actions.dart is tested in test/features/members, and only the merge run said so.
Over 46 merged items this names one file more in the middle and 15 at the most).

Usage: tool_picks.py <file with the changed paths, one per line>     (inside the worktree)
"""
import collections, os, re, subprocess, sys

# The folders whose files a test can only reach by name, and those whose files run programs of their own.
ROOTS = r'(?:tool|scripts|\.github|contracts|assets|docs|supabase)'
# The app's own sources, of which a test may read the text.
SOURCES = r'(?:lib|packages)'
changed = {l.strip() for l in open(sys.argv[1]) if re.match(ROOTS + '/', l)}
sources = {l.strip() for l in open(sys.argv[1]) if re.match(SOURCES + r'/.*\.dart$', l.strip())
           and not re.search(r'\.(?:g|freezed)\.dart$|_test\.dart$', l.strip())}
if not changed and not sources:
    sys.exit(0)
files = subprocess.run(['git', 'ls-files', 'tool', 'scripts', 'test'], capture_output=True, text=True).stdout.split('\n')
files = {f for f in files if f and os.path.isfile(f)}
imports = re.compile(r"""^\s*(?:import|export|part)\s+['"]([^'":]+\.dart)['"]""", re.M)
named = re.compile(r'(?<![\w./-])((?:' + ROOTS + '|' + SOURCES + r')/[\w./-]+\.\w+)')
folder = re.compile(r"""['"](""" + ROOTS + r"""(?:/[\w.-]+)*)(?:/?['"]|/\$)""")
users = collections.defaultdict(set)  # path or folder -> the files that import or name it
demo_data = {'package:deskilo/' + s[len('lib/'):] for s in sources if s.startswith('lib/core/demo/data/')}
packaged = re.compile(r"""^\s*import\s+['"](package:deskilo/core/demo/data/[^'"]+)['"]""", re.M)
demo_tests = set()
for f in files:
    if not f.endswith(('.dart', '.sh', '.py')):
        continue
    text = open(f, encoding='utf-8', errors='replace').read()
    if demo_data and f.startswith('test/') and demo_data & set(packaged.findall(text)):
        demo_tests.add(f)
    if f.endswith('.dart'):
        for target in imports.findall(text):
            users[os.path.normpath(os.path.join(os.path.dirname(f), target))].add(f)
    # a comment that mentions a tool is not a use of it
    code = '\n'.join(l for l in text.split('\n') if not l.lstrip().startswith(('//', '#', 'import ', 'export ', 'part ')))
    for target in named.findall(code):
        if target != f:
            users[target].add(f)
    if f.startswith('test/'):
        for target in folder.findall(code):
            users[target + '/'].add(f)


def reached(start, along=('tool/', 'scripts/', 'test/')):
    """What imports or names one of [start], directly or through other files that stand in [along]."""
    seen, todo = set(start), list(start)
    while todo:
        for user in users[todo.pop()]:
            if user not in seen and user.startswith(along):
                seen.add(user)
                todo.append(user)
    return seen


tests = reached(changed | {os.path.dirname(c) + '/' for c in changed})
tests |= {f for f in reached(sources, along='test/') if not f.startswith('test/tool/')}


def importers(changed_file, most=30):
    """The tests that import [changed_file] or a file that imports it; only the direct ones, or none, above [most]."""
    def users_of(files):
        """The files of the app and the tests that import one of [files]; a helper of the tests counts as its tests."""
        seen, todo, app_files, found = set(files), list(files), set(), set()
        while todo:
            for user in app_users[todo.pop()] - seen:
                seen.add(user)
                if user.startswith('lib/'):
                    app_files.add(user)
                elif user.endswith('_test.dart'):
                    found.add(user)
                else:
                    todo.append(user)
        return app_files, found
    direct, near = users_of({changed_file})
    both = near | users_of(direct)[1]
    return both if len(both) <= most else near if len(near) <= most else set()


features = [s for s in sources if s.startswith('lib/features/')]
app_users = collections.defaultdict(set)  # a file of the app -> the files that import or export it
if features:
    any_import = re.compile(r"""^\s*(?:import|export|part)\s+['"]([^'"]+\.dart)['"]""", re.M)
    app = subprocess.run(['git', 'ls-files', 'lib', 'test'], capture_output=True, text=True).stdout.split('\n')
    for f in app:
        if not f.endswith('.dart') or not os.path.isfile(f):
            continue
        for target in any_import.findall(open(f, encoding='utf-8', errors='replace').read()):
            if target.startswith('package:deskilo/'):
                app_users['lib/' + target[len('package:deskilo/'):]].add(f)
            elif ':' not in target:
                app_users[os.path.normpath(os.path.join(os.path.dirname(f), target))].add(f)
near_tests = {t for s in features for t in importers(s)}
for f in sorted(tests | demo_tests | near_tests):
    if f.startswith('test/') and f.endswith('_test.dart') and not f.startswith(('test/lint/', 'test/i18n/')):
        print(f)
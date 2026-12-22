#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""The test files a changed file outside the app's own code reaches, one path per line.

A test reaches a file when it imports it, directly or through other Dart files, or when it or a file it reaches names the
path in its text ('tool/x.dart', 'scripts/x.sh', '.github/workflows/x.yml'), which is how a test starts a program or
reads a workflow. One that names only the folder ('.github/workflows', or
'.github/workflows/$name') reads whatever is in it. Tests under test/lint and
test/i18n are left out: every preview runs them whole. Files under lib/, packages/ and test/ have rules of their own.

Usage: tool_picks.py <file with the changed paths, one per line>     (inside the worktree)
"""
import collections, os, re, subprocess, sys

# The folders whose files a test can only reach by name, and those whose files run programs of their own.
ROOTS = r'(?:tool|scripts|\.github|contracts|assets|docs|supabase)'
changed = {l.strip() for l in open(sys.argv[1]) if re.match(ROOTS + '/', l)}
if not changed:
    sys.exit(0)
files = subprocess.run(['git', 'ls-files', 'tool', 'scripts', 'test'], capture_output=True, text=True).stdout.split('\n')
files = {f for f in files if f and os.path.isfile(f)}
imports = re.compile(r"""^\s*(?:import|export|part)\s+['"]([^'":]+\.dart)['"]""", re.M)
named = re.compile(r'(?<![\w./-])(' + ROOTS + r'/[\w./-]+\.\w+)')
folder = re.compile(r"""['"](""" + ROOTS + r"""(?:/[\w.-]+)*)(?:/?['"]|/\$)""")
users = collections.defaultdict(set)  # path or folder -> the files that import or name it
for f in files:
    if not f.endswith(('.dart', '.sh', '.py')):
        continue
    text = open(f, encoding='utf-8', errors='replace').read()
    if f.endswith('.dart'):
        for target in imports.findall(text):
            users[os.path.normpath(os.path.join(os.path.dirname(f), target))].add(f)
    # a comment that mentions a tool is not a use of it
    code = '\n'.join(l for l in text.split('\n') if not l.lstrip().startswith(('//', '#')))
    for target in named.findall(code):
        if target != f:
            users[target].add(f)
    if f.startswith('test/'):
        for target in folder.findall(code):
            users[target + '/'].add(f)
seen, todo = set(changed), list(changed) + [os.path.dirname(c) + '/' for c in changed]
while todo:
    for user in users[todo.pop()]:
        if user not in seen:
            seen.add(user)
            todo.append(user)
for f in sorted(seen):
    if f.startswith('test/') and f.endswith('_test.dart') and not f.startswith(('test/lint/', 'test/i18n/')):
        print(f)

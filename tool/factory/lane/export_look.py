#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""Imports the analyzer will call unnecessary because another import of the same file now brings the same names.

A library that starts to export a second one makes that happen in files nobody opened. Whoever works here analyses the
files they changed, so only the whole analysis in CI told it, after ten to twenty minutes. This compares what every
library exports before and after the change, also through other libraries, and looks at the files that import both ends of
a new pair, and at the changed files that import both ends of any pair. The rule is the analyzer's: an import is
unnecessary when another import of the file brings every name the file uses of it and at least one more. It reads text
only: about a second, no memory to speak of. In doubt it says nothing; CI still has the last word.

Usage: export_look.py <base sha> [<head sha>]     (inside the worktree, work committed)
Prints one line per import; exit 1 when there is one, 0 without.
"""
import functools
import os
import re
import subprocess
import sys

DIRECTIVE = re.compile(r"""^(import|export)\s+['"]([^'"]+)['"]([^;]*);""", re.M)
NAME = re.compile(r"""^(?:(?:abstract|base|final|sealed|interface) )*(?:class|enum|mixin(?: class)?|extension type(?: const)?|typedef)\s+(\w+)"""
                  r"""|^(?:const|final|late final|var)\s+(?:[\w<>?, .()]+?\s+)?(\w+)\s*="""
                  r"""|^[A-Za-z_(][\w<>?,. \[\]{}()]*?\s+(?:get\s+)?(\w+)\s*(?:<[^>]*>)?\s*(?:\(|=>)""", re.M)
EXTENSION = re.compile(r"""^extension\s+(?!type\b)[^{]*\{(.*?)^\}""", re.M | re.S)
MEMBER = re.compile(r"""^  (?:static )?[\w<>?,. \[\]{}()]+?\s(?:get\s+)?(\w+)\s*(?:<[^>]*>)?\s*(?:\(|=>|\{)""", re.M)

# words of the language, and names every class has: a text search meets them everywhere
WORDS = frozenset('abstract as assert async await base break case catch class const continue covariant default deferred do dynamic else enum export extends extension external factory false final finally for Function get hide if implements import in interface is late library mixin new null of on operator part required rethrow return sealed set show static super switch sync this throw true try type typedef var void when while with yield toString hashCode'.split())

pipe = subprocess.Popen(['git', 'cat-file', '--batch'], stdin=subprocess.PIPE, stdout=subprocess.PIPE)


def git(*args):
    r = subprocess.run(['git', *args], capture_output=True)
    return r.stdout.decode('utf-8', 'replace') if r.returncode == 0 else ''


@functools.lru_cache(maxsize=6000)
def read(ref, path):
    """The text of a file at a commit, empty when it is not there."""
    pipe.stdin.write(f'{ref}:{path}\n'.encode())
    pipe.stdin.flush()
    head = pipe.stdout.readline().split()
    if head[-1] == b'missing':
        return ''
    text = pipe.stdout.read(int(head[-1])).decode('utf-8', 'replace')
    pipe.stdout.read(1)
    return text


def resolve(path, uri):
    """The file of this repository a directive names; None for another package."""
    if uri.startswith('package:deskilo/'):
        return 'lib/' + uri[len('package:deskilo/'):]
    return None if ':' in uri else os.path.normpath(os.path.join(os.path.dirname(path), uri))


def listed(word, rest):
    """The names after 'show' or 'hide' in a directive; None when the word is not there."""
    m = re.search(rf'\b{word}\b(.*?)(?=\b(?:show|hide)\b|$)', rest, re.S)
    return frozenset(n.strip() for n in m[1].split(',') if n.strip()) if m else None


def shown(rest):
    """The names of a 'show' list without those of a 'hide' list; None without 'show', then every name counts."""
    names = listed('show', rest)
    return names if names is None else names - hidden(rest)


def hidden(rest):
    """The names of a 'hide' list, which the directive does not bring."""
    return listed('hide', rest) or frozenset()


def both(a, b):
    """The names that pass two lists after each other."""
    return b if a is None else a if b is None else a & b


def exports(ref):
    """What each library of this repository exports itself: {library: {file: names or None}}."""
    out, hiding = {}, []
    for line in git('grep', '-lE', '^export ', ref, '--', 'lib/*.dart', 'test/*.dart').split('\n'):
        if ':' not in line:
            continue
        f = line.split(':', 1)[1]
        for kind, uri, rest in DIRECTIVE.findall(read(ref, f)):
            target = resolve(f, uri) if kind == 'export' else None
            if target:
                out.setdefault(f, {})[target] = shown(rest)
                if hidden(rest) and shown(rest) is None:
                    hiding.append((f, target, hidden(rest)))
    # An export with 'hide' passes on the names of its file without the hidden ones. That file may itself export with
    # 'hide', so the lists are read again until none gets shorter.
    shorter = True
    while shorter:
        shorter = False
        for f, target, without in hiding:
            names = frozenset(brings(ref, out, target, None)) - without
            if out[f][target] is None or names < out[f][target]:
                out[f][target], shorter = names, True
    return out


def closure(graph, library):
    """Everything an import of [library] brings beside its own names, also through what it exports."""
    seen, todo = {}, [(library, None)]
    while todo:
        at, names = todo.pop()
        for target, own in graph.get(at, {}).items():
            passed = both(names, own)
            if target in seen and (seen[target] is None or (passed is not None and passed <= seen[target])):
                continue
            seen[target] = passed if target not in seen or passed is None else seen[target] | passed
            todo.append((target, passed))
    return seen


@functools.lru_cache(maxsize=6000)
def declared(head, path):
    """The public names a file declares, with those of its parts; an extension counts by the names of its members."""
    text = read(head, path)
    folder = os.path.dirname(path)
    for part in re.findall(r"""^part\s+['"]([^'"]+)['"]""", text, re.M):
        text += '\n' + read(head, os.path.normpath(os.path.join(folder, part)))
    names = {n for t in NAME.findall(text) for n in t if n and not n.startswith('_')}
    return frozenset((names | {m for body in EXTENSION.findall(text) for m in MEMBER.findall(body) if not m.startswith('_')}) - WORDS)


def brings(head, graph, library, only):
    """Every name an import of [library] brings, cut to the 'show' list of the import."""
    names = set(declared(head, library))
    for target, passed in closure(graph, library).items():
        names |= declared(head, target) if passed is None else passed
    return names if only is None else names & only


def main():
    base, head = sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else 'HEAD'
    before, after = exports(base), exports(head)
    changed = {f for f in git('diff', '--name-only', '--diff-filter=AMR', base, head, '--', 'lib', 'test').split('\n')
               if f.endswith('.dart') and not f.endswith('.g.dart')}
    now = {l: closure(after, l) for l in after}
    new = {}
    for library, reached in now.items():
        old = closure(before, library)
        fresh = {t for t, names in reached.items() if t not in old or (old[t] is not None and (names is None or names - old[t]))}
        if fresh:
            new[library] = fresh
    imports = {}
    for line in git('grep', '-nE', "^import +'", head, '--', 'lib/*.dart', 'test/*.dart').split('\n'):
        m = re.match(r"[^:]+:([^:]+):(\d+):import +'([^']+)'", line)
        target = resolve(m[1], m[3]) if m else None
        if target:
            imports.setdefault(m[1], {})[target] = m[2]
    found = []
    for f, lines in sorted(imports.items()):
        for library in lines:
            for target in now.get(library, {}):
                if target not in lines or target == library or not (f in changed or target in new.get(library, ())):
                    continue
                text = read(head, f)
                rest = {resolve(f, u): r for k, u, r in DIRECTIVE.findall(text) if k == 'import'}
                if re.search(r'\b(as|if)\b', rest.get(target, '') + rest.get(library, '')):
                    continue
                code = re.sub(r'^\s*//.*$', '', DIRECTIVE.sub('', text), flags=re.M)
                # for the analyzer a name in brackets in a description is a use of it
                described = ' '.join(re.findall(r'^\s*///.*$', text, re.M))
                body = set(re.findall(r'\w+', code)) | set(re.findall(r'\[(\w+)', described))
                mine = (brings(head, after, target, shown(rest.get(target, ''))) - hidden(rest.get(target, ''))) & body
                other = (brings(head, after, library, shown(rest.get(library, ''))) - hidden(rest.get(library, ''))) & body
                if mine and mine < other:
                    found.append(f'{f}:{lines[target]}: the import of {target} is unnecessary, {library} brings its names')
    print('\n'.join(dict.fromkeys(found)), end='\n' if found else '')
    return 1 if found else 0


if __name__ == '__main__':
    sys.exit(main())

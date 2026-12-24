#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""rules.py: the source rules of this repository (test/lint, test/i18n) on plain Dart, without the Flutter engine.

Why (22 Dec 2026): 41 of the last 45 red lint previews were red by a source rule or the analyzer, after 10 to 20 minutes
in CI and about 50 job-minutes each. Nine rule files in ten only read source text. They need no Flutter, no test slot
and no engine start: package:flutter_test is answered by package:test here.
On four trees its verdicts were those of the normal runner; a file that answers differently belongs in NEVER.

Usage, in the worktree, work committed or not:  python3 ~/.claude/lane-tools/rules.py [--all] [--time] [test files]
  files   only these rule files, slow or not (to repeat a red one)      --left  names the files it leaves to CI
  --all   also the slow files (rules_seconds.txt)      --time  writes rules_seconds.txt anew
  RULES_CHANGED=<file with the changed paths>: a change under supabase/ adds the slow files that read it.
preview.sh and check.sh start it by themselves, beside their other steps.
Exit: 0 green, 1 red, 75 no verdict (two other runs are at it, a sparse worktree, or the rule files do not compile): CI decides.
EDIT RULE: never rewrite this file in place; write a copy, try it, and mv it over this file.
"""
import glob, json, os, re, shutil, signal, subprocess, sys, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.getcwd()
LOCKS = ('/tmp/deskilo-rules.lock', '/tmp/deskilo-rules.lock2')   # two whole runs at a time
SLOW_MS = 3000        # a slower file runs only if it was red before (rules_first.txt)
PROCESSES = 2
# Answers differently on plain Dart: it hashes with the packages of the app.
NEVER = {'test/lint/riverpod_hash_test.dart'}


def packages(folder):
    """The resolved packages of a folder, by name, every root as an absolute address."""
    base = os.path.join(folder, '.dart_tool')
    with open(os.path.join(base, 'package_config.json')) as f:
        found = json.load(f)['packages']
    for p in found:
        if not p['rootUri'].startswith('file://'):
            p['rootUri'] = 'file://' + os.path.normpath(os.path.join(base, p['rootUri']))
    return {p['name']: p for p in found}


# The head of a Dart file: blanks, comments, annotations and directives. An import inside a test's string is none.
HEAD = re.compile(r"\s+|//[^\n]*|/\*.*?\*/|@\w+(?:\([^)]*\))?|(library|import|export|part)\b([^;]*);", re.S)


def imports(text):
    """What a Dart file imports, exports or has as a part."""
    at, found = 0, []
    while m := HEAD.match(text, at):
        at = m.end()
        if m[1] in ('import', 'export', 'part') and not (m[1] == 'part' and m[2].lstrip().startswith('of')):
            found += re.findall(r"^\s*'([^']+)'|(?<= )'([^']+\.dart)'", m[2])
    return [a or b for a, b in found]


def plain(path, pk, memo):
    """Whether nothing that path reaches by its imports needs the Flutter engine."""
    seen, todo = set(), [os.path.join(ROOT, path)]
    while todo:
        f = todo.pop()
        if f in seen: continue
        seen.add(f)
        if f not in memo:
            try: memo[f] = imports(open(f, errors='replace').read())
            except OSError: memo[f] = []
        for u in memo[f]:
            if u in ('dart:ui', 'dart:html', 'dart:js_interop', 'dart:js_interop_unsafe'): return False
            if u.startswith('dart:') or u.startswith('package:flutter_test/'): continue
            if u.startswith('package:'):
                name, _, rest = u[8:].partition('/')
                if name == 'flutter' or name not in pk: return False
                p = pk[name]
                todo.append(os.path.join(p['rootUri'][7:], p.get('packageUri', 'lib/'), rest))
            else: todo.append(os.path.normpath(os.path.join(os.path.dirname(f), u)))
    return True


def lines(name):
    try:
        with open(os.path.join(HERE, name)) as f: return [l.split('#')[0].strip() for l in f if l.split('#')[0].strip()]
    except OSError: return []


def lock():
    """The place of a whole run, or None when both stayed taken for ten minutes."""
    for _ in range(200):   # a run takes two to four minutes, and it goes beside longer steps
        for place in LOCKS:
            try:
                os.mkdir(place); open(place + '/pid', 'w').write(str(os.getpid())); return place
            except FileExistsError:
                try: os.kill(int(open(place + '/pid').read()), 0)
                except (OSError, ValueError):   # its run has ended without giving it back
                    if time.time() - os.path.getmtime(place) > 5: shutil.rmtree(place, ignore_errors=True)
        time.sleep(3)
    return None


def main():
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(75))   # leaves through finally: no lock, no process stays
    everything, timing = '--all' in sys.argv, '--time' in sys.argv
    if not os.path.exists('test/lint'): print('rules: run it from a DesKilo worktree'); return 2
    if subprocess.run(['git', 'config', '--get', 'core.sparseCheckout'], capture_output=True, text=True).stdout.strip() == 'true':
        print('rules: this worktree holds only a part of the files (git sparse-checkout disable); no verdict'); return 75
    start = time.time()
    try: pk = packages(ROOT)
    except OSError: print('rules: the packages are not resolved (scripts/worktree_prepare.py --resolve); no verdict'); return 75
    sql = False
    if os.environ.get('RULES_CHANGED'):
        with open(os.environ['RULES_CHANGED']) as f: sql = any(l.startswith('supabase/') for l in f)
    donor = next((d for d in sorted(glob.glob('packages/*')) if os.path.exists(d + '/.dart_tool/package_config.json')
                  and 'test_core' in packages(os.path.abspath(d))), None)
    if donor is None: print('rules: no package here has package:test resolved; no verdict'); return 75
    memo, ms = {}, {}
    for l in lines('rules_seconds.txt'):
        n, f = l.split(None, 1); ms[f] = int(n)
    before = set(lines('rules_first.txt'))
    asked = [a for a in sys.argv[1:] if not a.startswith('--')]
    files, left = [], []
    for f in sorted(glob.glob('test/lint/**/*_test.dart', recursive=True) + glob.glob('test/i18n/**/*_test.dart', recursive=True)):
        if asked and f not in asked: continue
        if f in NEVER: left.append((f, 'hashes with the packages of the app')); continue
        text = open(f, errors='replace').read()
        if not (everything or timing or asked or ms.get(f, 0) <= SLOW_MS or f in before
                or sql and re.search(r'supabase/(migrations|schema|tests)', text)): left.append((f, f'slow, {ms[f]} ms')); continue
        if re.search(r'^\s*(testWidgets\s*\(|(final \w+ = )?TestWidgetsFlutterBinding\.)|^[^\'"\n]*\brootBundle\.', text, re.M) or not plain(f, pk, memo):
            left.append((f, 'needs Flutter')); continue
        files.append(f)
    if '--left' in sys.argv: print('\n'.join(f'  left to CI: {f} ({why})' for f, why in left)); return 0
    if not files: print('rules: none of the files named runs on plain Dart; no verdict'); return 75
    # A few named files are light: they need not wait for the whole runs of other worktrees.
    held = not asked and lock()
    if not asked and not held: print('rules: two other runs are at it; no verdict'); return 75
    out = tempfile.mkdtemp(prefix='deskilo-rules-')
    running = []
    try:
        # The one memory budget of this Mac, after the lock (two processes; nine looks of ten see up to 1.2 GB together).
        if subprocess.run(['python3', HERE + '/ram.py', 'take', 'rules', '1200', str(os.getpid()), '600']).returncode:
            print('rules: no room in memory; no verdict'); return 75
        for name, p in packages(os.path.abspath(donor)).items():
            if name not in pk or not p['rootUri'].startswith('file://' + ROOT): pk[name] = p
        os.makedirs(out + '/shim/lib')
        with open(out + '/shim/lib/flutter_test.dart', 'w') as f: f.write("export 'package:test/test.dart';\n")
        pk['flutter_test'] = {'name': 'flutter_test', 'rootUri': 'file://' + out + '/shim', 'packageUri': 'lib/', 'languageVersion': '3.8'}
        with open(out + '/package_config.json', 'w') as f: json.dump({'configVersion': 2, 'packages': list(pk.values())}, f)
        parts = [[0, []] for _ in range(min(PROCESSES, len(files)))]   # a part without a file ends without a verdict
        for f in sorted(files, key=lambda f: -ms.get(f, 200)):
            least = min(parts, key=lambda p: p[0]); least[0] += ms.get(f, 200); least[1].append(f)
        # One program for every part, compiled once: a part that compiled its own needed 40 s more and twice the memory.
        every = [f for _, fs in parts for f in fs]
        body = ["import 'package:test/test.dart';"] + [f"import 'file://{ROOT}/{f}' as t{j};" for j, f in enumerate(every)]
        body.append('void main(List<String> part) {')
        for j, f in enumerate(every):
            body.append(f"  if (part.contains('{f}')) group('{f}', () {{ final w = Stopwatch(); setUpAll(w.start); t{j}.main(); "
                        f"tearDownAll(() => print('TIME ${{w.elapsedMilliseconds}} {f}')); }});")
        body.append('}')
        with open(out + '/all.dart', 'w') as f: f.write('\n'.join(body) + '\n')
        built = subprocess.run(['dart', 'compile', 'kernel', '--packages=' + out + '/package_config.json', '-o', out + '/all.dill', out + '/all.dart'],
                               capture_output=True, text=True)
        if built.returncode:
            errors = [l for l in (built.stdout + built.stderr).splitlines() if 'Error:' in l][:12]
            print('rules: the rule files do not compile; no verdict'); print('\n'.join('  ' + e[:240] for e in errors)); return 75
        for i, (_, fs) in enumerate(parts):
            log = open(f'{out}/part{i}.log', 'w')
            running.append((subprocess.Popen(['dart', '--packages=' + out + '/package_config.json', out + '/all.dill', *fs],
                                             stdout=log, stderr=subprocess.STDOUT), log))
        for p, log in running: p.wait(); log.close()
        said = [open(f'{out}/part{i}.log', errors='replace').read() for i in range(len(parts))]
        for i, text in enumerate(said):
            if not re.search(r'^\+\d+.*(All tests passed|Some tests failed)', text, re.M):
                errors = [l for l in text.splitlines() if 'Error:' in l][:12]
                print('rules: a part did not start; no verdict'); print('\n'.join('  ' + e[:240] for e in errors)); return 75
        took = {f: int(n) for text in said for n, f in re.findall(r'^TIME (\d+) (\S+)$', text, re.M)}
        if timing:
            new = '\n'.join(f'{n} {f}' for f, n in sorted(took.items(), key=lambda x: -x[1]) if n >= 500)
            with open(HERE + '/rules_seconds.txt', 'w') as f: f.write('# milliseconds of a rule file on plain Dart (rules.py --time); quicker than 500: not listed\n' + new + '\n')
        red = {}
        for text in said:
            for m in re.finditer(r'^\+\d+[^:\n]*: (test/\S+_test\.dart) (.*) \[E\]\n((?:  .*\n|\n)*)', text, re.M):
                red.setdefault(m[1], []).append((m[2], m[3]))
        passed = sum(int(re.findall(r'^\+(\d+)', t, re.M)[-1]) for t in said)
        print(f'rules: {passed} tests of {len(files)} rule files in {time.time() - start:.0f} s on plain Dart, {len(red)} file(s) red; {len(left)} file(s) left to CI')
    finally:
        for p, _ in running:
            if p.poll() is None: p.kill()
        if held: shutil.rmtree(held, ignore_errors=True)
        if '--keep' in sys.argv: print('rules: kept', out)
        else: shutil.rmtree(out, ignore_errors=True)
    if not red: return 0
    for f, bad in red.items():
        for name, error in bad:
            print(f'RED {f}: {name}')
            told = [l for l in error.splitlines() if l.strip() and '====' not in l and not re.match(r'\s*(package:|dart:)', l)]
            print('\n'.join('  ' + l[:260] for l in told[:14]))
    return 1


sys.exit(main())

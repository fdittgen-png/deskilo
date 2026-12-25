#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""db.py: the database part of a branch on this Mac: its migrations, its snapshots and the pgTAP suite. No Docker, no CI.

Why (22 Dec 2026): a lane's SQL ran for the first time in a db-preview. 37 of 110 such runs in 24 hours were red, five minutes
each, and every lane copied contract, policies and function snapshots out of their artifact by hand. Here every migration
replays in 20 seconds on PGlite (Postgres 17 compiled to WebAssembly); on int 884 of 886 pgTAP files answered as in CI (the
other two ask about locks), the three snapshots were byte for byte those of CI, and 38 of that day's 39 red commits were red here.

Usage, in the worktree, work committed or not:
  python3 ~/.claude/lane-tools/db.py 961 [341 ...]   the migrations, the snapshots and these pgTAP files: seconds. Use it while writing.
  python3 ~/.claude/lane-tools/db.py                 the same with the whole suite, two to three minutes (timeout 10): before a READY.
It WRITES assets/instance/contract.txt, policies.txt and supabase/schema/functions/ of the worktree when they differ: commit
them, then run regen.sh as always. --no-write only says so. --snapshots does only this part, without tests.
"DB GREEN <sha>" of a run on committed work is the READY evidence of an item with SQL; a lane's db-preview is needed only for a race
script (-f race=<script>): the train repeats the whole database part in CI before it merges anything.
What it cannot see: two connections at once (locks, races), and the writes attempted on posted
documents (scripts/posted_documents_check.sh, in the train), what a superuser may do and the platform's role may not
(set_config of session_replication_role is looked for in the text), and the order of sorted names: here a text sorts by its
bytes (capitals first), in CI and on the hosted server by the language. A test that sorts names says: order by name collate "C".
Exit: 0 green, 1 red, 75 no verdict. EDIT RULE: write a copy, try it, mv it over this file.
"""
import glob, hashlib, json, os, re, shutil, subprocess, sys, tarfile, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
WORK = HERE + '/pg/work.mjs'
CACHE = os.environ.get('DB_CACHE', os.path.expanduser('~/.claude/cache/pg'))
KEEP = 4
# One file that takes four minutes here and reads code, not data: CI runs it.
SLOW = {'264_authorization_reads_no_mutable_profile.sql'}


def run(*args, **kw):
    return subprocess.run(args, capture_output=True, text=True, **kw)


def git(*args):
    r = run('git', *args)
    if r.returncode: raise SystemExit('db: git ' + ' '.join(args[:2]) + ': ' + r.stderr.strip()[:300])
    return r.stdout


def node(*args):
    r = run('node', WORK, *args)
    return r.returncode, '\n'.join(l for l in (r.stdout + r.stderr).splitlines() if 'Error writing file' not in l).strip()


def number(name):
    m = re.match(r'(\d+)_', os.path.basename(name)); return int(m[1]) if m else 0


def clone(src, dst):
    if run('cp', '-Rc', src, dst).returncode: shutil.copytree(src, dst)


def lock(path, seconds):
    end = time.time() + seconds
    while True:
        try: os.makedirs(os.path.dirname(path), exist_ok=True); os.mkdir(path); open(path + '/pid', 'w').write(str(os.getpid())); return True
        except FileExistsError:
            try: os.kill(int(open(path + '/pid').read()), 0)
            except (OSError, ValueError):
                if time.time() - os.path.getmtime(path) > 5: shutil.rmtree(path, ignore_errors=True); continue
            if time.time() > end: return False
            time.sleep(2)


def base_of(ref):
    """The database of every migration of a commit, built once and kept."""
    tree = git('rev-parse', ref + ':supabase/migrations').strip()
    made = hashlib.sha1(b''.join(open(HERE + '/pg/' + f, 'rb').read() for f in ('platform.sql', 'work.mjs', *(os.path.relpath(p, HERE + '/pg') for p in sorted(glob.glob(HERE + '/pg/extension/*')))))).hexdigest()
    home = f'{CACHE}/{tree[:12]}-{made[:8]}'
    if os.path.isdir(home): os.utime(home); return home
    if not lock(CACHE + '/build.lock', 240): return None
    try:
        if os.path.isdir(home): return home
        with tempfile.TemporaryDirectory(prefix='deskilo-db-') as tmp:
            with open(tmp + '/a.tar', 'wb') as f: subprocess.run(['git', 'archive', ref, 'supabase/migrations'], stdout=f, check=True)
            subprocess.run(['tar', 'xf', tmp + '/a.tar', '-C', tmp], check=True)
            files = sorted(os.listdir(tmp + '/supabase/migrations'), key=number)
            open(tmp + '/list', 'w').write('\n'.join(f for f in files if f.endswith('.sql')))
            code, said = node('build', tmp + '/data', tmp + '/supabase/migrations', tmp + '/list', 'platform')
            if code: print(f'db: the base {ref} does not build here; no verdict\n' + said); return None
            shutil.move(tmp + '/data', home)
        for old in sorted((d for d in glob.glob(CACHE + '/*-*') if os.path.isdir(d)), key=os.path.getmtime)[:-KEEP]: shutil.rmtree(old, ignore_errors=True)
        return home
    finally: shutil.rmtree(CACHE + '/build.lock', ignore_errors=True)


def snapshots(data, tmp, write):
    """Compares the three committed snapshots with what the migrations build, and rewrites them. Returns what differed."""
    clone(data, tmp + '/snapdata')
    open(tmp + '/c.sql', 'w').write(run('bash', 'scripts/contract_check.sh', '--print-sql').stdout)
    open(tmp + '/f.sql', 'w').write(run('python3', 'scripts/function_snapshot.py', 'sql').stdout)
    code, said = node('snap', tmp + '/snapdata', tmp + '/c.sql', tmp + '/f.sql', tmp)
    if code: raise SystemExit('db: the snapshots could not be read\n' + said)
    differ = []
    for name in ('contract', 'policies'):
        path = f'assets/instance/{name}.txt'; old = open(path).read()
        head = ''.join(l for l in old.splitlines(True) if l.startswith('#')); new = open(f'{tmp}/{name}').read()
        body = ''.join(l for l in old.splitlines(True) if l.strip() and not l.lstrip().startswith('#'))
        if body != new:
            a, b = set(body.splitlines()), set(new.splitlines()); differ.append(f'{path} (+{len(b - a)} -{len(a - b)})')
            if write: open(path, 'w').write(head + new)
    folder = 'supabase/schema/functions'
    r = run('python3', 'scripts/function_snapshot.py', 'write', tmp + '/functions.json', tmp + '/functions')
    if r.returncode: raise SystemExit('db: the function snapshot was not written\n' + r.stdout + r.stderr)
    new, old = set(os.listdir(tmp + '/functions')), set(os.listdir(folder))
    changed = [f for f in sorted(new) if f not in old or open(f'{folder}/{f}').read() != open(f'{tmp}/functions/{f}').read()]
    gone = sorted(old - new)
    if changed or gone: differ.append(f'{folder}/ ({len(changed)} written, {len(gone)} removed)')
    if write:
        for f in changed: shutil.copy(f'{tmp}/functions/{f}', f'{folder}/{f}')
        for f in gone: os.remove(f'{folder}/{f}')
    return differ


def processes():
    """One or two (four until 22 Dec 2026, when the Mac ran out of memory): each takes 0.7 GB, and the guard stops the lanes' test runs when less than 40 % of the memory is free."""
    if os.environ.get('DB_PROCESSES'): return int(os.environ['DB_PROCESSES'])
    level = re.search(r'(\d+)%', run('memory_pressure', '-Q').stdout)
    return max(1, min(2, (int(level[1]) - 46) // 4)) if level else 1


def fingerprint(files):
    """What the suite's answer depends on: every migration and every test file."""
    h = hashlib.sha1()
    for f in sorted(glob.glob('supabase/migrations/*.sql')) + sorted(files): h.update(os.path.basename(f).encode()); h.update(open(f, 'rb').read())
    return h.hexdigest()


def tests(data, tmp, files):
    took = {}
    try: took = json.load(open(CACHE + '/ms.json'))
    except (OSError, ValueError): pass
    parts = [[0, []] for _ in range(min(processes(), len(files)))]
    for f in sorted(files, key=lambda f: -took.get(os.path.basename(f), 400)):
        least = min(parts, key=lambda p: p[0]); least[0] += took.get(os.path.basename(f), 400); least[1].append(f)
    # The one memory budget of this Mac: without room there is no verdict, and the caller says so.
    if subprocess.run(['python3', HERE + '/ram.py', 'take', 'pgtap', str(750 * len(parts)), str(os.getpid()), '900']).returncode: return {}
    running = []
    for i, (_, fs) in enumerate(parts):
        clone(data, f'{tmp}/t{i}')
        running.append(subprocess.Popen(['node', WORK, 'test', f'{tmp}/t{i}', f'{tmp}/r{i}.json', *fs], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL))
    try:
        for p in running: p.wait()
    finally:
        for p in running:
            if p.poll() is None: p.kill()
    found = {}
    for i in range(len(parts)):
        try: found.update(json.load(open(f'{tmp}/r{i}.json')))
        except (OSError, ValueError): pass
    took.update({os.path.basename(f): r['ms'] for f, r in found.items()})
    json.dump(took, open(CACHE + '/ms.json', 'w'))
    return found


def pack_extensions():
    """The stand-ins for the platform's two extensions as the archive PGlite reads; files only, or it warns about each folder."""
    target = os.environ['PLATFORM_EXT'] = f'{CACHE}/platform_ext.tar.gz'
    parts = sorted(glob.glob(HERE + '/pg/extension/*'))
    if os.path.exists(target) and all(os.path.getmtime(p) <= os.path.getmtime(target) for p in parts): return
    with tarfile.open(f'{target}.{os.getpid()}', 'w:gz') as t:
        for p in parts: t.add(p, 'share/postgresql/extension/' + os.path.basename(p))
    os.replace(f'{target}.{os.getpid()}', target)


def main():
    start = time.time(); os.makedirs(CACHE, exist_ok=True)
    if not os.path.isdir(HERE + '/pg/pglite'): print('db: ' + HERE + '/pg/pglite is missing (npm package @electric-sql/pglite 0.3.16); no verdict'); return 75
    pack_extensions(); write = '--no-write' not in sys.argv
    asked = [a for a in sys.argv[1:] if not a.startswith('--')]
    if not os.path.isdir('supabase/migrations'): print('db: run it from a DesKilo worktree'); return 2
    if not os.path.isdir('supabase/tests/database') or not os.path.isdir('supabase/schema/functions'):
        print('db: this worktree holds only a part of the files (git sparse-checkout disable); no verdict'); return 75
    suite = sorted(glob.glob('supabase/tests/database/*.sql'))
    files = [f for f in suite if os.path.basename(f) not in SLOW]
    if '--snapshots' in sys.argv: files = []
    elif asked:
        files = [f for f in suite if any(os.path.basename(f).startswith(a + '_') or os.path.basename(f) == os.path.basename(a) for a in asked)]
        if not files: print('db: no pgTAP file for ' + ' '.join(asked)); return 2
    rounds = run('git', 'for-each-ref', '--format=%(refname:short)', 'refs/remotes/origin/int/').stdout.split()
    newest = max(rounds, key=lambda r: int((re.findall(r'(\d+)$', r) or ['0'])[0]))
    fork = git('merge-base', 'HEAD', newest).strip()
    changed = [l.split('\t') for l in git('diff', '--no-renames', '--name-status', fork, '--', 'supabase/migrations').splitlines()]
    new = [os.path.basename(p) for s, p in changed if s == 'A'] + [os.path.basename(p) for p in git('ls-files', '-o', '--exclude-standard', 'supabase/migrations').splitlines()]
    new = sorted({f for f in new if f.endswith('.sql')}, key=number)
    last = max(map(number, git('ls-tree', '--name-only', fork + ':supabase/migrations').split()))
    whole = any(s != 'A' for s, p in changed if p.endswith('.sql')) or any(number(f) <= last for f in new)
    red = 0
    # What the platform's own role may not do, and codes refuse() does not take: here a superuser runs, and a refusal nobody tests.
    touched = [p for p in (git('diff', '--name-only', '--diff-filter=AM', fork, '--', 'supabase') + git('ls-files', '-o', '--exclude-standard', 'supabase')).split() if p.endswith('.sql')]
    for p in touched:
        if '/schema/' in p: continue
        for i, l in enumerate(open(p, errors='replace'), 1):
            l = l.split('--')[0]
            if re.search(r"set_config\(\s*'session_replication_role", l): print(f"RED {p}:{i}: the platform refuses set_config('session_replication_role'): use the statement set local session_replication_role"); red += 1
            if re.search(r"refuse\(\s*'DK\d", l): print(f"RED {p}:{i}: refuse() takes lettered codes only: raise exception '...' using errcode = 'DK409' instead"); red += 1
    with tempfile.TemporaryDirectory(prefix='deskilo-db-') as tmp:
        data = tmp + '/data'
        if whole:
            open(tmp + '/list', 'w').write('\n'.join(sorted((f for f in os.listdir('supabase/migrations') if f.endswith('.sql')), key=number)))
            code, said = node('build', data, 'supabase/migrations', tmp + '/list', 'platform')
        else:
            base = base_of(fork)
            if base is None: return 75
            clone(base, data); code, said = 0, ''
            if new:
                open(tmp + '/list', 'w').write('\n'.join(new)); code, said = node('build', data, 'supabase/migrations', tmp + '/list')
        if code: print(said or 'db: the migrations did not run; no verdict'); return 1 if said.startswith('RED') else 75
        print(f"db: {'every migration' if whole else 'int and ' + (', '.join(new) or 'no new migration')} replayed in {time.time() - start:.0f} s")
        differ = snapshots(data, tmp, write)
        if differ: print(('db: WRITTEN, commit them and run regen.sh: ' if write else 'db: differ from the migrations: ') + '; '.join(differ))
        else: print('db: contract, policies and function snapshots are what the migrations build')
        known = fingerprint(files) if files and not asked else ''; proof = f'{CACHE}/green/{known}'
        if known and os.path.exists(proof) and not red:
            print('db: the suite was green on this SQL before; not run again'); files = []
        elif known:
            # one check of the CI job outside the suite; it is written as a pgTAP file
            open(tmp + '/workspace_alignment.sql', 'w').write(run('python3', '-B', 'scripts/workspace_alignment_check.py', '--sql').stdout)
            files.append(tmp + '/workspace_alignment.sql')
        if files and not asked and not lock(CACHE + '/suite.lock', 420): print('db: another worktree runs the whole suite; no verdict'); return 75
        try: found = tests(data, tmp, files) if files else {}
        finally:
            if files and not asked: shutil.rmtree(CACHE + '/suite.lock', ignore_errors=True)
    missing = [f for f in files if f not in found]
    if missing: print(f'db: {len(missing)} file(s) gave no answer ({os.path.basename(missing[0])}); no verdict'); return 75
    count, reds, undecided = 0, 0, 0
    for f in files:
        r, name = found[f], os.path.basename(f); count += r['ran']
        # The database here has one connection and shows no advisory locks: what a file asserts about them only CI can answer.
        locks = [b for b in r['bad'] if 'lock' in b.split('\n')[0] and 'pg_locks' in open(f).read()]; undecided += len(locks)
        bad = [b for b in r['bad'] if b not in locks]
        if not bad and not r['error'] and r['plan'] in (None, r['ran']): continue
        reds += 1; print(f"RED {name}: ran {r['ran']} of {r['plan']}")
        for b in bad[:12]: print('  ' + re.sub(r'\n#?\s*', ' | ', b)[:600])
        if r['error']: print('  ' + r['error'][:700])
    if files: print(f'db: {count} assertions of {len(files)} pgTAP files, {reds} file(s) red, {time.time() - start:.0f} s in all' + ('' if asked else '; left to CI: 264') + (f', {undecided} assertion(s) about locks' if undecided else ''))
    if reds or red: return 1
    if known: os.makedirs(CACHE + '/green', exist_ok=True); open(proof, 'w').close()
    if differ and not write: return 1
    if '--snapshots' in sys.argv: return 0
    clean = not differ and not git('status', '--porcelain', '-uno').strip()
    print(('DB GREEN ' + git('rev-parse', 'HEAD').strip()[:10] + ('' if not asked else ' (only the files named)')) if clean else 'db: green; for the READY evidence commit everything and run it once more without file names')
    return 0


sys.exit(main())

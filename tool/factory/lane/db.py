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
It WRITES assets/instance/contract.txt, policies.txt, grants.txt and supabase/schema/functions/ of the worktree when they differ: commit
them, then run regen.sh as always. --no-write only says so. --snapshots does only this part, without tests.
The whole run repeats the pgTAP files the branch changes with every call the first of its connection, then at every hour of
tomorrow, on the six days after, at the turn of the month and on both nights the clock changes (--hours with file numbers does
it for those). The first: a plan kept from an earlier call hides "record is not assigned yet" from a later one. Why: on 25 Dec 2026 a class placed at
the current hour met another one at 05:00, and "tomorrow" was a Saturday; every run of everybody was red for that hour.
"DB GREEN <sha>" of a run on committed work is the READY evidence of an item with SQL; a lane's db-preview is needed only for a race
script (-f race=<script>): the train repeats the whole database part in CI before it merges anything.
A statement may keep 4 GB of temporary files (DB_TEMP_LIMIT); one that needs more is red, with its file, line and text.
What it cannot see: two connections at once (locks, races), and the writes attempted on posted
documents (scripts/posted_documents_check.sh, in the train), what a superuser may do and the platform's role may not
(set_config of session_replication_role is looked for in the text), and the order of sorted names: here a text sorts by its
bytes (capitals first), in CI and on the hosted server by the language. A test that sorts names says: order by name collate "C".
Exit: 0 green, 1 red, 75 no verdict. EDIT RULE: write a copy, try it, mv it over this file.
"""
import contextlib, datetime, glob, hashlib, json, os, re, shutil, subprocess, sys, tarfile, tempfile, time

HERE = os.path.dirname(os.path.abspath(__file__))
WORK = HERE + '/pg/work.mjs'
# Seconds one test file may take: three times the slowest one (264, 202 s on 30 Dec 2026). A file without an end held every lane up for 87 minutes that day.
FILE_LIMIT = float(os.environ.get('DB_FILE_LIMIT', 610))
CACHE = os.environ.get('DB_CACHE', os.path.expanduser('~/.claude/cache/pg'))
KEEP = 4
# Run after the migrations wherever they are replayed: takes out the address of a real installation they leave behind.
# A branch from before it has no such file.
NOBODY = 'scripts/calls_nobody.sql'
# One file that takes three minutes here and reads code, not data. It runs here when a new migration names the table it is about
# (28 Dec: it was left to CI always, and a red there cost an item a whole round), else in CI.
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


def replay(data, tree, names, empty=False):
    """Runs the migrations named in the file names on the database data, on a new one when empty is set, then NOBODY."""
    return node('build', data, tree, names, 'platform' if empty else '', *([NOBODY] if os.path.exists(NOBODY) else []))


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


@contextlib.contextmanager
def own_folder():
    """A folder for one run, 0.7 GB with its database. Python clears it at the end, but not when the run is stopped from
    outside: seven such folders stood there on 25 Dec 2026 after three hours, 4.7 GB. So each says in the file pid whose it
    is, and the next run clears those whose program is gone."""
    for old in glob.glob(tempfile.gettempdir() + '/deskilo-db-*'):
        try: os.kill(int(open(old + '/pid').read()), 0)
        except ProcessLookupError: shutil.rmtree(old, ignore_errors=True)
        except (OSError, ValueError): pass  # in use, or no file: ~/.claude/lead-tools/tmp_tidy.sh takes it after an hour
    with tempfile.TemporaryDirectory(prefix='deskilo-db-') as tmp:
        with open(tmp + '/pid', 'w') as f: f.write(str(os.getpid()))
        yield tmp


def base_of(ref):
    """The database of every migration of a commit, built once and kept."""
    tree = git('rev-parse', ref + ':supabase/migrations').strip()
    made = platform_hash()
    home = f'{CACHE}/{tree[:12]}-{made[:8]}'
    if os.path.isdir(home): os.utime(home); return home
    if not lock(CACHE + '/build.lock', 240): return None
    try:
        if os.path.isdir(home): return home
        with own_folder() as tmp:
            with open(tmp + '/a.tar', 'wb') as f: subprocess.run(['git', 'archive', ref, 'supabase/migrations'], stdout=f, check=True)
            subprocess.run(['tar', 'xf', tmp + '/a.tar', '-C', tmp], check=True)
            files = sorted(os.listdir(tmp + '/supabase/migrations'), key=number)
            open(tmp + '/list', 'w').write('\n'.join(f for f in files if f.endswith('.sql')))
            code, said = replay(tmp + '/data', tmp + '/supabase/migrations', tmp + '/list', empty=True)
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
    # the list of read and write rights: a branch from before it has neither the question nor the file
    rights = ['scripts/public_grants.sql'] if os.path.exists('scripts/public_grants.sql') else []
    code, said = node('snap', tmp + '/snapdata', tmp + '/c.sql', tmp + '/f.sql', tmp, *rights)
    if code: raise SystemExit('db: the snapshots could not be read\n' + said)
    differ = []
    for name in ('contract', 'policies') + (('grants',) if rights else ()):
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


def platform_hash():
    """The files that stand in for the hosted platform and NOBODY, as one hash: a change of them makes a new database and a new proof."""
    stand_ins = [HERE + '/pg/platform.sql', HERE + '/pg/work.mjs', *sorted(glob.glob(HERE + '/pg/extension/*'))]
    return hashlib.sha1(b''.join(open(f, 'rb').read() for f in stand_ins + [NOBODY] * os.path.exists(NOBODY))).hexdigest()


def fingerprint(files):
    """What the suite's answer depends on: the stand-in of the platform, every migration and every test file."""
    h = hashlib.sha1(platform_hash().encode())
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
    found, endless, running = {}, {}, {}
    def begin(i, fs):
        # A database of its own each time: a worker that was ended may leave its files half written.
        at = f'{tmp}/t{i}.{len(fs)}'; clone(data, at); out = f'{tmp}/r{i}.{len(fs)}.json'
        running[i] = [subprocess.Popen(['node', WORK, 'test', at, out, *fs], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL), out, fs, 0, time.time()]
    def answers(out):
        try: return json.load(open(out))
        except (OSError, ValueError): return {}
    try:
        for i, (_, fs) in enumerate(parts): begin(i, fs)
        while running:
            time.sleep(0.5)
            for i, (p, out, fs, known, since) in list(running.items()):
                over = p.poll() is not None; have = answers(out)
                if over: found.update(have); del running[i]; continue
                # The worker writes its answers after each file, so the first file without one is the file at work.
                if len(have) > known: running[i][3:] = [len(have), time.time()]; continue
                if time.time() - since < FILE_LIMIT: continue
                p.kill(); p.wait(); have = answers(out); found.update(have); del running[i]
                rest = [f for f in fs if f not in have]
                if rest:
                    # What ran before it in the same database may be the reason, so the order is kept.
                    order = f'{CACHE}/no-end-{os.path.basename(rest[0])}.txt'; open(order, 'w').write('\n'.join(os.path.basename(f) for f in fs if f in have) + '\n')
                    endless[rest[0]] = {'ran': 0, 'plan': None, 'bad': [], 'error': f'no end after {FILE_LIMIT / 60:.0f} minutes; the files before it, in order: {order}', 'ms': 0}
                    if rest[1:]: begin(i, rest[1:])
    finally:
        for p, *_ in running.values():
            if p.poll() is None: p.kill()
    took.update({os.path.basename(f): r['ms'] for f, r in found.items()}); found.update(endless)
    json.dump(took, open(CACHE + '/ms.json', 'w'))
    return found


def wrong(r, f):
    """The red checks of one file, and those only CI can answer: the database here has one connection and shows no advisory locks."""
    locks = [b for b in r['bad'] if 'lock' in b.split('\n')[0] and 'pg_locks' in open(f).read()]
    return [b for b in r['bad'] if b not in locks], len(locks)


def fine(r, f):
    return not wrong(r, f)[0] and not r['error'] and r['plan'] in (None, r['ran'])


def moments(today):
    """Every hour of tomorrow, ten o'clock on the six days after, the turn of the month and the nights the clock changes, in UTC."""
    day = datetime.timedelta(days=1); at = lambda d, h, m=20: f'{d:%Y-%m-%d}T{h:02d}:{m:02d}:00Z'
    first = (today.replace(day=1) + 32 * day).replace(day=1)
    sunday = lambda y, m: next(d for d in (datetime.date(y, m, 31) - n * day for n in range(7)) if d.weekday() == 6)
    turns = [d for y in (today.year, today.year + 1) for d in (sunday(y, 3), sunday(y, 10)) if d > today][:2]
    return ([at(today + day, h) for h in range(24)] + [at(today + n * day, 10) for n in range(2, 8)]
            # five past midnight in Paris, in summer and in winter: what began ten minutes ago began in the month before (#5806)
            + [at(first - day, 22, 5), at(first - day, 22), at(first - day, 23, 5), at(first, 0)] + [at(d - day, 23) for d in turns])


def at_other_hours(data, tmp, files):
    """The branch's own files on a fresh connection, then as if it were each of those moments; at most about four minutes. Returns how many are red."""
    took = {}
    try: took = json.load(open(CACHE + '/ms.json'))
    except (OSError, ValueError): pass
    when = moments(datetime.datetime.now(datetime.timezone.utc).date())
    when = when[::1 + sum(took.get(os.path.basename(f), 400) for f in files) * len(when) // 240000]
    start = time.time(); reds, left, found = 0, list(files), {}
    while left:
        at = f'{tmp}/h{len(left)}'; clone(data, at); out = at + '.json'
        p = subprocess.Popen(['node', WORK, 'hours', at, out, ','.join(when), *left], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        known, since, stuck = -1, time.time(), None
        try:
            while p.poll() is None and not stuck:
                time.sleep(0.5)
                try: have = json.load(open(out))
                except (OSError, ValueError): have = {}
                count = sum(len(r) for r in have.values())
                if count > known: known, since = count, time.time()
                elif time.time() - since >= FILE_LIMIT:
                    # The worker goes round by moments: the first pair without an answer is the one at work.
                    stuck = next(((m, f) for m in ['fresh', *when] for f in left if m not in have.get(f, {})), None)
        finally:
            if p.poll() is None: p.kill(); p.wait()
        if not stuck:
            try: found = json.load(open(out))
            except (OSError, ValueError): print('db: no answer for the other hours'); return reds
            break
        moment, f = stuck; reds += 1; left.remove(f)
        print(f"RED {os.path.basename(f)}: no end after {FILE_LIMIT / 60:.0f} minutes " + ('when every call is the first of its connection' if moment == 'fresh' else f'at another hour (UTC: {moment[5:16].replace("T", " ")})'))
    def details(r, f):
        for b in wrong(r, f)[0][:3]: print('  ' + re.sub(r'\n#?\s*', ' | ', b)[:400])
        if r['error']: print('  ' + r['error'][:400])
    for f in left:
        first = found.get(f, {}).pop('fresh', None)
        if first and not fine(first, f):
            reds += 1; print(f"RED {os.path.basename(f)} when every call is the first of its connection (a plan of an earlier call hides it else): ran {first['ran']} of {first['plan']}")
            details(first, f); continue
        bad = [(m, r) for m, r in found.get(f, {}).items() if not fine(r, f)]
        if not bad: continue
        reds += 1; m, r = bad[0]; hours = ', '.join(m[5:16].replace('T', ' ') for m, _ in bad[:6]) + (' ...' if len(bad) > 6 else '')
        print(f"RED {os.path.basename(f)} at another hour ({len(bad)} of {len(when)} moments, UTC: {hours}): ran {r['ran']} of {r['plan']}")
        details(r, f)
    print(f'db: {len(files)} changed pgTAP file(s) on a fresh connection and at {len(when)} other moments, {reds} red, {time.time() - start:.0f} s')
    return reds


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
    if files and not asked and any('/migrations/' in p and re.search(r'\bprofiles\b', open(p, errors='replace').read()) for p in touched):
        files += [f for f in suite if os.path.basename(f) in SLOW]
    for p in touched:
        if '/schema/' in p: continue
        for i, l in enumerate(open(p, errors='replace'), 1):
            l = l.split('--')[0]
            if re.search(r"set_config\(\s*'session_replication_role", l): print(f"RED {p}:{i}: the platform refuses set_config('session_replication_role'): use the statement set local session_replication_role"); red += 1
            if re.search(r"refuse\(\s*'DK\d", l): print(f"RED {p}:{i}: refuse() takes lettered codes only: raise exception '...' using errcode = 'DK409' instead"); red += 1
    with own_folder() as tmp:
        data = tmp + '/data'
        if whole:
            open(tmp + '/list', 'w').write('\n'.join(sorted((f for f in os.listdir('supabase/migrations') if f.endswith('.sql')), key=number)))
            code, said = replay(data, 'supabase/migrations', tmp + '/list', empty=True)
        else:
            base = base_of(fork)
            if base is None: return 75
            clone(base, data); code, said = 0, ''
            if new:
                open(tmp + '/list', 'w').write('\n'.join(new)); code, said = replay(data, 'supabase/migrations', tmp + '/list')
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
        mine = [f for f in files if f in found and ('--hours' in sys.argv if asked else f in touched)]
        if mine and all(fine(r, f) for f, r in found.items()): red += at_other_hours(data, tmp, mine)
    missing = [f for f in files if f not in found]
    if missing: print(f'db: {len(missing)} file(s) gave no answer ({os.path.basename(missing[0])}); no verdict'); return 75
    count, reds, undecided = 0, 0, 0
    for f in files:
        r, name = found[f], os.path.basename(f); count += r['ran']
        bad, locks = wrong(r, f); undecided += locks
        if fine(r, f): continue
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

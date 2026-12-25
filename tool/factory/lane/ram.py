#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""ram.py: one memory budget for every heavy job on this Mac (16 GB), across all sessions.

Why (22 Dec 2026): the Mac panicked four times in an hour. The trigger was git: its automatic maintenance started several
repacks at once, 5 to 10 GB each (now off, see "check"). But the analyzer (4.7 GB), a test run (4.5 GB), the pgTAP suite
(0.7 GB a process) and the source rules (1.8 GB) each had a lock of their own and none knew of the others: together they
do not fit beside four sessions either. Here a job says what it needs and waits until that is free.

  ram.py take NAME MB PID [WAIT_S]        waits for room and books it for process PID; the booking ends with that process
  ram.py run  NAME MB [WAIT_S] -- CMD...  the same around one command, and stops it when it grows past 1.6 times MB, when
                                          it hangs, or when the Mac runs short and it is the youngest job
  ram.py status                           who holds what, who waits, what is free
  ram.py check                            is this Mac set up so that it cannot run out again? one line per problem
Exit: the command's own; 75 no room in time, stopped for the others, or hung (no verdict, never a red: run it again); 99 it
grew without bound.
Take the room LAST, after every other lock: a job that holds memory must not wait for anything.
EDIT RULE: never rewrite this file in place while sessions run; write a copy, try it, and mv it over this file.
"""
import fcntl, json, os, re, signal, stat, subprocess, sys, time

DIR = os.environ.get('RAM_DIR', '/tmp/deskilo-ram')
BUDGET = int(os.environ.get('RAM_BUDGET_MB', 7000))    # all heavy jobs together; the rest is macOS, the apps, the sessions
FLOOR = 1000                                           # stays free after a job has taken all it asked for (800 until 24 Dec)
LOW_LEVEL = 18                                         # kern.memorystatus_level (percent) at which the youngest job goes
SMALL = 2900                                           # a job up to this size (a small test run) may pass a bigger one that waits
STALL = int(os.environ.get('RAM_STALL_S', 240))        # a job without a second of processor time for this long hangs (24 Dec: a
                                                       # generator hung for 15 min with 3000 MB booked, four sessions behind it)
REPO = os.path.expanduser('~/orgcowrk')


def out(*args):
    return subprocess.run(args, capture_output=True, text=True).stdout


def free_mb():
    """What a new job can really get: free pages and the file cache. Inactive program memory does not count."""
    text = out('vm_stat'); size = int(re.search(r'page size of (\d+)', text)[1])
    pages = {k: int(v) for k, v in re.findall(r'^"?([A-Za-z -]+)"?:\s+(\d+)\.', text, re.M)}
    return (pages['Pages free'] + pages['File-backed pages'] + pages['Pages purgeable']) * size // 2**20


def level():
    try: return int(out('sysctl', '-n', 'kern.memorystatus_level'))
    except ValueError: return 100


def alive(pid):
    try: os.kill(pid, 0); return True
    except ProcessLookupError: return False
    except PermissionError: return True


def cpu_s(text):
    """The processor time as ps writes it, [HH:]MM:SS.cc, in seconds."""
    total = 0.0
    for part in text.replace(',', '.').replace('-', ':').split(':'): total = total * 60 + float(part)
    return total


def tree(root):
    """What a process and all it started hold (MB) and have worked (seconds of processor time)."""
    kids, seen = {}, {}
    for line in out('ps', '-axo', 'pid=,ppid=,rss=,time=').splitlines():
        p, pp, r, t = line.split(); kids.setdefault(int(pp), []).append(int(p)); seen[int(p)] = (int(r), cpu_s(t))
    todo, rss, cpu = [root], 0, 0.0
    while todo: p = todo.pop(); r, t = seen.get(p, (0, 0.0)); rss += r; cpu += t; todo += kids.get(p, [])
    return rss // 1024, cpu


def tree_mb(root): return tree(root)[0]


def entries(kind):
    """The live bookings (job) or waiters (wait), oldest first; those of dead processes are removed."""
    found = []
    for name in os.listdir(DIR):
        if not name.startswith(kind + '-'): continue
        path = DIR + '/' + name
        try: e = json.load(open(path))
        except (OSError, ValueError): continue
        if alive(e['pid']): found.append(e)
        else:
            try: os.remove(path)
            except OSError: pass
    return sorted(found, key=lambda e: e['since'])


def save(kind, entry):
    path = f"{DIR}/{kind}-{entry['pid']}"
    with open(path + '.tmp', 'w') as f: json.dump(entry, f)
    os.replace(path + '.tmp', path)


def remove(kind, pid):
    try: os.remove(f'{DIR}/{kind}-{pid}')
    except OSError: pass


def room(mb, pid):
    """None when the job fits now, else the reason it does not."""
    jobs = [j for j in entries('job') if j['pid'] != pid]
    booked = sum(j['mb'] for j in jobs)
    if jobs and booked + mb > BUDGET: return f'{booked} of {BUDGET} MB booked by ' + ', '.join(j['name'] for j in jobs)
    # a job that has just started has not taken its memory yet: what it will still take is not free
    coming = sum(max(0, j['mb'] - tree_mb(j['pid'])) for j in jobs); free = free_mb()
    if free - coming < mb + (FLOOR if jobs else 300): return f'{free} MB free, {coming} MB of it still to be taken by running jobs'
    return None


def take(name, mb, pid, seconds):
    own_dir()
    me = {'name': name, 'mb': mb, 'pid': pid, 'since': time.time(), 'cwd': os.getcwd()}
    save('wait', me); told = 0
    try:
        while True:
            with open(DIR + '/lock', 'w') as gate:
                fcntl.flock(gate, fcntl.LOCK_EX)
                why = room(mb, pid)
                older = [w for w in entries('wait') if w['since'] < me['since'] and w['pid'] != pid]
                # Whoever needs no more than this one and came first goes first. A small job may pass a big one that waits:
                # for 5 min always; after that only while the big one would still fit beside all the small jobs, or could not
                # start without them either because another big one runs. So none of them can hold it up.
                if why is None and older:
                    first, jobs = older[0], entries('job')
                    turn = next((w for w in older if w['mb'] <= mb), None)
                    small = mb + sum(j['mb'] for j in jobs if j['mb'] <= SMALL); big = sum(j['mb'] for j in jobs if j['mb'] > SMALL)
                    holds = time.time() - first['since'] > 300 and small + first['mb'] > BUDGET >= big + first['mb']
                    if turn: why = 'behind ' + turn['name']
                    elif mb > SMALL or holds: why = 'behind ' + first['name']
                if why is None: save('job', {**me, 'since': time.time()}); return True
            waited = time.time() - me['since']
            if waited > seconds or not alive(pid):
                print(f'ram: no room for {name} ({mb} MB) after {waited:.0f} s: {why}', file=sys.stderr); return False
            if waited >= told: print(f'ram: {name} ({mb} MB) waits: {why}', file=sys.stderr, flush=True); told = waited + 60
            time.sleep(3)
    finally: remove('wait', pid)


def run(name, mb, seconds, command):
    if not take(name, mb, os.getpid(), seconds): return 75
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(143))
    # a group of its own, so that everything it started goes with it; nice keeps the screen server ahead of it
    child = subprocess.Popen(command, start_new_session=True, preexec_fn=lambda: os.nice(5)); peak, verdict = 0, None
    worked, moved = 0.0, time.monotonic()
    try:
        while verdict is None:
            try: child.wait(2); break
            except subprocess.TimeoutExpired: pass
            used, cpu = tree(child.pid); peak = max(peak, used)
            if cpu > worked + 1 or cpu < worked: worked, moved = cpu, time.monotonic()    # a part that ended takes its time along
            if used > mb * 1.6: verdict = (99, f'it grew to {used} MB, {mb} were asked for')
            elif time.monotonic() - moved > STALL: verdict = (75, f'it hangs: no processor time for {STALL} s. No verdict, run it again')
            elif level() < LOW_LEVEL and entries('job')[-1]['pid'] == os.getpid(): verdict = (75, f'the Mac runs short of memory ({level()} % left) and this is the youngest job')
    finally:
        if child.poll() is None:
            try: os.killpg(child.pid, signal.SIGKILL)
            except OSError: pass
            child.wait()
        remove('job', os.getpid())
    if verdict: print(f'ram: {name} stopped: {verdict[1]}', file=sys.stderr); return verdict[0]
    print(f'ram: {name} peak {peak} MB of {mb}', file=sys.stderr)
    return child.returncode if child.returncode >= 0 else 128 - child.returncode


def check():
    bad = []
    git = lambda key: out('git', '-C', REPO, 'config', '--get', key).strip()
    if git('maintenance.auto') != 'false' or git('gc.auto') != '0':
        bad.append('git may start its own repacks (22 Dec: 17 to 24 GB): git -C ~/orgcowrk config maintenance.auto false; git -C ~/orgcowrk config gc.auto 0')
    if not git('pack.windowmemory') or not git('pack.threads'): bad.append('git packs without a memory limit: set pack.windowMemory 256m and pack.threads 2')
    for line in out('ps', '-axo', 'pid=,rss=,args=').splitlines():
        pid, rss, args = line.split(None, 2)
        if int(rss) > 2_000_000 and re.match(r'(\S*/)?git(-\S+)?\s(.*\s)?-*(pack-objects|repack|maintenance|gc)\b', args): bad.append(f'git process {pid} holds {int(rss) // 1024} MB: {args[:90]}')
    if level() < 25: bad.append(f'only {level()} % of the memory is left')
    disk = os.statvfs('/System/Volumes/Data'); gb = disk.f_bavail * disk.f_frsize / 1e9
    if gb < 14: bad.append(f'{gb:.0f} GB of disk left')
    for b in bad: print('RAM CHECK: ' + b)
    return 1 if bad else 0


def status():
    own_dir(); jobs = entries('job')
    print(f"free {free_mb()} MB, level {level()} %, booked {sum(j['mb'] for j in jobs)} of {BUDGET} MB")
    for kind in ('job', 'wait'):
        for e in entries(kind): print(f"  {'runs ' if kind == 'job' else 'waits'} {e['name']} {e['mb']} MB (now {tree_mb(e['pid'])}), {time.time() - e['since']:.0f} s, pid {e['pid']}, {os.path.basename(e['cwd'])}")
    return 0


def own_dir():
    """The folder of the bookings, only if it is this user's own: /tmp is shared, and a folder or link somebody else put
    there first could point the lock and the bookings at other files. Refused = 75, no verdict."""
    os.makedirs(DIR, mode=0o700, exist_ok=True)
    s = os.lstat(DIR)
    if not stat.S_ISDIR(s.st_mode) or s.st_uid != os.getuid() or s.st_mode & 0o022:
        print(f'ram: {DIR} is not a folder that only you can write; remove it and try again', file=sys.stderr)
        sys.exit(75)

def main(a):
    if a[:1] == ['take'] and len(a) in (4, 5): return 0 if take(a[1], int(a[2]), int(a[3]), int(a[4]) if len(a) == 5 else 1200) else 75
    if a[:1] == ['run'] and '--' in a:
        i = a.index('--')
        if i in (3, 4) and a[i + 1:]: return run(a[1], int(a[2]), int(a[3]) if i == 4 else 1200, a[i + 1:])
    if a == ['status']: return status()
    if a == ['check']: return check()
    print(__doc__, file=sys.stderr); return 2


if __name__ == '__main__': sys.exit(main(sys.argv[1:]))

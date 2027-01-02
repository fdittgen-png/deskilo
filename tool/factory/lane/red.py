#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""red.py <run id>: everything a red CI run found, on one page: each failed job, its failed steps, EVERY failing test with
the first lines of its message, the analyzer's findings, pgTAP's failures and the error annotations.

Use it for the first look at any red run (preview, database preview, merge run, batch) instead of reading or cutting its
log: on 22 Dec 2026 a log cut to 60 lines hid the ninth of nine failures, which came back as a second red.
  red.py 51022699359            the whole list
  red.py 51022699359 --long     with up to 40 lines of each message instead of 6
Reads GitHub once per failed job. A cancelled part is no verdict and is named first, with where its test groups stood.
Exit: 0 printed; 1 the run has no failed job; 2 GitHub did not answer.
EDIT RULE: never rewrite this file in place; write a copy, try it, and mv it over this file.
"""
import datetime, json, re, subprocess, sys

args = [a for a in sys.argv[1:] if not a.startswith('--')]
if len(args) != 1 or not re.search(r'\d{6,}', args[0]):
    sys.exit(__doc__)
run = re.findall(r'\d{6,}', args[0])[0]
keep = 40 if '--long' in sys.argv else 6
REPO = 'repos/fdittgen-png/deskilo/actions'


# gh prints no log with colours in it unless it is told to (since version 2.108); an older one does not know the option.
RAW = ['--allow-escape-sequences']
if RAW[0] not in subprocess.run(['gh', 'api', '--help'], capture_output=True, text=True, errors='replace').stdout:
    RAW = []


def gh(path):
    r = subprocess.run(['gh', 'api', f'{REPO}/{path}', *RAW], capture_output=True, text=True, errors='replace')
    if r.returncode:
        print(f'red: GitHub did not answer for {path}: {r.stderr.strip()[:200]}')
        sys.exit(2)
    return r.stdout


STAMP = re.compile(r'^\d{4}-\d\d-\d\dT[\d:.]+Z ')
COLOUR = re.compile(r'\x1b\[[0-9;]*m')
PROGRESS = re.compile(r'^\d\d:\d\d(?::\d\d)? \+\d+(?: ~\d+)?(?: -\d+)?: ')
FRAME = re.compile(r'^\s*(package:|test/\S+ \d+:\d+ |dart:|#\d+|\s*at |=====|When the exception was thrown|\(elided|════|^\s*$)')
CROSS = re.compile(r'^(##\[group\])?\s*(❌|✖|✗) ')
short = lambda s: re.sub(r'/home/runner/work/deskilo/deskilo/', '', s)


def findings(log):
    """The failing tests with the start of their message, then every other line that says what is wrong."""
    lines = [COLOUR.sub('', STAMP.sub('', l)).rstrip() for l in log.split('\n')]
    tests, other, i = {}, [], 0
    while i < len(lines):
        l = lines[i]
        name = None
        if l.endswith('[E]') and PROGRESS.match(l):          # flutter test's own report
            name = PROGRESS.sub('', l)[:-3].strip()
        elif CROSS.match(l) and '_test.dart' in l:             # the merge run's report, one line for each test
            name = re.sub(r'^build/test_bundles/\w+\.dart: ', '', short(CROSS.sub('', l))).removesuffix(' (failed)')
            name = re.sub(r'^(\S+_test\.dart): ', r'\1 ', name)   # the lone second run writes a colon after the file
        if name:
            name, body, j = short(name), [], i + 1
            while j < len(lines) and len(body) < keep:
                m = lines[j]
                if PROGRESS.match(m) or m.startswith('##[') or m.startswith('✅') or CROSS.match(m):
                    break
                if m.strip() and not FRAME.match(m):
                    body.append(short(m.strip())[:240])
                j += 1
            if len(body) > len(tests.get(name, [])) or name not in tests:
                tests[name] = body
        elif re.match(r'^\s*(info|warning|error) [-•] \S+:\d+', l):   # the analyzer
            other.append(short(l.strip()))
        elif re.search(r'(^|\s)not ok \d+', l) and '# TODO' not in l:     # pgTAP
            other.append(l.strip())
        elif re.match(r'^# Failed test \d+', l):                          # pgTAP through pg_prove: the test, then have and want
            say = [l.strip()]
            while i + 1 < len(lines) and re.match(r'^# {3,}\S', lines[i + 1]) and len(say) < 5:
                i += 1
                say.append(re.sub(r'\s+', ' ', lines[i].lstrip('# ')).strip())
            other.append(' | '.join(say))
        elif re.search(r'\(Wstat: \d+ .*Tests: \d+', l):                  # the file it was in, or a file that ended early
            why = [m.strip() for m in lines[i + 1:i + 3] if re.match(r'^\s+(Failed test|Parse errors|Non-zero)', m)]
            other.append(' '.join(l.split()) + ' ' + '; '.join(why))
        elif l.startswith('##[error]') and 'Process completed with exit code' not in l:
            other.append(short(l[9:].strip()))
        elif re.match(r'^=== \S+/failure\.txt$', l) and i + 1 < len(lines):   # a browser walk: its journey, the step and what the page did not show
            other.append(short(lines[i + 1].strip()))
        elif re.search(r'\bERROR:  ', l) and 'raise' not in l:            # psql
            other.append(l.strip())
        i += 1
    # A file red in a bundle runs again alone, and that lone run is the verdict: what passed there is not red (22 Dec).
    leaks = sorted(set(re.findall(r'BUNDLE LEAK: (\S+_test\.dart) \(red in bundle', '\n'.join(lines))))
    tests = {n: b for n, b in tests.items() if n.split(' ', 1)[0] not in leaks}
    # A test process that takes all memory looks like a runner that GitHub stopped (22 Dec: read wrongly, two reruns lost).
    if 'received a shutdown signal' in log or 'lost communication with the server' in log:
        free = re.findall(r'memory: (\d+) MB free', log)
        if free and int(free[-1]) < 600:
            other.insert(0, f'OUT OF MEMORY: {free[-1]} MB were free before the runner was stopped. A rerun will not help: '
                            'too many heavy test bundles run side by side (tool/test_bundles/weights.dart, TEST_CONCURRENCY).')
        else:
            other.insert(0, 'the runner was stopped, and the log shows no lack of memory: one rerun is justified')
    return tests, list(dict.fromkeys(o[:300] for o in other)), leaks


def stopped(job):
    """What to say about a part that was cancelled: how long it ran and, when it ran into its limit, where its test groups stood."""
    at = lambda t: datetime.datetime.fromisoformat(t.replace('Z', '+00:00'))
    ran = (at(job['completed_at']) - at(job['started_at'])).total_seconds() / 60 if job.get('started_at') and job.get('completed_at') else 0
    said = f"NO VERDICT: {job['name']} was cancelled after {ran:.0f} min"
    if ran < 15:
        return said
    last = {}
    for l in gh(f"jobs/{job['id']}/logs").splitlines():
        m = re.search(r'(\d\d:\d\d:\d\d)\.\d+Z .*test_bundles/(\w+)\.dart: (test/\S+_test\.dart) ?(.*)', l)
        if m:
            last[m[2]] = (m[1], m[3], m[4])
    rows = [f'  {b}: last heard at {t} UTC, {f} {short(say)}' for b, (t, f, say) in sorted(last.items(), key=lambda x: x[1][0]) if 'tearDownAll' not in say]
    return '\n'.join([said + '. A test that does not end? In one of these groups the file AFTER the one named never reported:'] + rows)


info = json.loads(gh(f'runs/{run}'))
jobs = json.loads(gh(f'runs/{run}/jobs?per_page=100'))['jobs']
bad = [j for j in jobs if j['conclusion'] in ('failure', 'timed_out')]
print(f"{info['name']} {run}, {info['head_branch']} {info['head_sha'][:10]}: {info['status']}, {info['conclusion']}; {len(bad)} of {len(jobs)} jobs failed")
open_jobs = [j['name'] for j in jobs if j['status'] != 'completed']
if open_jobs:
    # 22 Dec: a second red came from findings of a part that was still running when the first red was read
    print(f"NOT FINISHED: {len(open_jobs)} part(s) still open ({', '.join(open_jobs[:6])}). This list is NOT complete: read it again when the run has ended, before you start another run.")
# 25 Dec: a part that ran into its time limit stood beside a red one, was not named, and its endless test came back one run later
gone = [j for j in jobs if j['conclusion'] == 'cancelled']
for j in gone:
    print(stopped(j))
if not bad:
    print('no failed job')
    sys.exit(1)
count, seen = 0, set()
for j in bad:
    log = gh(f"jobs/{j['id']}/logs")
    tests, other, leaks = findings(log)
    print(f"\n== {j['name']} (failed step: {'; '.join(s['name'] for s in j['steps'] if s['conclusion'] == 'failure') or 'none named'})")
    # The nightly run and a run with a day of its own (scripts/tests_day.sh): what is red there and green today has a fixed
    # day in it, or books for a tomorrow that is closed. The database job runs its tests on both days, today's first.
    believed = re.search(r'the tests believe it is (\d+ \w+ \d{4}, [\d:]+ UTC)', log)
    if believed:
        print(f'  ON ANOTHER DAY: tests of this job believed it was {believed[1]}. Red there and green today = the test has a fixed day in it: repair the test')
    for name, body in tests.items():
        count += name not in seen
        print(f'  TEST {name}' + (' (also above)' if name in seen else ''))
        if name not in seen:
            print(''.join(f'       {b}\n' for b in body), end='')
        seen.add(name)
    # the jobs that only repeat that another one failed
    other = [o for o in other if not re.search(r"did not succeed: failure|^\d+ tests passed|' regressed$|^the report is red", o)] or other[:1]
    for o in other[:60]:
        print(f'  {o}')
    for leak in leaks:
        print(f'  not red: {leak} failed beside other files and passed alone; nothing to fix for this item')
    if len(other) > 60:
        print(f'  ... and {len(other) - 60} more lines of this kind: gh api {REPO}/jobs/{j["id"]}/logs')
    if not tests and not other:
        print(f'  nothing recognised in the log; read its end: gh api {REPO}/jobs/{j["id"]}/logs | tail -60')
print(f'\n{count} failing test(s) in all. Fix everything above, then run the check once more.')

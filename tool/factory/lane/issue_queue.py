#!/usr/bin/env python3
# SPDX-License-Identifier: AGPL-3.0-or-later
"""issue_queue.py: what of the open issues can start now, and where a brief, GitHub and the queue (#3542) contradict each other.

  issue_queue.py --next          what can start now, by milestone, in the order of #3542, at most twenty lines (--all: every one)
  issue_queue.py --why 5795      what #5795 waits for, and what that waits for
  issue_queue.py                 every contradiction found, and what a person should read
  issue_queue.py --fix           sets what stands after "After" and is no blocker yet, shows each one first, changes nothing else
It reads GitHub through `gh` (about a hundred small requests, half a minute; --next needs five). Without --fix it only reads.
An issue "can start" when GitHub knows no open blocker for it. Epics, runs by the operator and the milestones Held and Runs are
never offered.
Exit: 0 in order, 1 contradictions found, 2 GitHub did not answer or the call was wrong.
EDIT RULE: never rewrite this file in place; write a copy, try it, and mv it over this file.
"""
import json, os, re, subprocess, sys
from concurrent.futures import ThreadPoolExecutor

REPO = 'repos/fdittgen-png/deskilo'
QUEUE = 3542
OFFERED = ('v3', 'v2.5', 'v4', 'v5')          # the order in which packages are offered
BRIEFED = ('v3', 'v2.5', 'v4')                # the milestones whose packages need the whole brief; v5 is completed later
LINES = 20
NUMBER = re.compile(r'(?<![\w/])#(\d{3,6})\b')
HEADING = re.compile(r'^#{1,6} +(.+?)\s*$', re.M)
ENDINGS = 'dart|ts|sql|py|sh|json|yml|yaml|md|c|h|mjs|txt'


class NoAnswer(Exception):
    """GitHub or git did not answer; nothing is known."""


def gh(path, *more):
    """The answer of GitHub's REST interface to one request."""
    r = subprocess.run(['gh', 'api', f'{REPO}/{path}', *more], capture_output=True, text=True, errors='replace')
    if r.returncode:
        raise NoAnswer(f'{path}: {r.stderr.strip()[:200]}')
    return json.loads(r.stdout or 'null')


def git(*args):
    r = subprocess.run(['git', *args], capture_output=True, text=True, cwd=os.environ.get('FACTORY_ROOT') or None)
    if r.returncode:
        raise NoAnswer(f'git {args[0]}: {r.stderr.strip()[:200]}')
    return r.stdout.split('\n')


def unique(numbers):
    return list(dict.fromkeys(numbers))


def numbers(text):
    return unique(int(n) for n in NUMBER.findall(text))


def aside(text):
    """`text` without what stands in brackets; a bracket that holds only numbers, as in "the books (#5611)", is no aside."""
    return re.sub(r'\((?!#\d+(?:(?:, | and )#\d+)*\))[^()]*\)', '', text)


class After:
    """What a brief says after "After"."""

    def __init__(self, text):
        self.first = []          # the packages that come first
        self.whole = []          # (milestone, packages left out): "every other package of v4 but #5871"
        for clause in aside(text).split(';'):
            clause = clause.strip(' .')
            # an order the other way round, or no order at all
            if clause.lower().startswith(('nothing', 'before ', 'not at the same time')):
                continue
            every = re.search(r'(?:^|every other package of )(v[\d.]*\d)', clause)
            if not every:
                self.first += numbers(clause)
                continue
            self.first += numbers(clause[:every.start()])
            rest = clause[every.end():]
            self.whole.append((every[1], numbers(rest) if rest.startswith(' but') else []))
        self.first = unique(self.first)


class Issue:
    """One open issue as GitHub lists it, and its brief."""

    def __init__(self, raw):
        self.number, self.id, self.title = raw['number'], raw['id'], raw['title']
        self.milestone = (raw.get('milestone') or {}).get('title')
        self.labels = {l['name'] for l in raw['labels']}
        self.body = (raw.get('body') or '').replace('\r\n', '\n').replace('\r', '\n')
        self.open_blockers = (raw.get('issue_dependencies_summary') or {}).get('blocked_by', 0)

    @property
    def is_package(self):
        return self.milestone in OFFERED and not self.labels & {'epic', 'operator'}

    def part(self, *names):
        """What stands under the heading `## Name`, or behind `**Name**` on its line; None when the brief has neither."""
        for name in names:
            heads = list(HEADING.finditer(self.body))
            for i, head in enumerate(heads):
                if head.group(1).lower().startswith(name.lower()):
                    end = heads[i + 1].start() if i + 1 < len(heads) else len(self.body)
                    return re.split(r'^---\s*$', self.body[head.end():end], flags=re.M)[0].strip()
            inline = re.search(r'\*\*%s\*\*:?(.*?)(?= · \*\*|$)' % re.escape(name), self.body, re.M | re.I)
            if inline:
                return inline.group(1).strip()
        return None

    @property
    def after(self):
        return After(self.part('After') or '')

    @property
    def size(self):
        return (re.search(r'\*\*Size\*\* *:?([SML])\b', self.body) or [None, None])[1]

    @property
    def care(self):
        return (re.search(r'\*\*Care\*\* *:?(mechanical|standard|careful)\b', self.body, re.I) or [None, ''])[1].lower() or None

    @property
    def points(self):
        """The checkboxes of the brief: (ticked, what is left)."""
        boxes = re.findall(r'^\s*[-*] \[([ xX])\] *(.*)$', self.body, re.M)
        return sum(1 for mark, _ in boxes if mark != ' '), [text for mark, text in boxes if mark == ' ']


def paths_in(text):
    """Every path in backticks in `text`, `{a,b}` written out; what is to be written (new) is left out."""
    found = []
    for token in re.findall(r'`([^`\s]+/[^`\s]*)`(?! *\(new\))', text):
        token = re.sub(r':\d[\d,-]*$', '', token).rstrip('/')
        choice = re.fullmatch(r'([^{}]*)\{([^{}]*)\}([^{}]*)', token)
        found += [choice[1] + c + choice[3] for c in choice[2].split(',')] if choice else [token]
    return [p for p in found if not re.search(r'[{}*<>$…]', p)]


def written(text):
    """The files and functions a brief names under "Writes"."""
    files = set(re.findall(r'[\w./-]*\w\.(?:%s)\b' % ENDINGS, text))
    rest = re.sub(r'[\w./-]*\w\.(?:%s)\b|\S*/\S*' % ENDINGS, ' ', text)
    return files | set(re.findall(r'\b[a-z][a-z0-9]*(?:_[a-z0-9]+)+\b', rest))


def shared(one, other):
    """The names two briefs both write: a file named with its folders and without them is the same file."""
    return sorted({max(a, b, key=len) for a in one for b in other if a == b or a.endswith('/' + b) or b.endswith('/' + a)})


class Queue:
    """All open issues, the queue that orders them, and who waits for whom."""

    def __init__(self, ask=gh, run=git):
        self._ask, self._run = ask, run
        listed, page = [], 1
        while True:
            answer = ask(f'issues?state=open&per_page=100&page={page}')
            listed += answer
            if len(answer) < 100:
                break
            page += 1
        self.issues = {r['number']: Issue(r) for r in listed if 'pull_request' not in r}
        self.pulls = [(r['number'], r['title']) for r in listed if 'pull_request' in r]
        if QUEUE not in self.issues:
            raise NoAnswer(f'#{QUEUE} is not among the open issues')
        self.text = self.issues[QUEUE].body
        self.rows = self._rows()
        self._blockers = None

    def _rows(self):
        """The packages #3542 lists for work, in its order: (number, the line it stands in)."""
        rows, head = [], []
        for line in self.text.split('\n'):
            if not line.startswith('|'):
                head = []
                entry = re.match(r'- \**#(\d+)', line)
                if entry:
                    rows.append((int(entry[1]), line))
                continue
            cells = [c.strip() for c in line.strip().strip('|').split('|')]
            if not head:
                head = [c.lower() for c in cells]
            elif not set(line) <= set('|-: '):
                for name, cell in zip(head, cells):
                    plain = aside(cell)
                    if name == 'package':
                        rows += [(n, line) for n in numbers(plain)[:1]]
                    elif name.startswith('packages'):       # a row of several: what one comes after is no entry of the row
                        rows += [(n, line) for n in numbers(re.sub(r'\bAfter\b[^→·]*', '', plain))]
                    elif name == 'now' or name.startswith('next'):
                        rows += [(n, line) for n in numbers(plain)]
        return rows

    @property
    def blockers(self):
        """The open blockers GitHub knows: {issue: set of issues}."""
        if self._blockers is None:
            waiting = [n for n, i in self.issues.items() if i.open_blockers]
            with ThreadPoolExecutor(8) as pool:
                answers = pool.map(lambda n: self._ask(f'issues/{n}/dependencies/blocked_by?per_page=100'), waiting)
                self._blockers = {n: {b['number'] for b in a if b['state'] == 'open'} for n, a in zip(waiting, answers)}
        return self._blockers

    def waits_for(self, number):
        """Everything `number` waits for, also through others."""
        seen, todo = set(), [number]
        while todo:
            for b in self.blockers.get(todo.pop(), ()):
                if b not in seen:
                    seen.add(b)
                    todo.append(b)
        return seen

    def ready(self):
        """The packages without an open blocker, by milestone and then as #3542 orders them."""
        place = {}
        for at, (number, _) in enumerate(self.rows):
            place.setdefault(number, at)
        free = [i for i in self.issues.values() if i.is_package and not i.open_blockers]
        return sorted(free, key=lambda i: (OFFERED.index(i.milestone), place.get(i.number, len(self.rows)), i.number))

    # what contradicts: one list of lines for each kind

    def blockers_not_set(self):
        """(issue, blocker) for what stands after "After", is open and is no blocker, not even through another issue."""
        return [
            (i.number, first)
            for i in self.issues.values() if 'epic' not in i.labels
            for first in i.after.first
            if first in self.issues and first not in self.waits_for(i.number)
        ]

    def blockers_without_word(self):
        """(issue, blocker) for a blocker neither the brief nor the issue's line in #3542 names."""
        # what a whole milestone waits for is said once, over its table
        for_all = {int(n) for n in re.findall(r'[Hh]eld until #(\d+) is closed', self.text)}
        for_all |= {int(n) for n in re.findall(r'Every other one waits for it.*?^\| *\S+ *\| *\**#(\d+)', self.text, re.S | re.M)}
        found = []
        for n in sorted(self.blockers):
            named = numbers(self.issues[n].body + ''.join(line for row, line in self.rows if row == n))
            whole = {milestone for milestone, _ in self.issues[n].after.whole}
            found += [(n, b) for b in sorted(self.blockers[n] - for_all - set(named))
                      if b in self.issues and self.issues[b].milestone not in whole]
        return found

    def briefs(self):
        found = []
        for i in self.issues.values():
            if not i.is_package or i.milestone not in BRIEFED:
                continue
            fields = {
                'Size': i.size, 'Care': i.care, 'Migration': i.part('Migration'), 'After': i.part('After'),
                'Done when': i.part('Done when', 'Checkpoint'), 'Writes': i.part('Writes'),
            }
            missing = [name for name, value in fields.items() if not value]
            if missing:
                found.append(f'#{i.number} ({i.milestone}) says nothing about: {", ".join(missing)}')
            for label in sorted(i.labels):
                if label.startswith('care: ') and i.care and label != f'care: {i.care}':
                    found.append(f'#{i.number} says Care {i.care} and has the label "{label}"')
        return found

    def order(self):
        named = set(numbers(self.text))
        missing = [f'#{i.number} ({i.milestone}) is open and not in #{QUEUE}: {i.title[:80]}'
                   for i in self.issues.values() if i.milestone and i.number not in named and i.number != QUEUE]
        gone = {n: line for n, line in reversed(self.rows) if n not in self.issues}
        closed = [f'#{n} is closed and still stands in #{QUEUE}: {line[:90]}' for n, line in sorted(gone.items())]
        return missing + closed

    def gone_paths(self):
        for ref in ('origin/master', 'HEAD'):
            try:
                files = {f for f in self._run('ls-tree', '-r', '--name-only', ref) if f}
                break
            except NoAnswer:
                if ref == 'HEAD':
                    raise
        folders = {f[:at] for f in files for at in (m.start() for m in re.finditer('/', f))}
        top = {f.split('/')[0] for f in files}
        return [
            f'#{i.number} reads `{path}`, which is not in the repository'
            for i in self.issues.values()
            for path in unique(paths_in(i.part('Read first') or ''))
            if path.split('/')[0] in top and path not in files and path not in folders
        ]

    def same_files(self):
        names = [(i.number, written(i.part('Writes') or '')) for i in self.ready()]
        return [
            f'#{one} and #{other} can both start now and write {", ".join(both[:6])}'
            for at, (one, mine) in enumerate(names)
            for other, theirs in names[at + 1:]
            for both in [shared(mine, theirs)]
            if both
        ]

    def to_read(self):
        """What only a person can settle: it changes nothing and counts as no contradiction."""
        found = []
        for i in self.issues.values():
            waits = self.waits_for(i.number)
            if i.number != QUEUE and 'epic' not in i.labels:
                # a run or an epic it names is no package somebody builds first, nor is one that comes later
                named = [n for n in numbers('\n'.join(i.points[1])) if n in self.issues and self.issues[n].is_package
                         and n != i.number and n not in waits and i.number not in self.waits_for(n)]
                if named:
                    found.append(f'#{i.number} names {said(named)} in a point that is not ticked, and does not wait for it')
            for milestone, but in i.after.whole:
                if any(milestone == m for w in waits if w in self.issues for m, _ in self.issues[w].after.whole):
                    continue        # said once, where the milestone ends
                loose = [n for n, o in self.issues.items()
                         if o.milestone == milestone and o.is_package and n != i.number and n not in waits and n not in but]
                if loose:
                    found.append(f'#{i.number} comes after every other package of {milestone}, and does not wait for {said(sorted(loose))}')
        return found

    def links_to_add(self):
        """What --fix sets: ((issue, blocker), ...) and why the others are left alone."""
        add, refused = [], []
        for n, b in self.blockers_not_set():
            if b == n:
                refused.append(f'#{n} names itself after "After"')
            elif n in self.waits_for(b):
                refused.append(f'#{n} says after #{b}, and #{b} already waits for #{n}: one of the two is wrong')
            elif b not in self.waits_for(n):        # an addition before this one may have led there
                add.append((n, b))
                self.blockers.setdefault(n, set()).add(b)
        return add, refused

    def in_work(self):
        """Who has begun what: {issue: where}."""
        found = {}
        refs = self._run('ls-remote', 'origin', 'refs/wip/*', 'refs/ready/*')
        for name in (r.split('\t')[-1] for r in refs if r):
            for n in re.findall(r'(?<!\d)(\d{4,6})(?!\d)', name):
                found.setdefault(int(n), name)
        for pull, title in self.pulls:
            for n in numbers(title):
                found[n] = f'pull request {pull}'
        return found


def said(numbers_):
    return ', '.join(f'#{n}' for n in numbers_[:8]) + (f' and {len(numbers_) - 8} more' if len(numbers_) > 8 else '')


def print_next(queue, every):
    work, lines = queue.in_work(), []
    for i in queue.ready():
        ticked, left = i.points
        notes = [f'in work: {work[i.number]}'] if i.number in work else []
        # what #3542 says beside the number: code that is on master and waits only for a trial on a real server or phone
        notes += unique(re.findall(r'#%d \((open[^()]*)\)' % i.number, queue.text))[:1]
        if ticked:
            notes.append(f'begun, left: {left[0][:60]}' if left else 'every point is ticked')
        note = f'  [{"; ".join(notes)}]' if notes else ''
        lines.append(f'{i.milestone:<5}#{i.number}  {i.size or "?"} {i.care or "?":<11}{i.title[:88]}{note}')
    if len(lines) > LINES and not every:
        lines = lines[:LINES - 1] + [f'... and {len(lines) - LINES + 1} more: issue_queue.py --next --all']
    print('\n'.join(lines) or 'nothing can start: every open package waits for another one')


def print_why(queue, number):
    if number not in queue.issues:
        raise SystemExit(f'#{number} is not open')
    lines, seen = [], set()

    def walk(n, depth):
        for b in sorted(queue.blockers.get(n, ())):
            i = queue.issues.get(b)
            lines.append(f'{"  " * depth}#{n} waits for #{b}{f" ({i.milestone}) {i.title[:80]}" if i else ""}')
            if b not in seen:
                seen.add(b)
                walk(b, depth + 1)

    walk(number, 0)
    print('\n'.join(lines) or f'#{number} waits for nothing')


def print_findings(queue):
    kinds = (
        ('stands after "After" and is no blocker on GitHub (--fix sets it)', [f'#{n} waits for #{b}' for n, b in queue.blockers_not_set()]),
        ('a blocker on GitHub that the brief does not name', [f'#{n} is blocked by #{b}' for n, b in queue.blockers_without_word()]),
        ('a brief with a gap', queue.briefs()),
        (f'#{QUEUE} and the open issues', queue.order()),
        ('a path under "Read first"', queue.gone_paths()),
        ('two packages that write the same', queue.same_files()),
    )
    for name, lines in kinds:
        if lines:
            print(f'== {name}: {len(lines)}', *lines, sep='\n')
    read = queue.to_read()
    if read:
        print(f'== to be read by a person, no contradiction: {len(read)}', *read, sep='\n')
    found = sum(len(lines) for _, lines in kinds)
    print(f'{len(queue.issues)} open issues, {found} contradictions')
    return 1 if found else 0


def fix(queue, ask=gh):
    add, refused = queue.links_to_add()
    print(*refused, *(f'to set: #{n} waits for #{b}' for n, b in add), sep='\n')
    for n, b in add:
        ask(f'issues/{n}/dependencies/blocked_by', '-X', 'POST', '-F', f'issue_id={queue.issues[b].id}')
    print(f'{len(add)} set, {len(refused)} left for a person')
    return 1 if refused else 0


def main(args):
    known = {'--next', '--all', '--fix', '--why'}
    options, names = {a for a in args if a.startswith('--')}, [a for a in args if not a.startswith('--')]
    if options - known or len(names) != ('--why' in options) or any(not re.fullmatch(r'#?\d+', n) for n in names):
        print(__doc__, file=sys.stderr)
        return 2
    try:
        queue = Queue()
        if '--next' in options:
            print_next(queue, '--all' in options)
        elif '--why' in options:
            print_why(queue, int(names[0].lstrip('#')))
        elif '--fix' in options:
            return fix(queue)
        else:
            return print_findings(queue)
    except NoAnswer as e:
        print(f'issue_queue: no answer for {e}', file=sys.stderr)
        return 2
    return 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))

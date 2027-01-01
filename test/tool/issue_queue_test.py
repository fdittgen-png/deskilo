# SPDX-License-Identifier: AGPL-3.0-or-later
"""The queue tool (#5843) against answers as GitHub gave them on 31 Dec 2026, cut to what it reads. Nothing here asks the
network: an answer that is not recorded fails the test."""
import contextlib
import importlib.util
import io
import sys
import unittest
from pathlib import Path

TOOL = Path(__file__).resolve().parents[2] / 'tool/factory/lane/issue_queue.py'
sys.dont_write_bytecode = True
_spec = importlib.util.spec_from_file_location('issue_queue', TOOL)
iq = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(iq)

FILES = ['.github/workflows/quality.yml', 'lib/app/shell.dart', 'lib/app/page_frame.dart', 'tool/factory/README.md', '']


def brief(after='nothing', size='S', care='standard', writes='`one.dart`', read='`lib/app/shell.dart`', points='- [ ] The test.'):
    """A whole brief in the form of the queue, with the line endings GitHub's editor leaves."""
    return (
        f'**Size** {size} · **Care** {care} · **Migration** none · **After** {after} · **Carries** nothing\n\n'
        f'## Outcome\nIt works.\n\n## Read first\n- {read}\n\n## Done when\n{points}\n\n## Writes\n{writes}\n\n---\nfooter #1\n'
    ).replace('\n', '\r\n')


class Hub:
    """GitHub and git, answering from what the test wrote down."""

    def __init__(self):
        self.raw, self.blocked, self.sent, self.asked, self.refs, self.files = {}, {}, [], [], [''], FILES
        self.queue = ''

    def issue(self, number, milestone='v3', body=None, labels=('care: standard',), blocked_by=(), title=None):
        self.raw[number] = {
            'id': 5_000_000_000 + number, 'number': number, 'title': title or f'fix(app): number {number}',
            'milestone': {'title': milestone} if milestone else None, 'labels': [{'name': n} for n in labels],
            'body': brief() if body is None else body,
        }
        self.blocked[number] = tuple(blocked_by)
        return self

    def pull(self, number, title):
        self.raw[number] = {'id': number, 'number': number, 'title': title, 'milestone': None, 'labels': [], 'body': '', 'pull_request': {}}
        self.blocked[number] = ()
        return self

    def ask(self, path, *more):
        self.asked.append(path)
        if '-X' in more:
            number, by = int(path.split('/')[1]), int(more[-1].split('=')[1]) - 5_000_000_000
            self.sent.append((number, by))
            self.blocked[number] += (by,)
            return {}
        if path.startswith('issues?'):
            page = int(path.rsplit('=', 1)[1])
            listed = [
                {**r, 'issue_dependencies_summary': {'blocked_by': sum(b in self.raw for b in self.blocked[n]),
                                                     'total_blocked_by': len(self.blocked[n]), 'blocking': 0, 'total_blocking': 0}}
                for n, r in self.raw.items()
            ] + [{'id': 1, 'number': iq.QUEUE, 'title': 'queue', 'milestone': {'title': 'v3'}, 'labels': [{'name': 'epic'}],
                  'body': self.queue.replace('\n', '\r\n')}]
            return listed[(page - 1) * 100:page * 100]
        if path.endswith('/dependencies/blocked_by?per_page=100'):
            return [{'number': b, 'state': 'open' if b in self.raw else 'closed'} for b in self.blocked[int(path.split('/')[1])]]
        raise AssertionError(f'not recorded: {path}')

    def run(self, *args):
        if args[0] == 'ls-tree':
            return self.files
        if args[0] == 'ls-remote':
            return self.refs
        raise AssertionError(f'not recorded: git {args}')

    def table(self, *numbers, milestone='v3'):
        """#3542 with one table of packages."""
        rows = ''.join(f'| {at} | **#{n} something** | S | standard |  |\n' for at, n in enumerate(numbers, 1))
        self.queue += f'## Milestone {milestone}\n\n| # | Package | Size | Care | After |\n|---|---|---|---|---|\n{rows}\n'
        return self

    def read(self):
        return iq.Queue(ask=self.ask, run=self.run)


def printed(call, *args):
    out = io.StringIO()
    with contextlib.redirect_stdout(out):
        code = call(*args)
    return code, out.getvalue()


class After(unittest.TestCase):
    """The ways the briefs say what comes first, as they stood on 31 Dec 2026."""

    def first(self, text):
        return iq.After(text).first

    def test_plain(self):
        self.assertEqual(self.first('nothing'), [])
        self.assertEqual(self.first('#5444, #5349 and #5442'), [5444, 5349, 5442])
        self.assertEqual(self.first('#5753, by the rule of 29 Dec'), [5753])

    def test_an_aside_is_no_order_and_a_number_alone_in_brackets_is(self):
        self.assertEqual(self.first('#5540, which gives the pages of Me their look (#5545 is on master, migration 1375)'), [5540])
        self.assertEqual(self.first("the till's sales are in the books (#5611), and #5707 (both write `vat_return_parts`)"), [5611, 5707])

    def test_what_comes_later_or_only_not_together_is_no_order(self):
        self.assertEqual(self.first('#5668 (its first branch gives the variant), #5763 (both write a bill); before #5684'), [5668, 5763])
        self.assertEqual(self.first('nothing; not at the same time as #5827, which writes the same exports'), [])
        self.assertEqual(self.first('nothing; the rule for "Invoiced" comes from #5825'), [5825])

    def test_a_whole_milestone(self):
        every = iq.After('#5509, #5569, and every other package of v4 but #5871 and #5872, which come after the release #5842')
        self.assertEqual((every.first, every.whole), ([5509, 5569], [('v4', [5871, 5872, 5842])]))
        self.assertEqual(iq.After('every other package of v5, because it goes through all pages').whole, [('v5', [])])
        self.assertEqual(iq.After('v4; no other branch with a migration is open meanwhile').whole, [('v4', [])])


class Contradictions(unittest.TestCase):
    def setUp(self):
        self.hub = Hub().issue(100).issue(200, body=brief(after='#100', writes='`two.dart`'), blocked_by=[100]).table(100, 200)

    def kinds(self, queue):
        return {
            'blocker': queue.blockers_not_set(), 'word': queue.blockers_without_word(), 'brief': queue.briefs(), 'order': queue.order(),
            'path': queue.gone_paths(), 'same': queue.same_files(), 'read': queue.to_read(),
        }

    def only(self, kind):
        """What is found, which is of this kind alone."""
        found = {k: v for k, v in self.kinds(self.hub.read()).items() if v}
        self.assertEqual(list(found), [kind], found)
        return found[kind]

    def test_a_clean_queue_finds_nothing(self):
        code, said = printed(iq.print_findings, self.hub.read())
        self.assertEqual((code, said), (0, '3 open issues, 0 contradictions\n'))

    def test_after_an_open_issue_that_is_no_blocker(self):
        self.hub.issue(300, body=brief(after='#100', writes='`three.dart`')).table(300)
        self.assertEqual(self.only('blocker'), [(300, 100)])

    def test_waiting_through_another_issue_is_enough(self):
        self.hub.issue(300, body=brief(after='#100 and #200', writes='`three.dart`'), blocked_by=[200]).table(300)
        self.assertEqual(self.hub.read().blockers_not_set(), [])

    def test_after_a_closed_issue_waits_for_nothing(self):
        self.hub.issue(300, body=brief(after='#409', writes='`three.dart`')).table(300)
        self.assertEqual(self.hub.read().blockers_not_set(), [])

    def test_a_blocker_that_neither_the_brief_nor_the_queue_names(self):
        self.hub.issue(300, body=brief(writes='`three.dart`'), blocked_by=[100]).table(300)
        self.assertEqual(self.only('word'), [(300, 100)])

    def test_what_holds_a_whole_milestone_is_said_once(self):
        self.hub.issue(300, 'v4', brief(writes='`three.dart`'), blocked_by=[100]).table(300, milestone='v4')
        self.hub.queue += '**Held until #100 is closed**, but for some.\n'
        self.assertEqual(self.hub.read().blockers_without_word(), [])

    def test_a_brief_with_a_gap_and_a_label_that_says_otherwise(self):
        self.hub.issue(300, body='**Size** M · **Care** careful\n\n## Writes\n`three.dart`').table(300)
        self.assertEqual(self.only('brief'), ['#300 (v3) says nothing about: Migration, After, Done when',
                                              '#300 says Care careful and has the label "care: standard"'])

    def test_a_short_brief_on_lines_and_a_checkpoint_are_whole(self):
        self.hub.issue(300, body='**Size** S · **Care** standard · **Migration** none · **After** nothing\n\n**Writes** `three.dart`.\n\n'
                                '## Checkpoint\n- [ ] One night is green.').table(300)
        self.assertEqual(self.hub.read().briefs(), [])

    def test_a_run_by_the_operator_needs_no_brief(self):
        self.hub.issue(300, 'Runs', 'Do it.', labels=['operator'])
        self.hub.queue += '- #300 one real month\n'
        self.assertEqual(self.hub.read().briefs(), [])

    def test_open_and_not_in_the_queue_closed_and_still_there(self):
        self.hub.issue(300, body=brief(writes='`three.dart`'), title='fix(app): forgotten').table(409)
        self.assertEqual(self.only('order'), ['#300 (v3) is open and not in #3542: fix(app): forgotten',
                                              '#409 is closed and still stands in #3542: | 1 | **#409 something** | S | standard |  |'])

    def test_a_closed_assignment_of_a_lane_is_named_and_history_is_not(self):
        self.hub.queue += ('| Lane | Now | Next, in this order |\n|---|---|---|\n| Dev2 (#407 is done) | #5817 part 2, #100 | #200 (after #408) |\n\n'
                           'What followed from #406 is on master.\n\n| Row | Packages, in order |\n|---|---|\n| 1 | #100 → #200. After #405 and #404 |\n')
        self.assertEqual([line[:9] for line in self.only('order')], ['#5817 is '])

    def test_a_path_that_is_not_there(self):
        read = '`lib/app/shell.dart:12`, `lib/app`, `lib/app/{shell,page_frame}.dart`, `lib/app/gone.dart`, `lib/app/made.dart` (new), `shell/x.dart`'
        self.hub.issue(300, body=brief(read=read, writes='`three.dart`')).table(300)
        self.assertEqual(self.only('path'), ['#300 reads `lib/app/gone.dart`, which is not in the repository'])

    def test_two_that_can_start_write_the_same(self):
        self.hub.issue(300, body=brief(writes='`lib/app/one.dart`, `stock_apply_lines` once')).table(300)
        self.assertEqual(self.only('same'), ['#100 and #300 can both start now and write lib/app/one.dart'])

    def test_one_that_waits_may_write_the_same(self):
        self.hub.issue(300, body=brief(after='#100'), blocked_by=[100]).table(300)
        self.assertEqual(self.hub.read().same_files(), [])

    def test_a_point_that_names_an_open_package_is_read_by_a_person(self):
        # #5753 asks for #5844 and #5845 in its list; a run it names is evidence and no package
        self.hub.issue(300, 'Runs', '## Done when\n- [ ] #100 and #310 are through\n- [x] #200', labels=['operator'])
        self.hub.issue(310, 'Runs', 'x', labels=['operator'])
        self.hub.queue += '- #300 one real month\n- #310 a run\n'
        self.assertEqual(self.only('read'), ['#300 names #100 in a point that is not ticked, and does not wait for it'])

    def test_every_other_package_means_the_late_ones_too(self):
        self.hub.issue(300, 'v3', brief(after='every other package of v3', writes='`three.dart`'), blocked_by=[200]).table(300)
        self.assertEqual(self.hub.read().to_read(), [])
        self.hub.issue(400, body=brief(writes='`four.dart`')).table(400)
        self.assertEqual(self.only('read'), ['#300 comes after every other package of v3, and does not wait for #400'])


class Fix(unittest.TestCase):
    def test_sets_what_is_missing_once(self):
        hub = Hub().issue(100).issue(200, body=brief(after='#100')).issue(300, body=brief(after='#200, #100')).table(100, 200, 300)
        code, said = printed(iq.fix, hub.read(), hub.ask)
        # #300 waits for #100 through #200 by then
        self.assertEqual((code, hub.sent), (0, [(200, 100), (300, 200)]), said)
        self.assertLess(said.index('to set: #300 waits for #200'), said.index('2 set'))
        code, said = printed(iq.fix, hub.read(), hub.ask)
        self.assertEqual((code, len(hub.sent), said.strip()), (0, 2, '0 set, 0 left for a person'))

    def test_never_a_circle_nor_an_issue_after_itself(self):
        hub = Hub().issue(100, body=brief(after='#200')).issue(200, body=brief(after='#100'), blocked_by=[100]).issue(300, body=brief(after='#300'))
        code, said = printed(iq.fix, hub.read(), hub.ask)
        self.assertEqual((code, hub.sent), (1, []))
        self.assertIn('#100 says after #200, and #200 already waits for #100: one of the two is wrong', said)
        self.assertIn('#300 names itself', said)


class Next(unittest.TestCase):
    def test_what_can_start_by_milestone_and_in_the_order_of_the_queue(self):
        hub = Hub().issue(100).issue(200).issue(300, 'v2.5').issue(400, blocked_by=[100]).issue(500, blocked_by=[409])
        hub.issue(600, 'Held').issue(700, labels=['operator']).issue(800, 'Runs').table(500, 200, 100, 400).table(300, milestone='v2.5')
        _, said = printed(iq.print_next, hub.read(), False)
        self.assertEqual([line.split()[1] for line in said.splitlines()], ['#500', '#200', '#100', '#300'])
        self.assertIn('v3   #500  S standard   fix(app): number 50', said)

    def test_who_has_begun_it_and_what_waits_only_for_a_trial(self):
        # #5694 and #5723 were on master on 31 Dec and waited for a real telephone and two real servers
        hub = Hub().issue(5694, body=brief(points='- [x] The code.\n- [ ] Once on a real telephone.')).issue(5826).issue(5851)
        hub.pull(5890, 'fix(realtime): read again (#5851)').table(5694, 5826, 5851)
        hub.refs = ['abc\trefs/wip/fix/5826-begun-classes', '']
        hub.queue += 'The board: #5694 (open: tried once on a real telephone), #5826.\n'
        _, said = printed(iq.print_next, hub.read(), False)
        one, two, three = said.splitlines()
        self.assertIn('[open: tried once on a real telephone; begun, left: Once on a real telephone.]', one)
        self.assertIn('[in work: refs/wip/fix/5826-begun-classes]', two)
        self.assertIn('[in work: pull request 5890]', three)

    def test_twenty_lines_at_most(self):
        hub = Hub()
        for n in range(1000, 1130):
            hub.issue(n)
        _, said = printed(iq.print_next, hub.read(), False)
        self.assertEqual((len(said.splitlines()), said.splitlines()[-1]), (20, '... and 111 more: issue_queue.py --next --all'))
        self.assertEqual(len(printed(iq.print_next, hub.read(), True)[1].splitlines()), 130)
        # what can start is in the list of issues already: nothing is asked of each one
        self.assertEqual({p.split('?')[0] for p in hub.asked}, {'issues'})

    def test_why_names_the_way_to_the_first_one(self):
        # #5795 shares a file with #5798, which waits for #5753, though its own row is not held
        hub = Hub().issue(5753, 'Runs').issue(5798, 'v4', blocked_by=[5753]).issue(5795, 'v4', blocked_by=[5798])
        _, said = printed(iq.print_why, hub.read(), 5795)
        self.assertEqual([line.split(' (')[0] for line in said.splitlines()], ['#5795 waits for #5798', '  #5798 waits for #5753'])
        self.assertEqual(printed(iq.print_why, hub.read(), 5753)[1].strip(), '#5753 waits for nothing')


class NoAnswer(unittest.TestCase):
    def test_is_said_and_is_no_clean_queue(self):
        def silent(*_):
            raise iq.NoAnswer('issues: connection refused')

        with self.assertRaises(iq.NoAnswer):
            iq.Queue(ask=silent)
        with self.assertRaises(iq.NoAnswer):
            hub = Hub().issue(100)
            iq.Queue(ask=lambda path, *more: [r for r in hub.ask(path, *more) if r['number'] != iq.QUEUE])

    def test_a_wrong_call_asks_nothing(self):
        with contextlib.redirect_stderr(io.StringIO()) as said:
            self.assertEqual(iq.main(['--fix', '--force']), 2)
            self.assertEqual(iq.main(['--why']), 2)
            self.assertEqual(iq.main(['5795']), 2)
        self.assertIn('issue_queue.py --next', said.getvalue())


if __name__ == '__main__':
    unittest.main()

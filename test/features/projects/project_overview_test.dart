// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page that says where a project stands, on a phone and at the desk, in English and in German: its three parts and
// their addresses, every figure the server answers, what is left out without the right to purchases, a part that could
// not be read, and that the figures follow every write, also the removal confirmEntryRemoval asks about.
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart'
    show memberNamesProvider, workspaceMembersProvider;
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../ux/experience_guards.dart';
import 'projects_fixture.dart';

const _page = '/money/projects/p-1';

/// Tall, so that a whole part is built at once.
const _sizes = {'phone': Size(390, 2600), 'desk': Size(1440, 2600)};
final _clock = FixedClock(DateTime.utc(2026, 12, 25, 10));

/// Everything a server may say.
const ProjectRow _whole = {
  'hours_planned': 40,
  'minutes_posted': 1500,
  'sales_budget': 1200000,
  'budget_state': 'within',
  'sales': {'planned': 51000, 'ready': 128000, 'in_review': 46000, 'invoiced': 21000, 'paid': 7000},
  'on_void_invoice': 1,
  'unpaid': 25200,
  'next': {'id': 'e-1', 'label': 'Review', 'day': '2026-12-26', 'at_time': '2026-12-26T08:00:00+00:00', 'minutes': 60},
  'cost_budget': 100000,
  'cost': 84000,
  'costs_with_vat': 0,
  'margin': 118000,
  'cost_state': 'within',
};

/// The sales draft the project's work was put into, as the server answers it.
const ProjectRow _draft = {
  ...{'draft_id': 'd-1', 'revision': 1, 'customer': 'c-1', 'day': '2026-12-25', 'due': '2027-01-24'},
  ...{'reference': '', 'order': '', 'lines': <Object?>[]},
};

/// [_whole] with [change]; a key changed to null is left out.
ProjectRow _answer([ProjectRow change = const {}]) => {..._whole, ...change}..removeWhere((_, v) => v == null);

/// The text of every widget that says some, every space a plain one.
List<String> _said(WidgetTester tester) => [
  for (final t in tester.widgetList<Text>(find.byType(Text)))
    (t.data ?? t.textSpan?.toPlainText() ?? '').replaceAll(RegExp(r'\s'), ' '),
];

/// Expects that the page says each of [words].
void _says(WidgetTester tester, List<String> words) {
  final said = _said(tester);
  for (final w in words) {
    expect(said, contains(w));
  }
}

/// Expects that nothing the page says holds one of [words].
void _never(WidgetTester tester, List<String> words) {
  final said = _said(tester).join('\n');
  for (final w in words) {
    expect(said, isNot(contains(w)));
  }
}

/// A door on one project, [of] changing it, with one open time and [answer] for its figures.
FakeProjectDoor _door({List<ProjectRow>? entries, ProjectRow? answer, ProjectRow of = const {}}) => FakeProjectDoor(
  projects: [
    {...project(), ...of},
  ],
  entries: entries ?? [entry('t-1', 'Time')],
)..answers['overview'] = answer ?? _answer();

/// Opens the project at [at] on a window of [size].
Future<void> _open(
  WidgetTester tester,
  FakeProjectDoor door, {
  String at = _page,
  String size = 'phone',
  String lang = 'en',
}) async {
  if (lang != 'en') await tester.runAsync(() => loadAppLocalizations(Locale(lang)));
  await pumpProjects(tester, door, at: at, size: _sizes[size]!, clock: _clock, locale: Locale(lang));
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Presses the control with [key].
Future<void> _press(WidgetTester tester, String key) async {
  await tester.tap(_key(key));
  await settle(tester);
}

/// The address shown.
String _address(WidgetTester tester) => GoRouter.of(tester.element(_key('project-tabs'))).state.uri.toString();

/// Opens the tab called [name].
Future<void> _tab(WidgetTester tester, String name) async {
  await tester.tap(find.descendant(of: _key('project-tabs'), matching: find.text(name)));
  await settle(tester);
}

void main() {
  for (final size in _sizes.keys) {
    testWidgets('on a $size, every figure and every sale is said in English', (tester) async {
      await _open(tester, _door(), size: size);
      _says(tester, [
        'Atelier Lumi · Design',
        'Runs, open end',
        'Next: Review, Dec 26, 2026, 09:00, 1 h',
        ...['25 h', 'of 40 h planned'],
        ...['Budget', '€2,020.00', 'of €12,000.00, within the budget'],
        ...['To invoice', '€1,280.00'],
        ...['Unpaid', '€252.00', 'incl. VAT'],
        ...['Margin', '€1,180.00', 'cost €840.00 of €1,000.00, within'],
        '1 entry is on an invoice that was voided or credited in full',
        'Amounts before VAT',
        ...['Planned for later', '€510.00'],
        ...['On a draft', '€460.00'],
        ...['Invoiced, not paid', '€210.00'],
        ...['Paid', '€70.00'],
        ...['Cost so far', '€840.00'],
        'All work',
      ]);
      _never(tester, ['%']);
      expect(_key('project-invoice'), findsOneWidget);
      expect(_key('project-add-time'), findsOneWidget);
      expect(_key('project-edit'), findsOneWidget);
    });

    testWidgets('on a $size, every figure and every sale is said in German', (tester) async {
      await _open(tester, _door(), size: size, lang: 'de');
      _says(tester, [
        'Läuft, offenes Ende',
        'Als Nächstes: Review, 26. Dez. 2026, 09:00, 1 h',
        ...['25 h', 'von 40 h geplant'],
        ...['2.020,00 €', 'von 12.000,00 €, im Budget'],
        ...['Zu berechnen', '1.280,00 €'],
        ...['Unbezahlt', 'inkl. MwSt.'],
        ...['Marge', 'Kosten 840,00 € von 1.000,00 €, im Rahmen'],
        ...['Für später geplant', 'Auf einem Entwurf', 'Berechnet, nicht bezahlt', 'Bezahlt', 'Kosten bisher'],
        'Alle Arbeiten',
        ...['Übersicht', 'Arbeit', 'Team'],
      ]);
    });

    testWidgets('on a $size, the open part stands in the address, chosen by hand', (tester) async {
      final door = _door();
      await _open(tester, door, size: size);
      expect(_address(tester), _page);
      expect(_key('project-entry-t-1'), findsNothing);

      await _tab(tester, 'Work');
      expect(_address(tester), '$_page?part=work');
      expect(_key('project-entry-t-1'), findsOneWidget);
      expect(_key('project-figures'), findsNothing);

      await _press(tester, 'project-entry-remove-t-1');
      await _press(tester, 'project-remove-confirm');
      expect(door.callsOf('remove'), hasLength(1));
      expect(_address(tester), '$_page?part=work', reason: 'it stays when the page is read again');
      expect(_key('project-entry-t-1'), findsOneWidget);

      await _tab(tester, 'Team');
      expect(_address(tester), '$_page?part=team');
      expect(_key('project-team-add'), findsOneWidget);

      await _tab(tester, 'Overview');
      expect(_address(tester), _page, reason: 'the overview needs no word');
      expect(_key('project-figures'), findsOneWidget);
    });

    testWidgets('on a $size, an address opens its part', (tester) async {
      await _open(tester, _door(), at: '$_page?part=work', size: size);
      expect(_key('project-entry-t-1'), findsOneWidget);
      GoRouter.of(tester.element(_key('project-tabs'))).go('$_page?part=team');
      await settle(tester);
      expect(_key('project-team-add'), findsOneWidget);
      expect(_key('project-entry-t-1'), findsNothing);
      GoRouter.of(tester.element(_key('project-tabs'))).go('$_page?part=nonsense');
      await settle(tester);
      expect(_key('project-figures'), findsOneWidget, reason: 'an unknown part is the overview');
    });

    testWidgets('on a $size, figures that cannot be read say so, never a zero, and are there on the second try', (
      tester,
    ) async {
      final door = _door()..refused.add('overview');
      await _open(tester, door, size: size);
      expect(_key('project-figures-retry'), findsOneWidget);
      expect(_key('project-figures'), findsNothing);
      _never(tester, ['€0', '0 h', 'Unpaid', 'Margin']);
      _says(tester, ['Atelier Lumi · Design', 'Runs, open end', 'Time · Design']);
      door.refused.clear();
      await _press(tester, 'project-figures-retry');
      expect(_key('project-figures-retry'), findsNothing);
      _says(tester, ['25 h', '€252.00']);
    });

    testWidgets('on a $size, a book that cannot be read says so beside the figures', (tester) async {
      final door = _door()..refused.add('entries');
      await _open(tester, door, size: size);
      expect(_key('projects-retry'), findsWidgets);
      _says(tester, ['25 h', '€252.00']);
      expect(_key('project-timeline'), findsNothing);
      door.refused.clear();
      await tester.tap(_key('projects-retry').last);
      await settle(tester);
      expect(_key('projects-retry'), findsNothing);
      _says(tester, ['Atelier Lumi · Design']);
      expect(_key('project-timeline'), findsOneWidget);
    });

    testWidgets('on a $size, without the right to purchases neither cost nor margin is named', (tester) async {
      const none = {'cost': null, 'cost_budget': null, 'costs_with_vat': null, 'margin': null, 'cost_state': null};
      await _open(tester, _door(answer: _answer(none)), size: size);
      expect(_key('project-figures'), findsOneWidget);
      _never(tester, ['Cost', 'cost', 'Margin', 'Not known']);
    });

    testWidgets('on a $size, the customer, the lead and the partners are the team', (tester) async {
      final door = _door(
        entries: [
          entry('t-1', 'Time'),
          entry('pa-1', 'Partner', label: 'Illustrator', supplier: 's-1', sell: null),
        ],
      );
      await _open(tester, door, at: '$_page?part=team', size: size);
      _says(tester, ['Customer', 'Atelier Lumi', 'Lead', 'Nobody', 'Studio Nord', 'Illustrator']);
      expect(_key('project-entry-remove-pa-1'), findsOneWidget);
      expect(_key('project-entry-t-1'), findsNothing);
      await _tab(tester, 'Work');
      expect(_key('project-entry-pa-1'), findsNothing, reason: 'a partner is no work');
      expect(_key('project-entry-t-1'), findsOneWidget);
      for (final kind in ['time', 'sale', 'purchase', 'partner', 'event']) {
        expect(_key('project-add-$kind'), findsOneWidget);
      }
      await _tab(tester, 'Team');
      await _press(tester, 'project-team-add');
      expect(_key('project-field-supplier'), findsOneWidget, reason: 'the editor of the chip');
    });
  }

  testWidgets('names that cannot be read say so and offer their own retry', (tester) async {
    var fail = true;
    final partner = entry('pa-1', 'Partner', label: 'Illustrator', supplier: 's-1', sell: null);
    await pumpProjects(
      tester,
      _door(entries: [partner]),
      at: '$_page?part=team',
      clock: _clock,
      suppliers: () async => fail ? throw StateError('no answer') : const [supplier],
    );
    _never(tester, ['Studio Nord']);
    _says(tester, ['Atelier Lumi', 'Illustrator', 'Some names could not be loaded.']);
    fail = false;
    await _press(tester, 'project-names-retry');
    expect(_key('project-names-retry'), findsNothing);
    _says(tester, ['Studio Nord']);
  });

  testWidgets('without limits the figures say that there are none', (tester) async {
    const none = {
      ...{'hours_planned': null, 'sales_budget': null, 'budget_state': null, 'cost_budget': null, 'cost_state': null},
      ...{'next': null, 'on_void_invoice': null},
    };
    await _open(tester, _door(answer: _answer(none)));
    _says(tester, ['no planned hours', 'no budget', 'cost €840.00']);
    _never(tester, ['Next:', 'voided']);
  });

  testWidgets('over a budget is said in words', (tester) async {
    await _open(tester, _door(answer: _answer({'budget_state': 'over', 'cost_state': 'over'})));
    _says(tester, ['of €12,000.00, over the budget', 'cost €840.00 of €1,000.00, over']);
  });

  testWidgets('a cost typed with VAT leaves the margin not known', (tester) async {
    await _open(tester, _door(answer: _answer({'costs_with_vat': 1, 'margin': null})));
    _says(tester, ['Margin', 'Not known', '1 cost includes VAT', 'Cost so far']);
    _never(tester, ['€1,180.00']);
  });

  for (final (words, starts, ends) in [
    ('Starts on Feb 3, 2027', '2027-02-03', null),
    ('Runs until Feb 23, 2027', '2026-11-01', '2027-02-23'),
    ('Runs until Dec 25, 2026', '2026-11-01', '2026-12-25'),
    ('Ended on Jun 30, 2026', '2026-01-01', '2026-06-30'),
  ]) {
    testWidgets('a project from $starts to $ends: $words', (tester) async {
      await _open(tester, _door(of: {'starts': starts, 'ends': ends}));
      _says(tester, [words]);
    });
  }

  testWidgets('the timeline holds three entries to come, today, and five up to today, the newest first', (
    tester,
  ) async {
    final entries = [
      for (final day in [20, 21, 22, 23, 24, 25, 26, 27, 28, 29])
        {...entry('t-$day', 'Time', label: 'Day $day'), 'day': '2026-12-$day'},
      entry('pa-1', 'Partner', label: 'Illustrator', supplier: 's-1'),
    ];
    await _open(tester, _door(entries: entries));
    final lines = tester.widgetList<Text>(find.descendant(of: _key('project-timeline'), matching: find.byType(Text)));
    final shown = [
      for (final t in lines)
        if (t.data!.startsWith('Time · ') || t.data == 'Today') t.data!.replaceFirst('Time · Day ', ''),
    ];
    expect(shown, ['28', '27', '26', 'Today', '25', '24', '23', '22', '21']);
    _says(tester, ['Dec 25, 2026 · 1 h 30 min × €80.00 = €120.00']);
    await _press(tester, 'project-all-work');
    expect(_address(tester), '$_page?part=work');
    expect(_key('project-entry-t-29'), findsOneWidget);
  });

  for (final part in ['', '?part=work', '?part=team']) {
    testWidgets('Tab and the arrows reach everything once at the desk: page$part', (tester) async {
      await _open(tester, _door(), at: '$_page$part', size: 'desk');
      expect(await keyboardProblems(tester), isEmpty);
    });
  }

  testWidgets('the figures are read again when the person comes back from an invoice opened here', (tester) async {
    final door = _door(entries: [entry('t-1', 'Time', invoice: 'inv-1')]);
    await _open(tester, door);
    await _tab(tester, 'Work');
    door.answers['draft'] = {'id': 'inv-1', 'issued': 'inv-1'};
    await _press(tester, 'project-entry-invoice-t-1');
    expect(find.text('invoice-inv-1'), findsOneWidget);
    // paid meanwhile, by nobody this app hears of
    door.answers['overview'] = _answer({'unpaid': 100});
    GoRouter.of(tester.element(find.text('invoice-inv-1'))).pop();
    await settle(tester);
    await _tab(tester, 'Overview');
    _says(tester, ['€1.00']);
  });

  for (final (from, part, button, op) in [
    ('the button of the overview', '', 'project-invoice', 'invoice'),
    ('its entry', '?part=work', 'project-entry-invoice-t-1', 'draft'),
  ]) {
    testWidgets('the figures are read again when the person comes back from the draft opened by $from', (tester) async {
      final door = _door(entries: [entry('t-1', 'Time', invoice: op == 'draft' ? 'd-1' : null)])..answers[op] = _draft;
      await _open(tester, door, at: '$_page$part');
      await _press(tester, button);
      expect(find.byType(StandaloneInvoiceScreen), findsOneWidget);
      // issued and paid in part meanwhile
      door.answers['overview'] = _answer({'unpaid': 100});
      Navigator.of(tester.element(find.byType(StandaloneInvoiceScreen))).pop();
      await settle(tester);
      expect(find.byType(StandaloneInvoiceScreen), findsNothing);
      if (part.isNotEmpty) await _tab(tester, 'Overview');
      _says(tester, ['€1.00']);
      _never(tester, ['€252.00']);
    });
  }

  testWidgets('who leads the project is said; names that cannot be read leave the line out and say so', (tester) async {
    var fail = true;
    await pumpProjects(
      tester,
      _door(of: {'lead': 'm-1'}),
      at: _page,
      size: _sizes['phone']!,
      clock: _clock,
      more: [
        memberNamesProvider.overrideWith((ref) async => fail ? throw StateError('no answer') : const {'m-1': 'Mia'}),
      ],
    );
    _never(tester, ['Led by']);
    _says(tester, ['Atelier Lumi · Design', 'Some names could not be loaded.', '€252.00']);
    fail = false;
    await _press(tester, 'project-names-retry');
    expect(_key('project-names-retry'), findsNothing);
    _says(tester, ['Led by Mia']);
  });

  for (final (who, several, words) in [
    ('m-2', true, ' · Noah'),
    (null, true, ' · nobody yet'),
    ('m-2', false, null),
  ]) {
    testWidgets('the next event says who does it: ${who ?? 'nobody'}, more than one member: $several', (tester) async {
      final door = _door(
        entries: [
          {...entry('e-1', 'Event', sell: null), 'worker': who, 'done_on': null},
        ],
        answer: _answer({
          'next': {'id': 'e-1', 'label': 'Review', 'day': '2026-12-26', 'minutes': 60, 'worker': ?who},
        }),
      );
      Member member(String id) => Member(
        id: id,
        workspaceId: ws,
        userId: 'u-$id',
        isAdmin: false,
        isOwner: false,
        status: MemberStatus.active,
      );
      await pumpProjects(
        tester,
        door,
        at: _page,
        size: _sizes['phone']!,
        clock: _clock,
        more: [
          workspaceMembersProvider.overrideWith((ref) async => [member('m-1'), if (several) member('m-2')]),
          memberNamesProvider.overrideWith((ref) async => const {'m-1': 'Mia', 'm-2': 'Noah'}),
        ],
      );
      _says(tester, ['Next: Review, Dec 26, 2026, 1 h${words ?? ''}']);
    });
  }

  testWidgets('the figures are read again after a write', (tester) async {
    final door = _door();
    await _open(tester, door, at: '$_page?part=work');
    final before = door.callsOf('overview').length;
    await _press(tester, 'project-entry-remove-t-1');
    await _press(tester, 'project-remove-confirm');
    await _tab(tester, 'Overview');
    expect(door.callsOf('overview').length, greaterThan(before));
  });

  test('one function gives the address of a part', () {
    expect(Routes.moneyProject('p-1'), _page);
    expect(Routes.moneyProject('p-1', tab: ProjectTab.work), '$_page?part=work');
    expect(Routes.moneyProject('p-1', tab: ProjectTab.team), '$_page?part=team');
  });
}

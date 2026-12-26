// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A project that is closed and opened again, on a phone and at the desk: closing asks once and is refused while work is
// left to invoice; a closed project says so on its page and in the list, takes no new work and no invoice, and is offered
// neither to an order nor to a new entry.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_project_parts.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/projects/presentation/project_closing.dart' show ProjectClosingDialog;
import 'package:deskilo/features/projects/providers/project_providers.dart' show ProjectRow;
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../money/support/order_editor.dart';
import 'projects_fixture.dart';

/// The project of these tests as a server answers it that knows closing; closed on [closedOn], or open.
ProjectRow _project({String id = 'p-1', String title = 'Website', String? closedOn}) => {
  ...project(id: id, title: title),
  'revision': 1,
  'closed_on': closedOn,
};

/// An entry of [kind] that is as far as [state] says.
ProjectRow _entry(String id, String kind, {String? state, String? supplier}) => {
  ...entry(id, kind, supplier: supplier),
  'worker': null,
  'state': ?state,
};

/// What the server says of a refused closing.
Refusal _refused(Map<String, Object?> details) =>
    Refusal(code: DkCode.dkg11, message: 'refused', details: jsonEncode({'field': 'project', ...details}));

/// A door that closes and opens its first project as the server does, unless the operation is set to fail.
class _Door extends FakeProjectDoor {
  _Door({String? closedOn, super.entries}) : super(projects: [_project(closedOn: closedOn)]);

  /// Whether somebody else closes the project just before the next change arrives.
  bool closedMeanwhile = false;

  @override
  Future<ProjectRow> call(String w, String op, ProjectRow data) async {
    if (closedMeanwhile && !demoProjectParts.contains(op) && op != 'overview' && op != 'documents') projects.first['closed_on'] = '2026-12-19';
    final answer = await super.call(w, op, data);
    if (op == 'close_project') projects.first['closed_on'] ??= '2026-12-21';
    if (op == 'reopen_project') projects.first['closed_on'] = null;
    return answer;
  }
}

/// Opens the page of the project over [door] in a window of [size].
Future<void> _open(
  WidgetTester tester,
  FakeProjectDoor door, {
  Size size = const Size(1440, 900),
  Set<WorkspacePermission> permissions = const {WorkspacePermission.issueInvoices},
}) => pumpProjects(tester, door, at: '${Routes.moneyProjects}/p-1', size: size, permissions: permissions);

/// Presses what is keyed [key].
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await settle(tester);
  await tester.tap(find.byKey(ValueKey(key)));
  await settle(tester);
}

/// Presses "Close project" and agrees.
Future<void> _close(WidgetTester tester) async {
  await _press(tester, 'project-close');
  expect(find.text(en.projectsCloseBody), findsOneWidget);
  await _press(tester, 'project-close-confirm');
}

/// Expects none of [keys] on the page.
void _none(List<String> keys) {
  for (final key in keys) {
    expect(find.byKey(ValueKey(key)), findsNothing, reason: key);
  }
}

const _closed = 'Closed on Dec 21, 2026';

/// The page of the project, in a window of [size].
void _page(Size size) {
  final at = '${size.width.toInt()}';

  testWidgets('$at: closing asks once, and the page says the day', (tester) async {
    final door = _Door(entries: [_entry('t-1', 'Time', state: 'invoiced')]);
    await _open(tester, door, size: size);
    await _press(tester, 'project-close');
    expect(find.byType(ProjectClosingDialog), findsOneWidget);
    await _press(tester, 'project-close-cancel');
    expect(find.byType(ProjectClosingDialog), findsNothing);
    expect(door.callsOf('close_project'), isEmpty);
    await _close(tester);
    expect(door.callsOf('close_project').single.$2, {'project': 'p-1'});
    expect(find.text(_closed), findsWidgets);
    expect(find.byKey(const ValueKey('project-reopen')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('$at: with work left it says how much and leads to the choice', (tester) async {
    final door = _Door(
      entries: [
        _entry('t-1', 'Time', state: 'ready'),
        _entry('t-2', 'Time', state: 'in_review'),
      ],
    );
    door.failures['close_project'] = _refused({'reason': 'open_work', 'ready': 2, 'in_review': 1});
    await _open(tester, door, size: size);
    await _close(tester);
    expect(find.text(en.projectsOpenWork(2, 1)), findsOneWidget);
    expect(
      en.projectsOpenWork(2, 1),
      startsWith('2 entries are still to be invoiced. 1 entry is on a draft or in review.'),
    );
    expect(en.projectsOpenWork(0, 1), startsWith('1 entry is on a draft or in review. Invoice'));
    await _press(tester, 'project-close-invoice');
    expect(find.byKey(const ValueKey('project-choice-create')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('$at: a closed project takes no work and no invoice, and opens again', (tester) async {
    final door = _Door(
      closedOn: '2026-12-21',
      entries: [
        _entry('e-1', 'Event'),
        _entry('n-1', 'Time', state: 'not_billable'),
        _entry('t-1', 'Time', state: 'invoiced', supplier: 's-1'),
      ],
    );
    await _open(tester, door, size: size);
    expect(find.text(_closed), findsWidgets);
    _none(['project-add-time', 'project-invoice', 'project-close']);
    await openPart(tester, en.projectsTabWork);
    expect(find.text(en.projectsNotBillable), findsOneWidget, reason: 'everything stays readable');
    _none([
      for (final kind in ['event', 'time', 'sale', 'purchase']) 'project-add-$kind',
      ...['project-entry-log-e-1', 'project-entry-billable-n-1', 'project-entry-draft-t-1'],
    ]);
    await openPart(tester, en.projectsTabTeam);
    _none(['project-team-add']);
    await openPart(tester, en.stockItemSectionOverview);
    await _press(tester, 'project-reopen');
    expect(door.callsOf('reopen_project').single.$2, {'project': 'p-1'});
    expect(find.text(_closed), findsNothing);
    expect(find.byKey(const ValueKey('project-add-time')), findsOneWidget);
    expect(find.byKey(const ValueKey('project-close')), findsOneWidget);
  });

  testWidgets('$at: the list says that a project is closed', (tester) async {
    final door = _Door(closedOn: '2026-12-21');
    door.projects.add(_project(id: 'p-2', title: 'Shop'));
    await pumpProjects(tester, door, size: size);
    expect(find.textContaining(_closed), findsOneWidget);
  });
}

void main() {
  const [Size(390, 844), Size(1440, 900)].forEach(_page);

  testWidgets('somebody else closed it first: the page shows their day', (tester) async {
    final door = _Door()..closedMeanwhile = true;
    await _open(tester, door);
    await _close(tester);
    expect(find.text('Closed on Dec 19, 2026'), findsWidgets);
  });

  testWidgets('an act on a project closed meanwhile says so and shows how it stands', (tester) async {
    final door = _Door(entries: [_entry('t-1', 'Time', state: 'ready')])..closedMeanwhile = true;
    door.failures['bill'] = _refused({'reason': 'closed'});
    await _open(tester, door);
    await openPart(tester, en.projectsTabWork);
    await _press(tester, 'project-entry-draft-t-1');
    expect(find.text(en.projectsClosedNow), findsOneWidget);
    _none(['project-entry-draft-t-1', 'project-add-time']);
  });

  testWidgets('an answer that got lost is said, and the page shows what became of it', (tester) async {
    final door = _Door()..closedMeanwhile = true;
    door.failures['close_project'] = Exception('SocketException: Connection reset by peer');
    await _open(tester, door);
    await _close(tester);
    expect(find.text(en.projectsNoAnswer), findsOneWidget);
    expect(find.text('Closed on Dec 19, 2026'), findsWidgets);
  });

  testWidgets('who may not change projects reads the day and has no button', (tester) async {
    await _open(tester, _Door(closedOn: '2026-12-21'), permissions: const {});
    expect(find.text(_closed), findsWidgets);
    _none(['project-close', 'project-reopen']);
  });

  testWidgets('a server that does not say it is shown neither word nor button', (tester) async {
    await _open(tester, FakeProjectDoor());
    expect(find.textContaining('Closed on'), findsNothing);
    _none(['project-close', 'project-reopen']);
  });

  testWidgets('a new entry is not offered a closed project', (tester) async {
    final door = _Door(closedOn: '2026-12-21');
    door.projects.add(_project(id: 'p-2', title: 'Shop'));
    await pumpProjects(tester, door);
    await _press(tester, 'projects-schedule-event');
    final before = find.text('Website').evaluate().length;
    await _press(tester, 'project-field-project');
    expect(find.text('Shop'), findsWidgets);
    expect(find.text('Website').evaluate().length, before, reason: 'only the list behind the form names it');
  });

  group('an order', () {
    TestProjectBook book() => TestProjectBook([
      {...projectOf('c-1', id: 'p-1', title: 'Shop fitting'), 'closed_on': '2026-12-01'},
      {...projectOf('c-2', id: 'p-2', title: 'New oven'), 'closed_on': null},
    ]);

    testWidgets('is neither proposed nor offered a closed project', (tester) async {
      await openOrderEditor(tester, book: book());
      await chooseOrderCustomer(tester, 'c-1');
      expect(find.textContaining('The only project running'), findsNothing);
      await _press(tester, 'order-project');
      expect(find.byKey(const ValueKey('order-project-p-2')), findsWidgets);
      _none(['order-project-p-1']);
    });

    testWidgets('that names one keeps it and says so', (tester) async {
      await openOrderEditor(
        tester,
        book: book(),
        saved: OrderDraftInput(
          subjectId: 'c-1',
          lines: const [
            StandaloneLine(description: 'Work', quantity: '2', unitCode: 'day', unitLabel: 'day', unitPrice: '450.00'),
          ],
          header: const CustomerOrderHeader().withKind(OrderType.project, projectId: 'p-1'),
        ),
      );
      expect(find.text('Shop fitting'), findsWidgets);
      expect(find.text(en.orderProjectClosed), findsOneWidget);
    });
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time of members that waits, on the page of the project: apart from the work, in no total and on no invoice; a
// returned one can be removed, and a project is not closed over a waiting one.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_session.dart';
import 'package:deskilo/core/demo/seed/demo_member_time_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/projects/data/project_repository.dart';
import 'package:deskilo/features/projects/domain/project_rules.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

/// The key [name] of the page.
Finder _k(String name) => find.byKey(ValueKey(name));

/// Lets what runs come to rest.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// Taps [target] and lets the page answer.
Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await _settle(tester);
}

/// The owner on the page of the open house, on the part with its work.
Future<DemoJourney> _open(WidgetTester tester, double width) async {
  tester.view.physicalSize = Size(width, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  journey.root.read(demoSessionControllerProvider.notifier).viewAs(DemoPersona.owner);
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
      .read(routerProvider)
      .go(Routes.moneyProject(demoOpenHouseId, tab: ProjectTab.work));
  await _settle(tester);
  return journey;
}

void main() {
  for (final width in [390.0, 1200.0]) {
    testWidgets('at $width it stands apart with its state, and only the returned one can be removed', (tester) async {
      await _open(tester, width);
      expect(tester.takeException(), isNull);
      Finder inPart(Finder of) => find.descendant(of: _k('project-waiting'), matching: of);
      expect(inPart(find.text('Signs for the entrance')), findsOneWidget);
      expect(inPart(find.text('Phone calls')), findsOneWidget);
      expect(inPart(find.textContaining('Bruno')), findsNWidgets(2));
      expect(inPart(find.textContaining('Plan of the rooms')), findsNothing, reason: 'accepted: it is work');
      expect(find.textContaining('Plan of the rooms'), findsOneWidget);
      expect(_k('project-waiting-remove-open-house-signs'), findsNothing, reason: 'it waits');
      await _tap(tester, _k('project-waiting-remove-open-house-calls'));
      await _tap(tester, _k('project-remove-confirm'));
      expect(find.text('Phone calls'), findsNothing);
      expect(inPart(find.text('Signs for the entrance')), findsOneWidget);
    });
  }

  testWidgets('closing the project says how much waits and that it is decided first', (tester) async {
    await _open(tester, 1200);
    await _tap(tester, find.descendant(of: _k('project-tabs'), matching: find.text('Overview')));
    await _tap(tester, _k('project-close'));
    await _tap(tester, _k('project-close-confirm'));
    expect(find.textContaining('1 time of a member still waits for a decision. Decide it first'), findsOneWidget);
  });

  test('what waits is no entry of the book: no total and no invoice holds it; an older server says no state', () async {
    Map<String, Object?> row(String id, String? state) => {
      'id': id, 'project': 'p-1', 'kind': 'Time', 'label': id, 'day': '2026-02-01', 'minutes': 60, 'sell': 50, //
      'worker': 'm-1', 'state': ?state,
    };
    Object? asked;
    final book = await ProjectRepository((_, _, data) async {
      asked = data['states'];
      return {
        'projects': <Object?>[],
        'entries': [row('counts', 'ready'), row('back', 'returned'), row('waits', 'awaiting'), row('old', null)],
      };
    }).book('ws-1');
    expect(asked, isTrue);
    expect([for (final e in book.entries) e.id], ['counts', 'old']);
    expect([for (final t in book.waitingOf('p-1')) (t.entry.id, t.returned)], [('waits', false), ('back', true)]);
    expect(book.waitingOf('p-2'), isEmpty);
    expect([for (final e in projectInvoiceable(book.entries)) e.id], isNot(contains('waits')));
  });
}

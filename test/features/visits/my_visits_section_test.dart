// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1835 — My visits: nothing when the account holds no visit; one entry per
// visit with its status, under a heading that says a visit is not a
// membership; its day stands beside it, its hours in its first line. A tap
// opens it, and there it is cancelled after one question: the server is
// asked and the list re-reads; a refusal is said where it was asked, with
// the way to ask again; a declined visit offers no cancel.
import 'package:deskilo/features/visits/domain/guest_participation.dart';
import 'package:deskilo/features/visits/presentation/my_visit_sheet.dart';
import 'package:deskilo/features/visits/presentation/my_visits_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

GuestParticipation _visit(String id, GuestVisitStatus status) =>
    GuestParticipation(
      id: id,
      workspaceId: 'w-1',
      workspaceName: 'Kraftwerk',
      siteName: 'Hall',
      status: status,
      startsAt: DateTime.utc(2026, 10, 10, 8),
      endsAt: DateTime.utc(2026, 10, 10, 12),
    );

Future<void> _pump(
  WidgetTester tester,
  FakeGuestParticipationRepository fake,
) async {
  tester.view.physicalSize = const Size(800, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(tester, Scaffold(body: ListView(children: const [MyVisitsSection()])), overrides: standardTestOverrides(guestVisits: fake));
  await tester.pumpAndSettle();
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Opens the visit [id], as a person does.
Future<void> _see(WidgetTester tester, String id) async {
  await tester.tap(_key('me-visit-$id'));
  await tester.pumpAndSettle();
}

/// Cancels the visit whose sheet is open, and agrees to the question.
Future<void> _cancel(WidgetTester tester, String id) async {
  await tester.tap(_key('me-visit-cancel-$id'));
  await tester.pumpAndSettle();
  expect(find.text('Cancel this visit?'), findsOneWidget);
  await tester.tap(_key('me-visit-cancel-confirm'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('no visit: the section is not there', (tester) async {
    await _pump(tester, FakeGuestParticipationRepository());
    expect(find.byKey(const ValueKey('me-visits')), findsNothing);
  });

  testWidgets('each visit says where and its status, and the section and the '
      'visit that it is not a membership', (tester) async {
    await _pump(
      tester,
      FakeGuestParticipationRepository(
        visits: [
          _visit('v-1', GuestVisitStatus.confirmed),
          _visit('v-2', GuestVisitStatus.declined),
        ],
      ),
    );
    expect(find.byKey(const ValueKey('me-visits')), findsOneWidget);
    expect(find.text('My visits'), findsOneWidget);
    expect(find.text('Kraftwerk · Hall'), findsNWidgets(2));
    expect(
      find.byKey(const ValueKey('me-visit-status-confirmed')),
      findsOneWidget,
    );
    expect(
      find.byKey(const ValueKey('me-visit-status-declined')),
      findsOneWidget,
    );
    expect(find.textContaining('A visit is not a membership.'), findsOneWidget);
    await _see(tester, 'v-1');
    expect(find.text('Guest visit — not a membership'), findsOneWidget);
    expect(find.text('Hall'), findsOneWidget);
    expect(
      find.descendant(of: _key('me-visit-sheet'), matching: find.textContaining('Sat, Oct 10, ')),
      findsOneWidget,
      reason: 'no column says the day here',
    );
    expect(_key('me-visit-cancel-v-1'), findsOneWidget);
    await tester.tap(_key('me-visit-sheet-close'));
    await tester.pumpAndSettle();
    await _see(tester, 'v-2');
    expect(find.byType(MyVisitSheet), findsOneWidget);
    expect(_key('me-visit-cancel-v-2'), findsNothing, reason: 'a declined visit has nothing left to cancel');
  });

  testWidgets('each visit says its day and its hours; an end on another day '
      'names that day, and another year is said', (tester) async {
    GuestParticipation visit(String id, DateTime starts, DateTime ends) =>
        GuestParticipation(
          id: id,
          workspaceId: 'w-1',
          workspaceName: 'Kraftwerk',
          status: GuestVisitStatus.confirmed,
          startsAt: starts,
          endsAt: ends,
        );
    await _pump(
      tester,
      FakeGuestParticipationRepository(
        visits: [
          visit('v-1', DateTime(2026, 10, 10, 10), DateTime(2026, 10, 10, 14)),
          visit('v-2', DateTime(2026, 10, 10, 18), DateTime(2026, 10, 11, 1)),
          visit('v-3', DateTime(2027, 1, 5, 9), DateTime(2027, 1, 5, 12)),
        ],
      ),
    );
    for (final (id, words) in [
      ('v-1', ['10', 'Oct', 'Sat, 10:00 – 14:00']),
      ('v-2', ['10', 'Oct', 'Sat, 18:00 – Sun, Oct 11, 01:00']),
      ('v-3', ['5', 'Jan', 'Tue, Jan 5, 2027, 09:00 – 12:00']),
    ]) {
      for (final text in words) {
        expect(
          find.descendant(
            of: find.byKey(ValueKey('me-visit-$id')),
            matching: find.text(text),
          ),
          findsOneWidget,
          reason: '$id: $text',
        );
      }
    }
  });

  testWidgets('Cancel asks the server and the list shows what it holds now', (
    tester,
  ) async {
    final fake = FakeGuestParticipationRepository(
      visits: [_visit('v-1', GuestVisitStatus.requested)],
    );
    await _pump(tester, fake);
    await _see(tester, 'v-1');
    await tester.tap(_key('me-visit-cancel-v-1'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Kraftwerk\nSat, Oct 10, '), findsOneWidget, reason: 'the question says which visit it is');
    await tester.tap(_key('me-visit-cancel-keep'));
    await tester.pumpAndSettle();
    expect(fake.cancelled, isEmpty);
    await _cancel(tester, 'v-1');
    expect(fake.cancelled, ['v-1']);
    expect(_key('me-visit-sheet'), findsNothing, reason: 'the list says what it is now');
    expect(_key('me-visit-status-cancelled'), findsOneWidget);
    expect(find.text('Visit cancelled.'), findsOneWidget);
    await _see(tester, 'v-1');
    expect(_key('me-visit-cancel-v-1'), findsNothing);
  });

  testWidgets('a refused cancel is said where it was asked, nothing changes, '
      'and it can be asked again', (tester) async {
    final fake = FakeGuestParticipationRepository(
      visits: [_visit('v-1', GuestVisitStatus.confirmed)],
    )..nextCancel = GuestVisitCancelOutcome.refused;
    await _pump(tester, fake);
    await _see(tester, 'v-1');
    await _cancel(tester, 'v-1');
    final refused = _key('me-visit-failed-v-1');
    expect(find.descendant(of: refused, matching: find.textContaining('Could not cancel the visit')), findsOneWidget);
    expect(_key('me-visit-status-confirmed'), findsOneWidget);
    fake.nextCancel = GuestVisitCancelOutcome.cancelled;
    await tester.tap(find.descendant(of: refused, matching: find.text('Try again')));
    await tester.pumpAndSettle();
    expect(_key('me-visit-sheet'), findsNothing);
    expect(_key('me-visit-status-cancelled'), findsOneWidget);
  });
}

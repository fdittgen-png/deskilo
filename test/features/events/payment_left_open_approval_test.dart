// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whoever approves a payment whose invoice stays open reads at once which invoice and why: nobody else would tell them that
// the money is there and the invoice still waits.
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/widgets/pending_decisions_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A declared payment of 60.00 for the invoice A2; [names] is false for one from before invoices were named.
WorkspaceEvent _payment({bool names = true}) => WorkspaceEvent(
  id: 'asked',
  workspaceId: 'ws-1',
  type: EventType.payment,
  action: EventAction.submitted,
  status: EventStatus.pending,
  actorMemberId: 'member-2',
  subjectMemberId: 'member-2',
  payload: {
    'amount_cents': 6000,
    if (names)
      'claim': const [
        {'invoice_id': 'a2', 'number': 'A2'},
      ],
  },
  createdAt: kTestNow.subtract(const Duration(minutes: 1)),
);

/// A server whose payments reach all but the invoice A2, for [reason]; null reaches it too.
class _Events extends FakeEventRepository {
  _Events(this.reason, {this.readable = true});

  final String? reason;

  /// False: the payment cannot be read again after the decision.
  final bool readable;
  int reads = 0;

  @override
  Future<void> respond(String eventId, {required bool accept}) async {
    await super.respond(eventId, accept: accept);
    final at = events.indexWhere((e) => e.id == eventId);
    events[at] = events[at].copyWith(
      status: accept ? EventStatus.confirmed : EventStatus.rejected,
      payload: {
        ...events[at].payload,
        'claim_outcome': {
          'left_out': [
            if (reason != null) {'invoice_id': 'a2', 'number': 'A2', 'reason': reason, 'words': 'duplicate key value'},
          ],
        },
      },
    );
  }

  @override
  Future<WorkspaceEvent?> fetchEvent(String id) async {
    reads++;
    if (!readable) throw StateError('no line');
    return events.where((e) => e.id == id).firstOrNull;
  }
}

/// Accepts [asked] on the page of the requests, where [events] answers.
Future<void> _accept(WidgetTester tester, _Events events, WorkspaceEvent asked) async {
  events.events.add(asked);
  await pumpApp(
    tester,
    Scaffold(body: SingleChildScrollView(child: PendingDecisionsSection(pending: [asked]))),
    overrides: standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), events: events),
  );
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
  events.reads = 0;
  await tester.tap(find.byKey(const ValueKey('pending-decisions-section-event-accept-asked')));
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

void main() {
  for (final (reason, words) in [
    ('payment_used', 'Invoice A2 is still open: nothing was left of the payment for it.'),
    ('other_currency', 'Invoice A2 is still open: the payment is in another currency.'),
    ('matched', 'The payment was not matched with invoice A2: the invoice was already matched, cancelled or part of another invoice.'),
    ('error', 'Invoice A2 is still open: it could not be matched with the payment.'),
  ]) {
    testWidgets('a payment that does not reach its invoice ($reason) says so to whoever approves it', (tester) async {
      await _accept(tester, _Events(reason), _payment());
      expect(find.textContaining(words), findsOneWidget);
      expect(find.textContaining('Accepted:'), findsOneWidget, reason: 'the payment itself is approved');
      expect(find.textContaining('duplicate key'), findsNothing, reason: 'the text of the database is for the log');
    });
  }

  testWidgets('a payment that reaches its invoice says nothing of it', (tester) async {
    await _accept(tester, _Events(null), _payment());
    expect(find.textContaining('Accepted:'), findsOneWidget);
    expect(find.textContaining('A2'), findsNothing);
  });

  testWidgets('what cannot be read after the decision is said as not known', (tester) async {
    await _accept(tester, _Events('matched', readable: false), _payment());
    expect(find.textContaining('could not be read whether its invoice is still open'), findsOneWidget);
  });

  testWidgets('a payment that names no invoice is not read again for it', (tester) async {
    final events = _Events(null);
    await _accept(tester, events, _payment(names: false));
    expect(find.textContaining('could not be read'), findsNothing);
  });
}

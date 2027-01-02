// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3286 — the approvals waiting on a member are a section of their own with
// a header a screen reader can jump to, wherever it is shown (the events
// page, or the calendar when the events bell is off).
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/widgets/pending_decisions_section.dart';
import 'package:deskilo/features/events/providers/join_request_note_seam.dart';
import 'package:deskilo/features/workspace/presentation/widgets/members_cannot_book_note.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

void main() {
  testWidgets('the approvals have a named header', (tester) async {
    final handle = tester.ensureSemantics();
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: PendingDecisionsSection(
            pending: [
              WorkspaceEvent(
                id: 'expense-1',
                workspaceId: 'ws-1',
                type: EventType.expense,
                action: EventAction.created,
                status: EventStatus.pending,
                actorMemberId: 'member-2',
                subjectMemberId: 'member-2',
                payload: const {},
                createdAt: kTestNow.subtract(const Duration(minutes: 1)),
              ),
            ],
          ),
        ),
      ),
      overrides: standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
    );
    await tester.pumpAndSettle();
    final node = tester.getSemantics(
      find.text('To decide'),
    );
    expect(node.flagsCollection.isHeader, isTrue);
    expect(node.label, 'To decide');
    handle.dispose();
  });

  testWidgets('whoever lets somebody in gives the members the right to book with one press', (tester) async {
    final repo = FakeWorkspaceRepository.withWorkspace();
    repo.workspaces[0] = repo.workspaces[0].copyWith(rolePermissions: const {'member': <String>[]});
    final asked = WorkspaceEvent(
      id: 'join',
      workspaceId: 'ws-1',
      type: EventType.memberJoin,
      action: EventAction.created,
      status: EventStatus.pending,
      actorMemberId: 'member-2',
      subjectMemberId: 'member-2',
      payload: const {},
      createdAt: kTestNow,
    );
    await pumpApp(
      tester,
      Scaffold(body: SingleChildScrollView(child: PendingDecisionsSection(pending: [asked]))),
      overrides: [
        ...standardTestOverrides(workspace: repo),
        joinRequestNoteProvider.overrideWithValue(const MembersCannotBookNote()),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('members-cannot-book')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('members-cannot-book-give')));
    await tester.pumpAndSettle();
    expect(repo.workspaces[0].rolePermissions['member'], contains('makeReservations'));
    expect(find.byKey(const ValueKey('members-cannot-book')), findsNothing);
  });

  testWidgets('beside a request for time away stands the way to the sessions concerned', (tester) async {
    final asked = WorkspaceEvent(
      id: 'e',
      workspaceId: 'ws-1',
      type: EventType.memberAbsence,
      action: EventAction.submitted,
      status: EventStatus.pending,
      actorMemberId: 'member-2',
      subjectMemberId: 'member-2',
      payload: const {'absence_id': 'a-1'},
      createdAt: kTestNow,
    );
    await pumpApp(
      tester,
      Scaffold(body: SingleChildScrollView(child: PendingDecisionsSection(pending: [asked]))),
      overrides: standardTestOverrides(),
    );
    await tester.pump();
    expect(find.byKey(const ValueKey('pending-absence-e')), findsOneWidget);
  });

  testWidgets('a payment whose credit is in use is not rejected: the screen says '
      'which invoice uses it', (tester) async {
    final request = WorkspaceEvent(
      id: 'invpay-1',
      workspaceId: 'ws-1',
      type: EventType.invoicePayment,
      action: EventAction.created,
      status: EventStatus.pending,
      actorMemberId: 'member-2',
      subjectMemberId: 'member-2',
      payload: const {'invoice_id': 'inv-1', 'paid_cents': 1000},
      createdAt: kTestNow.subtract(const Duration(minutes: 1)),
    );
    final events = FakeEventRepository()
      ..events.add(request)
      ..beforeRejecting = (_) => throw PostgrestException(
        message: 'the credit of this payment already pays an invoice: undo that first',
        code: DkCode.dki13,
        details: jsonEncode({'number': 'INV-7'}),
      );
    await pumpApp(
      tester,
      Scaffold(body: SingleChildScrollView(child: PendingDecisionsSection(pending: [request]))),
      overrides: standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), events: events),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('pending-decisions-section-event-reject-invpay-1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('decline-send')));
    await tester.pumpAndSettle();
    expect(
      find.text('This payment cannot be rejected: the credit it left already pays invoice INV-7. Undo that first.'),
      findsOneWidget,
    );
    expect(events.events.single.isPending, isTrue);
  });
}

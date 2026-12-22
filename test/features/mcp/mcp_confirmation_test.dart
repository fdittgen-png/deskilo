// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1619 — the person confirms exactly what the assistant asked: the
// screen names the workspace, the assistant, the action, its subject and
// the change; Confirm and Decline are equal and nothing is preselected;
// each answer is sent once and said on screen; an expired, stale, unknown
// or answered confirmation offers nothing to press. The DTO never reads
// an unknown status as answerable.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/action_confirmation_repository.dart';
import 'package:deskilo/features/mcp/domain/action_confirmation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

const _id = '6b1d3f0e-0000-4000-8000-00000000c0f1';

ActionConfirmation refund({ConfirmationStatus status = ConfirmationStatus.pending}) =>
    ActionConfirmation(
      id: _id,
      status: status,
      operation: 'request_refund',
      workspaceName: 'Kraftwerk',
      clientName: 'Test assistant',
      arguments: const {'invoice_id': 'inv-1', 'note': 'double charge'},
      target: const {'kind': 'invoice', 'number': 'F-2026-0042', 'total_cents': 12000, 'currency': 'EUR', 'period': '2026-09'},
    );

Future<FakeActionConfirmationRepository> pump(WidgetTester tester, ActionConfirmation? c) async {
  final repo = FakeActionConfirmationRepository();
  if (c != null) repo.confirmations[c.id] = c;
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: standardTestOverrides(actionConfirmations: repo),
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/mcp/confirm/$_id'));
  await tester.pumpAndSettle();
  return repo;
}

void main() {
  group('the DTO', () {
    test('reads the server answer and never promotes the unknown', () {
      final c = ActionConfirmation.fromJson(_id, {
        'status': 'pending',
        'operation': 'request_refund',
        'workspace_name': 'Kraftwerk',
        'client_name': 'Test assistant',
        'preview': {'arguments': {'invoice_id': 'x'}, 'target': {'kind': 'invoice'}},
        'expires_at': '2026-09-26T12:05:00Z',
      });
      expect(c.status.answerable, isTrue);
      expect(c.target['kind'], 'invoice');
      expect(c.expiresAt, DateTime.utc(2026, 9, 26, 12, 5));
      for (final raw in <Object?>[null, 'x', {'status': 'approved'}, {'status': 'PENDING'}]) {
        final parsed = ActionConfirmation.fromJson(_id, raw);
        expect(parsed.status.answerable, isFalse, reason: '$raw');
      }
      expect(ConfirmationStatus.fromWire('target_changed'), ConfirmationStatus.targetChanged);
    });
  });

  testWidgets('the screen names what is being confirmed', (tester) async {
    await pump(tester, refund());
    expect(find.text('Refund an invoice'), findsOneWidget);
    expect(find.textContaining('F-2026-0042'), findsOneWidget);
    expect(find.textContaining('2026-09'), findsOneWidget);
    expect(find.text('Workspace: Kraftwerk'), findsOneWidget);
    expect(find.text('Asked by: Test assistant'), findsOneWidget);
    expect(find.byKey(const ValueKey('mcp-confirm-accept')), findsOneWidget);
    expect(find.byKey(const ValueKey('mcp-confirm-decline')), findsOneWidget);
  });

  testWidgets('a dated plan change shows the member, the share or the pause '
      'and its days; a cancellation names the day of the change', (tester) async {
    ActionConfirmation dated(String operation, Map<String, Object?> args,
            [Map<String, Object?> extra = const {}]) =>
        ActionConfirmation(
          id: _id,
          status: ConfirmationStatus.pending,
          operation: operation,
          workspaceName: 'Kraftwerk',
          clientName: 'Test assistant',
          arguments: args,
          target: {'kind': 'member', 'name': 'Ada Lovelace', ...extra},
        );
    String change() =>
        tester.widget<Text>(find.descendant(
          of: find.byKey(const ValueKey('mcp-confirm-change')),
          matching: find.byType(Text),
        ).first).data!;
    await pump(tester, dated('schedule_member_share_change',
        {'pct': 50, 'effective_on': '2026-12-01'}));
    expect(find.text('Ada Lovelace'), findsOneWidget);
    expect(change(), contains('50%'), reason: 'the rate in the format of the member (en_US: no space)');
    expect(change(), contains('2026'));
    await pump(tester, dated('schedule_member_pause',
        {'from': '2026-12-01', 'to': '2027-01-01'}));
    expect(change(), allOf(contains('2026'), contains('2027')));
    await pump(tester, dated('schedule_member_pause', {'from': '2026-12-01'}));
    expect(change(), contains('until resumed'));
    await pump(tester, dated('cancel_member_term_change',
        {'change_id': 'c-1'}, {'effective_on': '2026-12-01'}));
    expect(change(), contains('Cancel the change dated'));
  });

  testWidgets('a room names the room, the time by the business clock, the purpose and the note', (tester) async {
    await pump(
      tester,
      const ActionConfirmation(
        id: _id,
        status: ConfirmationStatus.pending,
        operation: 'reserve_room',
        workspaceName: 'Studio',
        clientName: 'Test assistant',
        arguments: {'room': 'cabin 1', 'purpose': 'own_work'},
        target: {
          'kind': 'room_reservation',
          'room': 'Cabin 1',
          'purpose': 'own_work',
          'starts_local': '2026-12-21T10:00',
          'ends_local': '2026-12-21T11:30',
          'note': 'Bring the mats',
          'price_minor': 5400,
          'currency': 'EUR',
        },
      ),
    );
    expect(find.textContaining('Cabin 1'), findsOneWidget);
    expect(find.textContaining('10:00–11:30'), findsOneWidget);
    expect(find.textContaining('own work'), findsOneWidget);
    expect(find.textContaining('Bring the mats'), findsOneWidget);
    expect(find.textContaining('Costs €54.00'), findsOneWidget, reason: 'the person sees what they agree to pay');
  });

  testWidgets('Confirm sends one acceptance and says so', (tester) async {
    final repo = await pump(tester, refund());
    await tester.tap(find.byKey(const ValueKey('mcp-confirm-accept')));
    await tester.pumpAndSettle();
    expect(repo.answers, [(id: _id, accept: true)]);
    expect(find.byKey(const ValueKey('mcp-confirm-status-acknowledged')), findsOneWidget);
    expect(find.byKey(const ValueKey('mcp-confirm-accept')), findsNothing,
        reason: 'answered: nothing left to press');
  });

  testWidgets('Decline sends one refusal and says nothing was done', (tester) async {
    final repo = await pump(tester, refund());
    await tester.tap(find.byKey(const ValueKey('mcp-confirm-decline')));
    await tester.pumpAndSettle();
    expect(repo.answers, [(id: _id, accept: false)]);
    expect(find.text('Declined. Nothing was done.'), findsOneWidget);
  });

  testWidgets('expired, stale and unknown confirmations offer nothing to press',
      (tester) async {
    for (final (c, key) in [
      (refund(status: ConfirmationStatus.expired), 'mcp-confirm-status-expired'),
      (refund(status: ConfirmationStatus.revoked), 'mcp-confirm-status-revoked'),
      (null, 'mcp-confirm-status-notFound'),
    ]) {
      final repo = await pump(tester, c);
      expect(find.byKey(ValueKey(key)), findsOneWidget, reason: key);
      expect(find.byKey(const ValueKey('mcp-confirm-accept')), findsNothing, reason: key);
      expect(repo.answers, isEmpty);
    }
  });

  testWidgets('a change of setup levels names each level and every feature '
      'it switches on and off', (tester) async {
    await pump(
      tester,
      const ActionConfirmation(
        id: _id,
        status: ConfirmationStatus.pending,
        operation: 'apply_setup_levels',
        workspaceName: 'Kraftwerk',
        clientName: 'Test assistant',
        arguments: {'presentation': 'public'},
        target: {
          'kind': 'setup_levels',
          'changes': [
            {'process': 'presentation', 'from': 'branded', 'to': 'public'},
          ],
          'switch_on': ['publicListings'],
          'switch_off': ['workspaceBranding'],
        },
      ),
    );
    expect(find.text('Change the setup levels'), findsOneWidget);
    expect(find.text('Presentation: Public page'), findsOneWidget);
    expect(find.textContaining('Switches on: Public workspace listing'), findsOneWidget);
    expect(find.textContaining('Switches off: Workspace colours. Their data is kept.'),
        findsOneWidget);
  });

  testWidgets('a setup step names the step and what becomes of it',
      (tester) async {
    await pump(
      tester,
      const ActionConfirmation(
        id: _id,
        status: ConfirmationStatus.pending,
        operation: 'mark_setup_step',
        workspaceName: 'Kraftwerk',
        clientName: 'Test assistant',
        arguments: {'step': 'new_members'},
        target: {'kind': 'setup_step', 'step': 'new_members', 'marked': 'done'},
      ),
    );
    expect(find.text('Mark a setup step done or for later'), findsOneWidget);
    expect(find.text('New members'), findsOneWidget);
    expect(find.text('It will be marked as done.'), findsOneWidget);
  });

  testWidgets('a change of hours names every field from its value to the new '
      'one', (tester) async {
    await pump(
      tester,
      const ActionConfirmation(
        id: _id,
        status: ConfirmationStatus.pending,
        operation: 'set_opening_hours',
        workspaceName: 'Kraftwerk',
        clientName: 'Test assistant',
        arguments: {'open_weekdays': '1,2,3,4,5,6', 'work_start_minutes': 540},
        target: {
          'kind': 'opening_hours',
          'changes': [
            {'field': 'open_weekdays', 'from': [1, 2, 3, 4, 5], 'to': [1, 2, 3, 4, 5, 6]},
            {'field': 'work_start_minutes', 'from': 480, 'to': 540},
          ],
        },
      ),
    );
    expect(find.text('Set the opening days and hours'), findsOneWidget);
    expect(find.text('Working hours'), findsOneWidget);
    expect(find.textContaining('Open weekdays: Mon, Tue, Wed, Thu, Fri → Mon, Tue, Wed, Thu, Fri, Sat'),
        findsOneWidget);
    expect(find.textContaining(RegExp(r'Day starts: 0?8[:.]00.* → 0?9[:.]00')), findsOneWidget);
  });

  testWidgets('a change of basics names the zone, the language and the '
      'address from their value to the new one', (tester) async {
    await pump(
      tester,
      const ActionConfirmation(
        id: _id,
        status: ConfirmationStatus.pending,
        operation: 'set_workspace_basics',
        workspaceName: 'Kraftwerk',
        clientName: 'Test assistant',
        arguments: {'timezone': 'Europe/Berlin', 'address': ''},
        target: {
          'kind': 'workspace_basics',
          'changes': [
            {'field': 'timezone', 'from': 'Europe/Paris', 'to': 'Europe/Berlin'},
            {'field': 'address', 'from': 'Old street', 'to': ''},
          ],
        },
      ),
    );
    expect(find.text('Set the time zone, language and address'), findsOneWidget);
    expect(find.textContaining('Time zone: Europe/Paris → Europe/Berlin'), findsOneWidget);
    expect(find.textContaining('Workspace address: Old street → —'), findsOneWidget);
  });

  testWidgets('an invitation names the person to invite', (tester) async {
    await pump(
      tester,
      const ActionConfirmation(
        id: _id,
        status: ConfirmationStatus.pending,
        operation: 'create_invitations',
        workspaceName: 'Kraftwerk',
        clientName: 'Test assistant',
        arguments: {'first_name': 'Camille', 'last_name': 'Martin'},
        target: {
          'kind': 'invitation',
          'changes': [
            {'field': 'invitee', 'from': null, 'to': 'Camille Martin'},
          ],
        },
      ),
    );
    expect(find.text('Invite a person'), findsOneWidget);
    expect(find.textContaining('Invitation for: — → Camille Martin'), findsOneWidget);
  });

  testWidgets('closure days name each day and the reason', (tester) async {
    await pump(
      tester,
      const ActionConfirmation(
        id: _id,
        status: ConfirmationStatus.pending,
        operation: 'add_closure_days',
        workspaceName: 'Kraftwerk',
        clientName: 'Test assistant',
        arguments: {'days': '2026-12-24', 'reason': 'Christmas'},
        target: {'kind': 'closure_days', 'days': ['2026-12-24'], 'reason': 'Christmas'},
      ),
    );
    expect(find.text('Add closure days'), findsOneWidget);
    expect(find.textContaining('2026'), findsWidgets);
    expect(find.text('Reason: Christmas'), findsOneWidget);
  });

  testWidgets('a number series names the journal and each changed field',
      (tester) async {
    await pump(
      tester,
      const ActionConfirmation(
        id: _id,
        status: ConfirmationStatus.pending,
        operation: 'set_number_sequence',
        workspaceName: 'Kraftwerk',
        clientName: 'Test assistant',
        arguments: {'journal': 'invoice', 'prefix': 'F-', 'reset': 'never'},
        target: {
          'kind': 'number_sequence',
          'journal': 'invoice',
          'changes': [
            {'field': 'prefix', 'from': 'INV-', 'to': 'F-'},
            {'field': 'reset', 'from': 'yearly', 'to': 'never'},
          ],
        },
      ),
    );
    expect(find.text('Set how documents are numbered'), findsOneWidget);
    expect(find.text('Invoices'), findsOneWidget);
    expect(find.text('Prefix: INV- → F-\nRestart: Every year → Never'), findsOneWidget);
  });

  testWidgets('a member-rights request lists each permission from no to '
      'yes', (tester) async {
    await pump(
      tester,
      const ActionConfirmation(
        id: _id,
        status: ConfirmationStatus.pending,
        operation: 'set_member_permissions_preset',
        workspaceName: 'Kraftwerk',
        clientName: 'Test assistant',
        arguments: {'preset': 'members_can_book'},
        target: {
          'kind': 'member_rights',
          'changes': [
            {'field': 'makeReservations', 'from': false, 'to': true},
            {'field': 'viewCalendar', 'from': false, 'to': true},
          ],
        },
      ),
    );
    expect(find.text('Let members book and use the space'), findsOneWidget);
    expect(
      find.textContaining(
        'Book and use reservations: No → Yes\nSee the calendar: No → Yes',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a membership plan names the percentage and the workspace', (
    tester,
  ) async {
    await pump(
      tester,
      const ActionConfirmation(
        id: _id,
        status: ConfirmationStatus.pending,
        operation: 'create_membership_plan',
        workspaceName: 'Kraftwerk',
        clientName: 'Test assistant',
        arguments: {'percent': 30},
        target: {
          'kind': 'membership_plan',
          'percent': 30,
          'changes': [
            {'field': 'subscription_level', 'from': null, 'to': 30},
          ],
        },
      ),
    );
    expect(find.text('Offer a new membership plan'), findsOneWidget);
    expect(find.text('Membership at 30%'), findsOneWidget);
    expect(
      find.textContaining('Subscription levels: — → Membership at 30%'),
      findsOneWidget,
    );
    expect(find.textContaining('Kraftwerk'), findsOneWidget);
  });

  testWidgets('a bank-account change shows the account as it is and as it '
      'would become', (tester) async {
    await pump(
      tester,
      const ActionConfirmation(
        id: _id,
        status: ConfirmationStatus.pending,
        operation: 'set_payment_instructions',
        workspaceName: 'Kraftwerk',
        clientName: 'Test assistant',
        arguments: {'iban': 'DE89 3704 0044 0532 0130 00'},
        target: {
          'kind': 'payment_instructions',
          'changes': [
            {
              'field': 'iban',
              'from': 'FR76 3000 6000 0112 3456 7890 189',
              'to': 'DE89 3704 0044 0532 0130 00',
            },
            {'field': 'bic', 'from': '', 'to': 'COBADEFF'},
          ],
        },
      ),
    );
    expect(find.text("Change the workspace's bank account"), findsOneWidget);
    expect(find.text('Payment instructions'), findsOneWidget);
    expect(
      find.textContaining(
        'IBAN: FR76 3000 6000 0112 3456 7890 189 → DE89 3704 0044 0532 0130 00',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('BIC / SWIFT: — → COBADEFF'), findsOneWidget);
    expect(find.textContaining('Kraftwerk'), findsOneWidget);
  });
}

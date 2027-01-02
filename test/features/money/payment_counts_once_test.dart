// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A payment counts only for the invoice it paid. Customer: A 50.00 (late) and
// B 100.00 (late). Worked out by hand: a payment of 50.00 matched to A leaves
// 0.00 for B, so B stays late; a payment of 60.00 of which 50.00 paid A leaves
// 10.00, and 10.00 is all that may be named for B.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/parties/joined_records.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/application/credit_move_commands.dart';
import 'package:deskilo/features/money/application/receivables.dart';
import 'package:deskilo/features/money/application/receivables_answers.dart';
import 'package:deskilo/features/money/application/reminder_queue.dart';
import 'package:deskilo/features/money/domain/credit_move.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_journey_view.dart';
import 'package:deskilo/features/money/providers/credit_move_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart'
    show joinedRecordsProvider, workspaceMembersProvider;
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime(2026, 12);

Invoice _invoice(String id, int cents) => Invoice(
  id: id,
  workspaceId: 'ws-1',
  memberId: 'anna',
  number: 'INV-$id',
  issuedAt: DateTime(2026, 10),
  dueOn: DateTime(2026, 10, 15),
  period: '2026-10',
  title: '2026-10',
  lines: const [],
  totalCents: cents,
  currency: 'EUR',
  memberName: 'Anna',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Owner',
  signature: 'sig',
);

/// Anna's business with both invoices and one confirmed payment of [received],
/// of which [onA] paid invoice A. With [ledger] the ledger answers that.
ProviderContainer _business({required int received, required int onA, Future<List<LedgerEntry>>? ledger}) {
  final paidOn = DateTime(2026, 11, 20, 10);
  final money = DemoMoney()
    ..ledger.add(
      LedgerEntry(
        id: 'pay-1',
        memberId: 'anna',
        kind: LedgerKind.credit,
        category: LedgerCategory.payment,
        amountCents: received,
        description: 'Transfer',
        period: '2026-11',
        createdAt: paidOn,
      ),
    )
    ..usedPaymentCents['pay-1'] = onA;
  final container = ProviderContainer(
    overrides: [
      clockProvider.overrideWithValue(FixedClock(_today)),
      joinedRecordsProvider.overrideWith((ref) async => JoinedRecords.none),
      workspaceMembersProvider.overrideWith((ref) async => const []),
      invoicesProvider.overrideWith((ref) async => [_invoice('A', 5000), _invoice('B', 10000)]),
      invoiceMatchesProvider.overrideWith(
        (ref) async => {
          if (onA > 0)
            'A': InvoiceMatch(
              invoiceId: 'A',
              paidCents: onA,
              resolution: 'exact',
              matchedAt: paidOn,
              byName: 'Owner',
            ),
        },
      ),
      invoiceRemindersProvider.overrideWith((ref) async => const {}),
      invoiceTransmissionsProvider.overrideWith((ref) async => const {}),
      dunningHoldsProvider.overrideWith((ref) async => const {}),
      dunningRulesProvider.overrideWith((ref) async => const DunningRules()),
      eventsProvider.overrideWith(
        (ref) async => [
          WorkspaceEvent(
            id: 'evt-1',
            workspaceId: 'ws-1',
            type: EventType.payment,
            action: EventAction.created,
            actorMemberId: 'owner',
            subjectMemberId: 'anna',
            payload: {'amount_cents': received, 'period': '2026-11'},
            status: EventStatus.applied,
            createdAt: paidOn,
          ),
        ],
      ),
      invoicingBusinessProvider.overrideWith(
        (ref) => (
          id: 'ws-1',
          currency: 'EUR',
          country: 'FR',
          dayOf: (DateTime d) => DateTime(d.year, d.month, d.day),
        ),
      ),
      invoiceQueriesProvider.overrideWithValue(money.invoiceQueries),
      memberAccountQueriesProvider.overrideWithValue(
        ledger == null ? money.accountQueries : _Ledger(money, ledger),
      ),
      creditMoveCommandsProvider.overrideWithValue(CreditMoveCommands(_NoMoves())),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

/// A business in which no credit was moved to another customer.
class _NoMoves implements CreditMoveRepository {
  @override
  Future<Set<String>> fetchMovedCreditIds(String workspaceId) async => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The accounts with the answer of the ledger handed in.
class _Ledger extends DemoMemberAccountQueries {
  _Ledger(DemoMoney money, this._answer) : super(money);
  final Future<List<LedgerEntry>> _answer;

  @override
  Future<List<LedgerEntry>> fetchWorkspaceLedger(String workspaceId) => _answer;
}

/// What the screens read of the business once every source answered.
Future<Map<String, Receivable>> _receivables(ProviderContainer container) async {
  container
    ..listen(invoicingReceivablesProvider, (_, _) {})
    ..listen(unassignedMoneyProvider, (_, _) {});
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  return {for (final r in container.read(invoicingReceivablesProvider)!) r.invoiceId: r};
}

void main() {
  test('a payment of 50.00 that paid A leaves B late, in the late list and proposed for a reminder', () async {
    final c = _business(received: 5000, onA: 5000);
    final r = await _receivables(c);
    expect(r['A']!.stage, ReceivableStage.paid);
    final b = r['B']!;
    expect(b.paymentToMatch, isFalse, reason: 'nobody has paid it');
    expect(b.openMinor, 10000);
    expect(invoiceStatusOf(b, _today).kind, InvoiceStatusKind.late);
    expect(owedBucketOf(b, _today), OwedBucket.overdue);
    final holders = c.read(unassignedMoneyProvider).requireValue.holdersAmong([...r.values]);
    expect(holders, isEmpty);
    expect(todoKindOf(b, ReminderMode.byHand, holdsUnassigned: holders), TodoKind.shareReminders);
    final queue = reminderQueueOf([...r.values], _today, ReminderMode.byHand, holdsUnassigned: holders);
    expect([for (final l in queue.lines) l.invoiceId], ['B']);
  });

  test('of a payment of 60.00 of which 50.00 paid A, 10.00 is named for B', () async {
    final c = _business(received: 6000, onA: 5000);
    final r = await _receivables(c);
    expect(r['B']!.paymentToMatch, isTrue);
    c.listen(invoiceEventFactsProvider, (_, _) {});
    final facts = c.read(invoiceEventFactsProvider)(_invoice('B', 10000), null);
    expect(facts.journey.registeredCents, 1000);
  });

  test('a payment no invoice has taken is to match, with all of it', () async {
    final c = _business(received: 6000, onA: 0);
    final r = await _receivables(c);
    expect(r['B']!.paymentToMatch, isTrue);
    expect(c.read(invoiceEventFactsProvider)(_invoice('B', 10000), null).journey.registeredCents, 6000);
  });

  test('while the ledger is not read, what is free is unknown, never zero', () async {
    final answer = Completer<List<LedgerEntry>>();
    final c = _business(received: 6000, onA: 5000, ledger: answer.future);
    await _receivables(c);
    expect(c.read(invoiceEventFactsProvider)(_invoice('B', 10000), null).journey.registeredCents, isNull);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2380 (0650, 0657) -- the Demo journey of undoing a bank match of money in.
//
// The Pézenas owner opens Money > Cash > Bank statements, confirms the three payments
// that carry their invoice's reference, undoes one of them with a reason
// through the real dialog, and then matches the same movement again through
// the real Match action. Read back from the Demo's own repositories: the
// invoice reads open again, the payment credit stays and is the SAME one when
// the movement is matched again, the payment that completed a part-paid
// invoice is undone alone and leaves it part-paid, the ledger never gains or loses a row, the
// timeline gets one applied invoice_payment_reversed event and no payment
// event, and an undoing refused by the books (a closed period) says so in
// words and changes nothing. Everything runs inside the Demo's own container
// over its in-memory repositories: the owner's real repositories are not
// reached.
//
// Then the Demo's split of a receipt and the undoing of one part, by the rules
// and with the codes of the server (pgTAP 958).
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/screens/demo_journeys.dart' show pumpDemo;

/// A bounded settle: a sheet, a dialog and a snackbar arrive within it.
Future<void> _settle(WidgetTester tester) async {
  for (var frame = 0; frame < 15; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Opening a matched movement lists the invoices it paid; the undo is asked for there.
Future<void> _undoOfBreakdown(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('bank-allocations-undo')));
  await _settle(tester);
}

/// A snackbar waits behind the one before it: clear the queue between steps.
void _clearSnackBars(WidgetTester tester) => tester
    .state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
    .clearSnackBars();

void main() {
  testWidgets('journey: undo a bank match of money in, match it again with '
      'the same payment, and a closed period refuses in words', (tester) async {
    final journey = await pumpDemo(tester, openHub: false);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
    );
    final bank = container.read(bankStatementRepositoryProvider)
        as FakeBankStatementRepository;
    final money = journey.fixture.money;
    final events = journey.fixture.events;

    container.read(routerProvider).go('/money/cash');
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('bank-statements-button')));
    await _settle(tester);
    final statement = (await bank.fetchStatements('ws-1'))
        .singleWhere((s) => s.statementRef == 'DEMO-NTFCTN-1');
    await tester.tap(find.byKey(ValueKey('bank-statement-${statement.id}')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('bank-confirm-references')));
    await _settle(tester);
    // #4053 — the matches are shown first, then confirmed.
    await tester.tap(find.byKey(const ValueKey('bank-batch-confirm')));
    await _settle(tester);

    final matched = (await bank.fetchLines(statement.id))
        .where((l) => l.status == BankLineStatus.matched)
        .toList();
    expect(matched, hasLength(3), reason: 'the three payments that name their invoice are matched');
    // The first settles its invoice alone; the other completes a
    // part-paid invoice, so another payment is matched to that invoice.
    bool alone(StoredBankLine l) =>
        money.invoiceMatchesStore[l.invoiceId]!.paidCents == l.amountCents;
    final line = matched.firstWhere(alone);
    final partial = matched.singleWhere((l) => !alone(l));
    final invoiceId = line.invoiceId!;
    final creditBefore = money.invoiceMatchesStore[invoiceId]!.paymentLedgerId;
    final ledgerBefore = money.ledger.length;
    final paymentEventsBefore =
        events.events.where((e) => e.type == EventType.invoicePayment).length;

    // Undone through the real dialog: a blank reason sends nothing.
    await tester.tap(find.byKey(ValueKey('bank-line-tile-${line.id}')));
    await _settle(tester);
    await _undoOfBreakdown(tester);
    await tester.tap(find.byKey(const ValueKey('bank-undo-confirm')));
    await _settle(tester);
    expect(bank.unmatches, isEmpty);
    await tester.enterText(
      find.byKey(const ValueKey('bank-undo-reason')),
      'Paid for the wrong invoice',
    );
    await tester.tap(find.byKey(const ValueKey('bank-undo-confirm')));
    await _settle(tester);

    expect((await bank.fetchLines(statement.id)).firstWhere((l) => l.id == line.id).status,
        BankLineStatus.recorded);
    expect(money.invoiceMatchesStore.containsKey(invoiceId), isFalse,
        reason: 'the invoice reads open again');
    expect(money.ledger.length, ledgerBefore, reason: 'no ledger row added or removed');
    expect(bank.unmatches.values.single.reason, 'Paid for the wrong invoice');
    expect(
      events.events.where((e) => e.type == EventType.invoicePaymentReversed),
      hasLength(1),
    );
    expect(
      events.events.where((e) => e.type == EventType.invoicePayment).length,
      paymentEventsBefore,
      reason: 'the undoing is not read as a payment',
    );

    // Matched again through the real Match action: the same payment.
    await tester.tap(find.byKey(ValueKey('bank-line-tile-${line.id}')));
    await _settle(tester);
    // Beside the movements, as wide as this page is, stands what the chosen one may settle.
    await tester.tap(find.byKey(ValueKey('bank-candidate-$invoiceId')));
    await _settle(tester);
    expect(find.byKey(ValueKey('bank-review-part-$invoiceId')), findsOneWidget, reason: 'it adds up exactly, so it is proposed');
    await tester.tap(find.byKey(const ValueKey('bank-match-confirm')));
    await _settle(tester);
    expect(money.invoiceMatchesStore[invoiceId]!.paymentLedgerId, creditBefore,
        reason: 'the SAME payment credit');
    expect(money.ledger.length, ledgerBefore, reason: 'and no second credit');

    // The payment that completed a part-paid invoice is undone alone: the
    // invoice is part-paid again by what it had before (0657).
    final partialBefore = money.invoiceMatchesStore[partial.invoiceId]!.paidCents;
    _clearSnackBars(tester);
    await tester.tap(find.byKey(ValueKey('bank-line-tile-${partial.id}')));
    await _settle(tester);
    await _undoOfBreakdown(tester);
    await tester.enterText(
      find.byKey(const ValueKey('bank-undo-reason')),
      'Wrong invoice',
    );
    await tester.tap(find.byKey(const ValueKey('bank-undo-confirm')));
    await _settle(tester);
    final left = money.invoiceMatchesStore[partial.invoiceId]!;
    expect(left.paidCents, partialBefore - partial.amountCents,
        reason: 'the earlier part payment stays');
    expect(left.resolution, 'under_accepted', reason: 'part-paid again');
    expect(
      (await bank.fetchLines(statement.id)).singleWhere((l) => l.id == partial.id).status,
      BankLineStatus.recorded,
    );

    // The books are closed over the payment matched again: refused, in words.
    bank.booksClosedThrough = DateTime(2999);
    _clearSnackBars(tester);
    await tester.tap(find.byKey(ValueKey('bank-line-tile-${line.id}')));
    await _settle(tester);
    await _undoOfBreakdown(tester);
    await tester.enterText(
      find.byKey(const ValueKey('bank-undo-reason')),
      'Too late',
    );
    await tester.tap(find.byKey(const ValueKey('bank-undo-confirm')));
    await _settle(tester);
    expect(find.textContaining('closed period'), findsOneWidget);
    expect(money.invoiceMatchesStore.containsKey(invoiceId), isTrue,
        reason: 'refused: nothing changed');
    expect(bank.unmatches, hasLength(2),
        reason: 'the two undoings, and not the refused one, are on record');
  });

  group('a receipt split over invoices', _splits);
}

/// An open invoice [number] of [total] cents of customer [memberId].
Invoice _invoice(String number, int total, {String memberId = 'm1'}) => Invoice(
  id: number,
  workspaceId: 'ws-1',
  memberId: memberId,
  number: number,
  issuedAt: DateTime.utc(2026, 10, 2),
  title: number,
  lines: const [],
  totalCents: total,
  currency: 'EUR',
  memberName: 'Demo Member',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Space',
  signature: '',
);

/// The two commands on the Demo's repository, over movements in of 150.00, 200.00 and 30.00 and one out.
void _splits() {
  late DemoMoney money;
  late FakeBankStatementRepository bank;
  late List<StoredBankLine> lines;
  var request = 0;

  setUp(() async {
    money = DemoMoney()
      ..invoices.addAll([
        _invoice('A', 10000),
        _invoice('B', 5000),
        _invoice('C', 9000),
        _invoice('OTHER', 5000, memberId: 'm2'),
      ]);
    bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 10, 26));
    final result = await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          for (final (i, cents) in const [15000, 20000, 3000, -5000].indexed)
            BankLine(
              position: i + 1,
              bookingDate: DateTime.utc(2026, 10, 20),
              valueDate: DateTime.utc(2026, 10, 21),
              amountCents: cents,
              currency: 'EUR',
              transactionId: 'T$i',
            ),
        ],
      ),
      sourceSha256: 'd' * 64,
      fileName: 'm.xml',
    );
    lines = await bank.fetchLines(result.statementId);
  });

  /// Movement [i] as it reads now: each part "number amount", then the credit left.
  Future<String> says(int i) async {
    final all = [for (final s in await bank.fetchStatements('ws-1')) ...await bank.fetchLines(s.id)];
    final line = all.singleWhere((l) => l.id == lines[i].id);
    return [for (final a in line.allocations) '${a.number} ${a.amountCents}', 'left ${line.creditLeftCents}'].join(', ');
  }

  /// Splits movement [i] over [parts]: the invoice, the amount and the amount due that was seen.
  Future<BankLineStatus?> split(int i, List<(String, int, int)> parts, {String? id}) => bank.allocateLine(
    lines[i].id,
    parts: [for (final (invoice, cents, due) in parts) (invoiceId: invoice, amountCents: cents, dueCents: due)],
    note: '',
    requestId: id ?? 'r${request++}',
  );

  Future<BankLineStatus?> undo(int i, String invoice, {String? id, String reason = 'wrong invoice'}) =>
      bank.unallocateLine(lines[i].id, invoiceId: invoice, reason: reason, requestId: id ?? 'r${request++}');

  /// The code [act] is refused with, once it is sure that nothing was written.
  Future<String?> refused(Future<Object?> Function() act) async {
    String state() => '${money.ledger.length} ${money.usedPaymentCents} ${bank.paymentsByLine} ${bank.unmatches.length} '
        '${[for (final e in money.invoiceMatchesStore.entries) '${e.key} ${e.value.paidCents}']}';
    final before = state();
    String? code;
    try {
      await act();
    } on PostgrestException catch (e) {
      code = e.code;
    }
    expect(state(), before, reason: 'a refusal writes nothing');
    return code;
  }

  test('two invoices in one step; the same request answers the same; one part is undone and the other stays', () async {
    const both = [('A', 10000, 10000), ('B', 5000, 5000)];
    expect(await split(0, both, id: 's'), BankLineStatus.matched);
    expect(await says(0), 'A 10000, B 5000, left 0');
    expect(await split(0, both, id: 's'), BankLineStatus.matched);
    expect(money.ledger, hasLength(1), reason: 'one receipt is one ledger credit, also when the request is repeated');
    expect(await refused(() => split(0, [('A', 10000, 10000)], id: 's')), DkCode.dkg30);

    expect(await undo(0, 'B', id: 'u'), BankLineStatus.recorded);
    expect(await undo(0, 'B', id: 'u'), BankLineStatus.recorded);
    expect(await says(0), 'A 10000, left 5000');
    expect(bank.unmatches, hasLength(1), reason: 'one record of the undoing');
    expect(await refused(() => undo(0, 'A', id: 'u')), DkCode.dkg30);
    expect(await refused(() => undo(0, 'B')), DkCode.dkb01);
    expect(await refused(() => undo(0, 'A', reason: ' ')), DkCode.dkb02);
    // The undoing of the whole movement goes on from there.
    expect(await bank.unmatchIn(lines[0].id, reason: 'wrong', requestId: 'w'), BankLineStatus.recorded);
    expect(await says(0), 'left 15000');
  });

  test('what an earlier match left is given to another invoice, from the credit it made', () async {
    await bank.matchLine(lines[0].id, invoiceId: 'A', resolution: MatchResolution.overCreditNote, note: '');
    final entries = money.ledger.length;
    expect(await split(0, [('B', 5000, 5000)]), BankLineStatus.matched);
    expect(await says(0), 'A 10000, B 5000, left 0');
    expect(money.ledger, hasLength(entries));
    expect(await refused(() => undo(0, 'A')), DkCode.dkb04);
    expect(await undo(0, 'B'), BankLineStatus.matched);
    expect(await says(0), 'A 10000, left 5000');
  });

  test('a part paid from the receipt and from its credit is undone whole', () async {
    await split(0, [('B', 5000, 5000)]);
    money.invoices.add(_invoice('H', 6000));
    await bank.matchLine(lines[0].id, invoiceId: 'H', resolution: MatchResolution.overCreditNote, note: '');
    await undo(0, 'B');
    expect(await split(0, [('C', 9000, 9000)]), BankLineStatus.matched);
    expect(await says(0), endsWith('left 0'));
    expect(await undo(0, 'C'), BankLineStatus.recorded);
    expect(await says(0), 'H 6000, left 9000');
  });

  test('every refusal carries its code and writes nothing', () async {
    expect(await refused(() => split(2, [('B', 5000, 5000)])), DkCode.dkb02, reason: 'more than is left');
    expect(await refused(() => split(1, [('B', 5001, 5000)])), DkCode.dkb02, reason: 'more than is due');
    expect(await refused(() => split(1, [('B', 1, 5000), ('B', 2, 5000)])), DkCode.dkb02, reason: 'an invoice twice');
    expect(await refused(() => split(1, const [])), DkCode.dkb02, reason: 'no part');
    expect(await refused(() => split(1, [('B', 0, 5000)])), DkCode.dkb02, reason: 'a part of zero');
    expect(await refused(() => split(3, [('B', 5000, 5000)])), DkCode.dkb02, reason: 'money out');
    expect(await refused(() => split(1, [('B', 4000, 4000)])), DkCode.dk409, reason: 'the amount due is not the one seen');
    // Two people on one invoice: the first gives it 60.00, the second still sees 90.00 due.
    await split(1, [('C', 6000, 9000)]);
    expect(await refused(() => split(2, [('C', 3000, 9000)])), DkCode.dk409);
    expect(await split(2, [('C', 3000, 3000)]), BankLineStatus.matched);
    expect(await refused(() => split(1, [('OTHER', 1, 5000)])), DkCode.dkb04, reason: 'the receipt has its customer');
    expect(await says(1), 'C 6000, left 14000', reason: 'the rest stays on the receipt');
  });

  test('with a rule for payments the parts await their approval', () async {
    money.matchPolicyConfigured = true;
    expect(await split(0, [('A', 10000, 10000), ('B', 1000, 5000)]), BankLineStatus.pending);
    expect(await refused(() => undo(0, 'A')), DkCode.dkb01);
    expect(await refused(() => split(0, [('C', 1000, 9000)])), DkCode.dkb01);
  });
}

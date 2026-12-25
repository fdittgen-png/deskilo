// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5136 checkpoint 4a -- two more ends of a bank line and their undo, on the
// bank's work list over the Demo's repository (the server's rules: pgTAP 853).
// L3: money in becomes a customer's payment with no invoice yet through the
// match task and the customer's dialog; it reads as that customer's payment
// to assign in Invoices, leaves the bank's count (decision 7), and is taken
// back with a reason: the line is open again and the payment gone; a payment
// assigned to an invoice since is refused. L5: money out pays an open bill,
// suggested by the supplier's IBAN or name; the bill is paid; the undo may
// reverse that payment (the bill open again) or unlink the line alone (the
// payment stays, reported as made, a candidate again). Refusals and replays
// beside every success.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_line_ends.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/bank_import_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_payer_dialog.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_recorded_dialog.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// One open bill of 120.00 that a test pays and reverses, as the purchases would.
class _Bills implements DemoBankBills {
  static const supplier = 'Imprimerie Nord';
  int remaining = 12000;
  int revision = 1;
  final paid = <String, int>{};

  @override
  List<BillCandidate> openBills(String currency) => [
    if (currency == 'EUR' && remaining > 0)
      BillCandidate(
        obligationId: 'bill-1',
        revision: revision,
        supplier: supplier,
        reference: 'INV-77',
        amountCents: 12000,
        remainingCents: remaining,
      ),
  ];

  @override
  Future<String> pay(
    BillCandidate bill, {
    required int cents,
    required DateTime paidOn,
    required String requestId,
    required String reference,
  }) async {
    if (bill.revision != revision) throw StateError('stale revision');
    if (cents > remaining) throw StateError('the amount exceeds what remains of the payable');
    remaining -= cents;
    revision++;
    paid['alloc-$revision'] = cents;
    return 'alloc-$revision';
  }

  @override
  Future<void> reverse(String allocationId, {required String reason, required String requestId}) async {
    remaining += paid.remove(allocationId)!;
    revision++;
  }
}

const _customer = Member(
  id: 'member-7',
  workspaceId: 'ws-1',
  userId: 'user-7',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
);

void main() {
  late DemoMoney money;
  late FakeBankStatementRepository bank;
  late String statementId;

  BankLine line(int n, int cents, {String payer = '', String currency = 'EUR'}) => BankLine(
    position: n,
    bookingDate: DateTime.utc(2026, 10, 20),
    valueDate: DateTime.utc(2026, 10, 21),
    amountCents: cents,
    currency: currency,
    transactionId: 'T$n',
    counterpartyName: payer,
    remittance: 'Line $n',
  );

  setUp(() async {
    money = DemoMoney();
    bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 10, 26))..bills = _Bills();
    statementId = (await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [line(1, 25000, payer: 'Studio Lumen'), line(2, -12000, payer: 'IMPRIMERIE NORD'), line(3, -20000)],
      ),
      sourceSha256: 'e' * 64,
      fileName: 'ends.xml',
    )).statementId;
  });

  Future<StoredBankLine> lineAt(int position) async =>
      (await bank.fetchLines(statementId)).firstWhere((l) => l.position == position);

  group('the domain', () {
    test('a bill is suggested by the IBAN, else by the name, only when it pays exactly what remains', () {
      BillCandidate bill(String id, {int remaining = 12000, bool iban = false, String supplier = 'Nord'}) =>
          BillCandidate(
            obligationId: id,
            revision: 1,
            supplier: supplier,
            amountCents: 12000,
            remainingCents: remaining,
            ibanMatches: iban,
          );
      expect(suggestedBill([bill('a', iban: true), bill('b')], amountCents: -12000, counterpartyName: '')?.bill.obligationId, 'a');
      expect(suggestedBill([bill('a'), bill('b', supplier: 'Sud')], amountCents: -12000, counterpartyName: 'nord')?.basis,
          BillMatchBasis.name);
      expect(suggestedBill([bill('a'), bill('b')], amountCents: -12000, counterpartyName: 'Nord'), isNull,
          reason: 'two bills of the same supplier and amount: the person picks');
      expect(suggestedBill([bill('a', remaining: 15000, iban: true)], amountCents: -12000, counterpartyName: 'Nord'), isNull,
          reason: 'a part payment is never suggested');
    });

    test('a line reads its customer, its bills and whether it pays a bill; recorded is no longer the bank\'s', () {
      final l = StoredBankLine.fromJson({
        'id': 'l1', 'position': 1, 'booking_date': '2026-10-20', 'value_date': '2026-10-21',
        'amount_cents': 25000, 'currency': 'EUR', 'status': 'recorded',
        'payment_member_id': 'member-7', 'payment_member_name': 'Ada', 'bill_payment': false,
        'bill_candidates': [
          {'id': 'b1', 'revision': 2, 'supplier': 'Nord', 'reference': 'INV-1', 'due_on': '2026-11-01',
           'amount_cents': 12000, 'remaining_cents': 8000, 'iban_matches': true},
        ],
      })!;
      expect(l.isCustomerPayment, isTrue);
      expect(l.paymentMemberName, 'Ada');
      expect(l.billCandidates.single.remainingCents, 8000);
      expect(l.billCandidates.single.dueOn, DateTime.utc(2026, 11));
      expect(BankLineStatus.recorded.isOpen, isFalse);
      expect(BankLineStatus.review.isOpen, isTrue);
      // A server before 4a sends none of the new keys.
      final old = StoredBankLine.fromJson({
        'id': 'l2', 'position': 2, 'booking_date': '2026-10-20', 'value_date': '2026-10-21',
        'amount_cents': -100, 'currency': 'EUR', 'status': 'open',
      })!;
      expect(old.billCandidates, isEmpty);
      expect(old.billPayment, isFalse);
    });
  });

  group('the commands, over the Demo', () {
    test('L3: taken as a customer\'s payment, once; it leaves the bank\'s count; taken back with a reason', () async {
      final commands = BankImportCommands(bank);
      expect(await commands.takeAsPayment(await lineAt(2), memberId: 'member-7', requestId: 'r0'), isNull,
          reason: 'money out is no customer\'s payment: nothing is sent');
      expect(await commands.takeAsPayment(await lineAt(1), memberId: 'member-7', requestId: 'r1'), BankLineStatus.recorded);
      expect(await bank.takeAsPayment((await lineAt(1)).id, memberId: 'member-7', requestId: 'r1'), BankLineStatus.recorded,
          reason: 'the same request answers the same');
      expect(money.ledger.where((e) => e.memberId == 'member-7'), hasLength(1));
      await expectLater(bank.takeAsPayment((await lineAt(1)).id, memberId: 'member-7', requestId: 'r2'),
          throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkb01)));
      expect((await lineAt(1)).isCustomerPayment, isTrue);
      expect((await bank.fetchStatements('ws-1')).single.openCount, 2, reason: 'decision 7: the two lines out only');

      expect(await commands.unmatchIn(await lineAt(1), reason: ' ', requestId: 'u0'), isNull, reason: 'no reason, nothing sent');
      expect(await commands.unmatchIn(await lineAt(1), reason: 'not this customer', requestId: 'u1'), BankLineStatus.open);
      expect(money.ledger.where((e) => e.memberId == 'member-7'), isEmpty);
      expect(bank.takenBack['u1']?.reason, 'not this customer');
      expect((await lineAt(1)).paymentMemberId, isNull);
    });

    test('L3 undo: a payment an invoice took since is refused', () async {
      await bank.takeAsPayment((await lineAt(1)).id, memberId: 'member-7', requestId: 'r1');
      money.usePayment(money.ledger.single.id, 10000);
      await expectLater(bank.unmatchIn((await lineAt(1)).id, reason: 'wrong', requestId: 'u1'),
          throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkb04)));
      expect((await lineAt(1)).status, BankLineStatus.recorded);
    });

    test('L5: the line pays the bill; the undo reverses it, or unlinks the line alone', () async {
      final bills = bank.bills! as _Bills;
      final commands = BankImportCommands(bank);
      final out = await lineAt(2);
      expect(out.billCandidates.single.reference, 'INV-77');
      expect((await lineAt(3)).billCandidates.single.remainingCents, 12000,
          reason: '#5202: more than what remains of the bill is offered it too, to pay it exactly');
      expect(await commands.payBill(await lineAt(1), bill: out.billCandidates.single, requestId: 'p0'), isNull,
          reason: 'money in pays no bill: nothing is sent');
      expect(await commands.payBill(out, bill: out.billCandidates.single, requestId: 'p1'), BankLineStatus.reconciled);
      expect(await bank.payBill(out.id, bill: out.billCandidates.single, requestId: 'p1'), BankLineStatus.reconciled,
          reason: 'the same request answers the same');
      expect(bills.remaining, 0);
      final paid = await lineAt(2);
      expect(paid.billPayment, isTrue);

      expect(await commands.reverseBillPayment(paid, reason: 'wrong bill', requestId: 'v1'), BankLineStatus.open);
      expect(bills.remaining, 12000, reason: 'the bill is open again');

      final again = await lineAt(2);
      await commands.payBill(again, bill: again.billCandidates.single, requestId: 'p2');
      expect(await commands.unreconcileOut(await lineAt(2), reason: 'other line', requestId: 'w1'), BankLineStatus.open);
      expect(bills.remaining, 0, reason: 'the link alone is undone: the bill stays paid');
      expect((await lineAt(2)).outgoingCandidates.single.amountCents, 12000,
          reason: 'its payment, reported as made, may be reconciled again');
      await expectLater(bank.reverseBillPayment((await lineAt(2)).id, reason: 'x', requestId: 'v2'),
          throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkb02)));
    });
  });

  group('on the work list', () {
    Future<void> pump(WidgetTester tester, {List<BillingParty> parties = const []}) async {
      tester.view.physicalSize = const Size(1200, 3000);
      addTearDown(tester.view.resetPhysicalSize);
      final statement = (await bank.fetchStatements('ws-1')).single;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bankStatementRepositoryProvider.overrideWithValue(bank),
            invoicesProvider.overrideWith((ref) async => const []),
            invoiceMatchesProvider.overrideWith((ref) async => const {}),
            workspaceMembersProvider.overrideWith((ref) async => const [_customer]),
            memberNamesProvider.overrideWith((ref) async => {'member-7': 'Studio Lumen'}),
            billingCustomersReadableProvider.overrideWithValue(parties.isNotEmpty),
            billingCustomersProvider.overrideWith((ref, workspaceId) async => parties),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(
              body: BankLinesView(workspaceId: 'ws-1', statement: statement, canMatch: true, canReconcile: true),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    /// Taps [what] and waits until the page stands still.
    Future<void> press(WidgetTester tester, Finder what) async {
      await tester.tap(what);
      await tester.pumpAndSettle();
    }

    Future<void> tapLine(WidgetTester tester, int position) async => press(tester, find.byKey(ValueKey('bank-line-tile-${(await lineAt(position)).id}')));

    testWidgets('a customer who is no member is found by name beside a similar one, and gets the payment', (tester) async {
      await pump(
        tester,
        parties: const [
          BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Studio Lumière')),
          BillingParty(subjectId: 'c-2', revision: 1, draft: BillingPartyDraft(company: 'Atelier Nord')),
        ],
      );
      bank.memberName = (id) => id == 'c-1' ? 'Studio Lumière' : '';
      await tapLine(tester, 1);
      await press(tester, find.byKey(const ValueKey('bank-not-invoice')));
      await press(tester, find.byKey(const ValueKey('bank-match-as-payment')));
      await tester.enterText(find.byKey(const ValueKey('bank-payer-search')), 'studio lum');
      await tester.pump();
      expect(find.byKey(const ValueKey('bank-payer-c-2')), findsNothing);
      expect(find.byKey(const ValueKey('bank-payer-member-7')), findsOneWidget, reason: 'the similar name is a row of its own');
      await press(tester, find.byKey(const ValueKey('bank-payer-c-1')));
      await press(tester, find.byKey(const ValueKey('bank-payer-confirm')));
      final line = await lineAt(1);
      expect((line.status, line.paymentMemberId), (BankLineStatus.recorded, 'c-1'));
      expect(money.ledger.single.memberId, 'c-1');
      expect(find.textContaining("Studio Lumière's payment, to assign in Invoices"), findsOneWidget);
    });

    testWidgets('money in becomes the customer\'s payment, then is taken back', (tester) async {
      await pump(tester);
      await tapLine(tester, 1);
      await tester.tap(find.byKey(const ValueKey('bank-not-invoice')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.byKey(const ValueKey('bank-match-as-payment')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-payer-confirm')));
      await tester.pumpAndSettle();
      expect(find.text('Choose the customer.'), findsOneWidget, reason: 'nothing is sent without a customer');
      await tester.tap(find.text('Studio Lumen').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-payer-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).status, BankLineStatus.recorded);
      expect(find.textContaining("Studio Lumen's payment, to assign in Invoices"), findsOneWidget);

      await tapLine(tester, 1);
      await tester.tap(find.byKey(const ValueKey('bank-recorded-take-back')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('bank-undo-reason')), 'not this customer');
      await tester.tap(find.byKey(const ValueKey('bank-undo-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).status, BankLineStatus.open);
      expect(money.ledger, isEmpty);
    });

    testWidgets('money out pays the suggested bill, and its undo reverses the payment', (tester) async {
      await pump(tester);
      await tapLine(tester, 2);
      expect(find.textContaining("suggested: the supplier's name"), findsOneWidget);
      // The amount and the name propose it; only its number in the text ticks it.
      await press(tester, find.textContaining("suggested: the supplier's name"));
      await tester.tap(find.byKey(const ValueKey('bank-out-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(2)).status, BankLineStatus.reconciled);
      expect((bank.bills! as _Bills).remaining, 0);

      await tapLine(tester, 2);
      await tester.tap(find.byKey(const ValueKey('bank-undo-reverse-bill')));
      await tester.enterText(find.byKey(const ValueKey('bank-undo-reason')), 'wrong bill');
      await tester.tap(find.byKey(const ValueKey('bank-undo-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(2)).status, BankLineStatus.open);
      expect((bank.bills! as _Bills).remaining, 12000);
    });
  });

  group('the dialogs of a customer\'s payment', () {
    Future<void> host(WidgetTester tester, Future<Object?> Function(BuildContext) open, List<Object?> answers) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workspaceMembersProvider.overrideWith((ref) async => const [_customer]),
            memberNamesProvider.overrideWith((ref) async => {'member-7': 'Studio Lumen'}),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Builder(
              builder: (context) => TextButton(
                onPressed: () async => answers.add(await open(context)),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    testWidgets('the customer\'s dialog answers nothing when cancelled', (tester) async {
      final answers = <Object?>[];
      await host(tester, showBankPayerDialog, answers);
      await tester.tap(find.byKey(const ValueKey('bank-payer-cancel')));
      await tester.pumpAndSettle();
      expect(answers, [null]);
    });

    testWidgets('a waiting payment goes to Invoices, is matched here or is taken back', (tester) async {
      final answers = <Object?>[];
      final line = StoredBankLine.fromJson({
        'id': 'l1', 'position': 1, 'booking_date': '2026-10-20', 'value_date': '2026-10-21',
        'amount_cents': 25000, 'currency': 'EUR', 'status': 'recorded',
      })!;
      await host(tester, (context) => showBankRecordedDialog(context, line: line, name: 'Studio Lumen'), answers);
      expect(find.textContaining('Studio Lumen'), findsWidgets);
      await tester.tap(find.byKey(const ValueKey('bank-recorded-match')));
      await tester.pumpAndSettle();
      expect(answers, [BankRecordedNext.match]);
    });
  });
}

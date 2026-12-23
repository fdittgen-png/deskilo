// SPDX-License-Identifier: AGPL-3.0-or-later
//
// BK1 of #5136 -- two more ends of a bank line and their undo, on the bank's
// work list over the Demo's repository (the server's rules: pgTAP 858).
// #5213: money in is attached to a payment a customer declared and the
// business confirmed, of its amount: offered before any invoice, chosen for
// the person when it is the only one, never when two fit; the line reads
// matched, books nothing new, leaves the bank's count, and is detached with a
// reason. #5204: money out is the refund paid on a credit note refunded for its
// amount: the line names the credit note and is reopened with a reason.
// Refusals and replays beside every success.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/bank_import_commands.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/money_workspace_seam.dart' show memberNamesProvider;
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

Matcher _refused(String code) => throwsA(isA<PostgrestException>().having((e) => e.code, 'code', code));

Invoice _creditNote(String number, int total) => Invoice(
  id: 'id-$number',
  workspaceId: 'ws-1',
  memberId: 'm1',
  number: number,
  issuedAt: DateTime.utc(2026, 10, 2),
  title: number,
  lines: const [],
  totalCents: total,
  currency: 'EUR',
  memberName: 'Ada Lindqvist',
  memberAddress: '',
  workspaceName: 'Space',
  workspaceAddress: '',
  issuerName: 'Space',
  signature: '',
);

void main() {
  late DemoMoney money;
  late FakeBankStatementRepository bank;
  late String statementId;

  BankLine line(int n, int cents, {String payer = ''}) => BankLine(
    position: n,
    bookingDate: DateTime.utc(2026, 10, 20),
    valueDate: DateTime.utc(2026, 10, 21),
    amountCents: cents,
    currency: 'EUR',
    transactionId: 'T$n',
    counterpartyName: payer,
    remittance: 'Line $n',
  );

  DeclaredPayment declared(String id, int cents) => DeclaredPayment(
    id: id,
    memberId: 'm-$id',
    payer: 'Atelier $id',
    amountCents: cents,
    paidOn: DateTime.utc(2026, 10, 19),
    invoiceNumbers: const ['DP-1', 'DP-2', 'DP-3'],
  );

  setUp(() async {
    money = DemoMoney();
    money.invoices
      ..add(_creditNote('CN-1', -8000))
      ..add(_creditNote('CN-2', -5000));
    money.invoiceMatchesStore['id-CN-1'] = InvoiceMatch(
      invoiceId: 'id-CN-1',
      paidCents: 8000,
      resolution: 'refunded',
      matchedAt: DateTime.utc(2026, 10, 15),
    );
    money.invoiceMatchesStore['id-CN-2'] = InvoiceMatch(
      invoiceId: 'id-CN-2',
      paidCents: 5000,
      resolution: 'refunded',
      status: 'pending',
      matchedAt: DateTime.utc(2026, 10, 15),
    );
    bank = FakeBankStatementRepository(money: money, today: DateTime.utc(2026, 10, 26));
    bank.declaredPayments.add((payment: declared('a', 125000), currency: 'EUR'));
    statementId = (await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          line(1, 125000, payer: 'Atelier a'),
          line(2, 125000),
          line(3, 124000),
          line(4, -8000, payer: 'Ada Lindqvist'),
          line(5, -7900),
          line(6, -5000),
        ],
      ),
      sourceSha256: 'e' * 64,
      fileName: 'links.xml',
    )).statementId;
  });

  Future<StoredBankLine> lineAt(int position) async =>
      (await bank.fetchLines(statementId)).firstWhere((l) => l.position == position);

  group('the domain', () {
    test('a line reads its declared payment, its candidates and its refund', () {
      final attached = StoredBankLine.fromJson({
        'id': 'l1', 'position': 1, 'booking_date': '2026-10-20', 'value_date': '2026-10-21',
        'amount_cents': 125000, 'currency': 'EUR', 'status': 'matched',
        'declared_payment': {
          'id': 'c1', 'member_id': 'm1', 'payer': 'Atelier Nord', 'amount_cents': 125000, 'paid_on': '2026-10-19',
          'invoice_numbers': ['DP-1', 'DP-2', 'DP-3'],
        },
      })!;
      expect(attached.declaredPayment?.invoiceNumbers, ['DP-1', 'DP-2', 'DP-3']);
      expect(attached.declaredPayment?.paidOn, DateTime.utc(2026, 10, 19));
      expect(attached.isRefund, isFalse);
      final open = StoredBankLine.fromJson({
        'id': 'l2', 'position': 2, 'booking_date': '2026-10-20', 'value_date': '2026-10-21',
        'amount_cents': -8000, 'currency': 'EUR', 'status': 'open',
        'refund_candidates': [
          {'id': 'cn1', 'number': 'CN-1', 'customer': 'Ada', 'amount_cents': 8000, 'refunded_on': '2026-10-15'},
        ],
      })!;
      expect(open.refundCandidates.single.number, 'CN-1');
      expect(open.declaredCandidates, isEmpty, reason: 'a server before BK1 sends none');
      final refund = StoredBankLine.fromJson({
        'id': 'l3', 'position': 3, 'booking_date': '2026-10-20', 'value_date': '2026-10-21',
        'amount_cents': -8000, 'currency': 'EUR', 'status': 'reconciled', 'invoice_id': 'cn1', 'invoice_number': 'CN-1',
      })!;
      expect(refund.isRefund, isTrue);
    });
  });

  group('the commands, over the Demo', () {
    test('#5213: attached once to the declared payment of its amount; detached with a reason', () async {
      final commands = BankImportCommands(bank);
      final first = await lineAt(1);
      expect(first.declaredCandidates.map((p) => p.id), ['a']);
      expect((await lineAt(3)).declaredCandidates, isEmpty, reason: 'a line of 1,240.00 has none');
      expect(await commands.attachDeclared(await lineAt(3), payment: declared('a', 125000), requestId: 'x0'), isNull,
          reason: 'another amount: nothing is sent');
      await expectLater(bank.attachDeclared((await lineAt(3)).id, paymentLedgerId: 'a', requestId: 'x1'),
          _refused(DkCode.dkb02));
      expect(await commands.attachDeclared(first, payment: first.declaredCandidates.single, requestId: 'r1'),
          BankLineStatus.matched);
      expect(await bank.attachDeclared(first.id, paymentLedgerId: 'a', requestId: 'r1'), BankLineStatus.matched,
          reason: 'the same request answers the same');
      await expectLater(bank.attachDeclared((await lineAt(2)).id, paymentLedgerId: 'a', requestId: 'r1'),
          _refused(DkCode.dkg30));
      await expectLater(bank.attachDeclared((await lineAt(2)).id, paymentLedgerId: 'a', requestId: 'r2'),
          _refused(DkCode.dkb01));
      expect((await lineAt(2)).declaredCandidates, isEmpty, reason: 'the payment is held by line 1');
      expect(money.ledger, isEmpty, reason: 'no second credit');
      expect((await bank.fetchStatements('ws-1')).single.openCount, 5, reason: 'the attached line is decided');

      expect(await commands.unmatchIn(await lineAt(1), reason: ' ', requestId: 'd0'), isNull);
      expect(await commands.unmatchIn(await lineAt(1), reason: 'wrong line', requestId: 'd1'), BankLineStatus.open);
      expect(bank.unlinks['d1']?.reason, 'wrong line');
      expect((await lineAt(1)).declaredPayment, isNull);
      final second = await lineAt(2);
      expect(await commands.attachDeclared(second, payment: second.declaredCandidates.single, requestId: 'r3'),
          BankLineStatus.matched, reason: 'detached, the payment may be attached to another line');
    });

    test('#5204: the refund of its amount, confirmed, paid back once; reopened with a reason', () async {
      final commands = BankImportCommands(bank);
      final refundLine = await lineAt(4);
      expect(refundLine.refundCandidates.map((r) => r.number), ['CN-1'], reason: 'not the refund awaiting validation');
      expect((await lineAt(6)).refundCandidates, isEmpty, reason: 'CN-2 still awaits its validation');
      expect((await lineAt(5)).refundCandidates, isEmpty, reason: 'a line of -79.00 has none');
      await expectLater(bank.reconcileRefund((await lineAt(5)).id, invoiceId: 'id-CN-1', requestId: 'x1'),
          _refused(DkCode.dkb02));
      await expectLater(bank.reconcileRefund((await lineAt(1)).id, invoiceId: 'id-CN-1', requestId: 'x2'),
          _refused(DkCode.dkb02));
      expect(await commands.reconcileRefund(refundLine, refund: refundLine.refundCandidates.single, requestId: 'f1'),
          BankLineStatus.reconciled);
      final reconciled = await lineAt(4);
      expect(reconciled.isRefund, isTrue);
      expect(reconciled.invoiceNumber, 'CN-1');
      expect(await bank.reconcileRefund(refundLine.id, invoiceId: 'id-CN-1', requestId: 'f1'), BankLineStatus.reconciled,
          reason: 'the same request answers the same');
      await expectLater(bank.reconcileRefund((await lineAt(5)).id, invoiceId: 'id-CN-1', requestId: 'f2'),
          _refused(DkCode.dkb01));

      expect(await commands.unreconcileRefund(reconciled, reason: ' ', requestId: 'u0'), isNull);
      expect(await commands.unreconcileRefund(await lineAt(4), reason: 'another transfer', requestId: 'u2'),
          BankLineStatus.open);
      expect((await lineAt(4)).invoiceId, isNull);
      expect(money.invoiceMatchesStore['id-CN-1']?.resolution, 'refunded', reason: 'the refund stays recorded');
    });
  });

  group('on the work list', () {
    Future<void> pump(WidgetTester tester) async {
      tester.view.physicalSize = const Size(1200, 3000);
      addTearDown(tester.view.resetPhysicalSize);
      final statement = (await bank.fetchStatements('ws-1')).single;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bankStatementRepositoryProvider.overrideWithValue(bank),
            invoicesProvider.overrideWith((ref) async => const []),
            invoiceMatchesProvider.overrideWith((ref) async => const {}),
            memberNamesProvider.overrideWith((ref) async => const {}),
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

    Future<void> tapLine(WidgetTester tester, int position) async {
      await tester.tap(find.byKey(ValueKey('bank-line-tile-${(await lineAt(position)).id}')));
      await tester.pumpAndSettle();
    }

    testWidgets('#5213: the one declared payment is shown first and chosen; attached, then detached', (tester) async {
      await pump(tester);
      await tapLine(tester, 1);
      expect(find.text('Payments the customer declared'), findsOneWidget);
      expect(find.textContaining('3 invoices'), findsOneWidget);
      expect(find.textContaining('Oct 19, 2026'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bank-match-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).status, BankLineStatus.matched);
      expect(find.textContaining('Declared payment of Atelier a · 3 invoices'), findsOneWidget);

      await tapLine(tester, 1);
      expect(find.text('Detach from the declared payment?'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('bank-undo-reason')), 'wrong line');
      await tester.tap(find.byKey(const ValueKey('bank-undo-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).status, BankLineStatus.open);
    });

    testWidgets('#5213: two declared payments of one amount are both shown and neither is chosen', (tester) async {
      bank.declaredPayments.add((payment: declared('b', 125000), currency: 'EUR'));
      await pump(tester);
      await tapLine(tester, 1);
      expect(find.byKey(const ValueKey('bank-match-declared-a')), findsOneWidget);
      expect(find.byKey(const ValueKey('bank-match-declared-b')), findsOneWidget);
      expect(find.byKey(const ValueKey('bank-match-confirm')), findsNothing, reason: 'nothing is chosen yet');
      await tester.tap(find.byKey(const ValueKey('bank-match-declared-b')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-match-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(1)).declaredPayment?.id, 'b');
    });

    testWidgets('#5204: money out is the refund of a credit note, then reopened', (tester) async {
      await pump(tester);
      await tapLine(tester, 4);
      expect(find.text('Refunds paid on credit notes'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('bank-out-confirm'))).onPressed, isNull,
          reason: 'a refund is never chosen for the person');
      await tester.tap(find.byKey(const ValueKey('bank-out-refund-id-CN-1')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bank-out-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(4)).isRefund, isTrue);
      // The page says it too, so the movement itself is asked.
      expect(find.descendant(of: find.byType(BankLinesView), matching: find.textContaining('Refund of credit note CN-1')), findsOneWidget);

      await tapLine(tester, 4);
      expect(find.textContaining('The refund of the credit note stays recorded'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('bank-undo-reason')), 'another transfer');
      await tester.tap(find.byKey(const ValueKey('bank-undo-confirm')));
      await tester.pumpAndSettle();
      expect((await lineAt(4)).status, BankLineStatus.open);
    });
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A bank statement line says where its money went: 150.00 received, 100.00 on
// one invoice and, through the credit note that match made, 50.00 on another.
// The line's status counts both, opening it lists them before any undo, and
// the undo is a button of its own. A server that does not send the parts
// leaves the line as it was. The sheet that allocates a credit names both its
// days. The server's rules: pgTAP 957.
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/invoicing/assign_payment_days.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_reads.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_allocations_dialog.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// An open invoice of the one customer.
Invoice _invoice(String number, int total) => Invoice(
  id: 'id-$number',
  workspaceId: 'ws-1',
  memberId: 'm1',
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

/// The Demo's bank answering as a server before the parts were sent.
class _OldServer extends FakeBankStatementRepository {
  _OldServer({required super.money, required super.today});

  @override
  Future<List<StoredBankLine>> fetchLines(String statementId) async => [
    for (final l in await super.fetchLines(statementId)) l.copyWith(allocated: (parts: const [], creditLeft: null)),
  ];
}

/// The server's line, with [more] keys.
StoredBankLine _wire(Map<String, Object?> more) => StoredBankLine.fromJson({
  'id': 'l1', 'position': 1, 'booking_date': '2026-10-20', 'value_date': '2026-10-21',
  'amount_cents': 15000, 'currency': 'EUR', 'status': 'matched', 'invoice_number': 'A', ...more,
})!;

void main() {
  late DemoMoney money;
  late FakeBankStatementRepository bank;

  /// The bank of the test over the two open invoices, A and B.
  void open(FakeBankStatementRepository Function(DemoMoney money, DateTime today) make) {
    money = DemoMoney()..invoices.addAll([_invoice('A', 10000), _invoice('B', 5000)]);
    bank = make(money, DateTime.utc(2026, 10, 26));
  }

  setUp(() => open((m, today) => FakeBankStatementRepository(money: m, today: today)));

  /// 150.00 imported and matched on A, its 50.00 too much a credit note.
  Future<StoredBankStatement> matchedOnA() async {
    final result = await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt054,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          BankLine(
            position: 1,
            bookingDate: DateTime.utc(2026, 10, 20),
            valueDate: DateTime.utc(2026, 10, 21),
            amountCents: 15000,
            currency: 'EUR',
            transactionId: 'T1',
          ),
        ],
      ),
      sourceSha256: 'c' * 64,
      fileName: 'm.xml',
    );
    final statement = (await bank.fetchStatements('ws-1')).singleWhere((s) => s.id == result.statementId);
    final line = (await bank.fetchLines(statement.id)).single;
    await bank.matchLine(line.id, invoiceId: 'id-A', resolution: MatchResolution.overCreditNote, note: '');
    return statement;
  }

  /// The credit note's 50.00 on B, as the assign sheet sends it.
  Future<void> creditOnB() => money.invoiceCommands.applyPaymentToInvoices(
    workspaceId: 'ws-1',
    paymentLedgerId: money.creditsMade.keys.single,
    allocations: const [(invoiceId: 'id-B', amountCents: 5000)],
  );

  Future<StoredBankLine> only(StoredBankStatement s) async => (await bank.fetchLines(s.id)).single;

  group('the domain', () {
    test('a line reads its parts, one still awaiting approval, and the credit left', () {
      final line = _wire({
        'allocations': [
          {'invoice_id': 'a', 'number': 'A', 'amount_cents': 10000, 'still_due_cents': 0, 'pending': false, 'day': '2026-10-26'},
          {'invoice_id': 'b', 'number': 'B', 'amount_cents': 3000, 'still_due_cents': 2000, 'pending': true, 'day': '2026-11-02'},
        ],
        'credit_left_cents': 2000,
      });
      expect(line.allocatedInvoices, 2);
      expect(line.allocatedCents, 13000);
      expect(line.creditLeftCents, 2000);
      expect(line.spentElsewhereCents, 0);
      expect(line.allocations.last.pending, isTrue);
      expect(line.allocations.last.stillDueCents, 2000);
      expect(line.allocations.last.day, DateTime.utc(2026, 11, 2));
    });

    test('a server that sends no parts, or null for money out, leaves them empty', () {
      for (final line in [_wire({}), _wire({'allocations': null, 'credit_left_cents': null})]) {
        expect(line.allocations, isEmpty);
        expect(line.creditLeftCents, isNull);
        expect(line.spentElsewhereCents, 0, reason: 'nothing is claimed about money the server says nothing of');
      }
    });
  });

  group('the Demo', () {
    test('the credit first stays credit, then its invoice is listed', () async {
      final statement = await matchedOnA();
      var line = await only(statement);
      expect(line.allocations.map((a) => (a.number, a.amountCents)), [('A', 10000)]);
      expect(line.creditLeftCents, 5000);

      await creditOnB();
      line = await only(statement);
      expect(line.allocations.map((a) => (a.number, a.amountCents, a.stillDueCents)), [('A', 10000, 0), ('B', 5000, 0)]);
      expect(line.creditLeftCents, 0);
      expect(line.invoiceNumber, 'A', reason: 'the invoice older apps read stays');
    });

    test("a credit's receipt day is the day of the payment behind it", () async {
      await matchedOnA();
      final credit = money.creditsMade.keys.single;
      final payment = money.ledger.singleWhere((e) => e.category == LedgerCategory.payment);
      expect(await money.invoiceQueries.creditReceiptDay(workspaceId: 'ws-1', creditLedgerId: credit),
          (occurredOn: payment.occurredOn, createdAt: payment.createdAt));
      expect(await money.invoiceQueries.creditReceiptDay(workspaceId: 'ws-1', creditLedgerId: payment.id), isNull,
          reason: 'no match made a payment');
    });
  });

  group('on the work list', () {
    Future<void> pump(WidgetTester tester, StoredBankStatement statement) async {
      tester.view.physicalSize = const Size(1200, 3000);
      addTearDown(tester.view.resetPhysicalSize);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(
              body: BankLinesView(workspaceId: 'ws-1', statement: statement, canMatch: true, canReconcile: false),
            ),
          ),
          GoRoute(path: '/invoices/:id', builder: (_, s) => Scaffold(body: Text('page of ${s.pathParameters['id']}'))),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bankStatementRepositoryProvider.overrideWithValue(bank),
            invoicesProvider.overrideWith((ref) async => const []),
            invoiceMatchesProvider.overrideWith((ref) async => const {}),
          ],
          child: MaterialApp.router(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            routerConfig: router,
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> tapLine(WidgetTester tester, StoredBankStatement statement) async {
      await tester.tap(find.byKey(ValueKey('bank-line-tile-${(await only(statement)).id}')));
      await tester.pumpAndSettle();
    }

    testWidgets('the status counts the invoices; opening lists them before any undo', (tester) async {
      final statement = await matchedOnA();
      await creditOnB();
      await pump(tester, statement);
      expect(find.textContaining('2 invoices · €150.00 allocated · €0.00 credit'), findsOneWidget);

      await tapLine(tester, statement);
      expect(find.text('Where the money went'), findsOneWidget);
      expect(find.text('A · €100.00'), findsOneWidget);
      expect(find.text('B · €50.00'), findsOneWidget);
      expect(find.text('Nothing stays as credit'), findsOneWidget);
      expect(find.text('Undo this match?'), findsNothing, reason: 'the undo is asked for, never first');

      await tester.tap(find.byKey(const ValueKey('bank-allocations-undo')));
      await tester.pumpAndSettle();
      expect(find.text('Undo this match?'), findsOneWidget);
      expect(bank.unmatches, isEmpty, reason: 'nothing is sent before its reason');
    });

    testWidgets('an invoice of the breakdown opens; a credit still free is said', (tester) async {
      final statement = await matchedOnA();
      await pump(tester, statement);
      expect(find.textContaining('1 invoice · €100.00 allocated · €50.00 credit'), findsOneWidget);
      await tapLine(tester, statement);
      expect(find.text('€50.00 stays as credit'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('bank-allocation-0-id-A')));
      await tester.pumpAndSettle();
      expect(find.text('page of id-A'), findsOneWidget);
    });

    testWidgets('a server without the parts: the line reads and undoes as before', (tester) async {
      open((m, today) => _OldServer(money: m, today: today));
      final statement = await matchedOnA();
      await pump(tester, statement);
      expect(find.textContaining('Settles A'), findsOneWidget);
      await tapLine(tester, statement);
      expect(find.text('Undo this match?'), findsOneWidget);
    });
  });

  testWidgets('a part awaiting approval offers no undo, and money gone elsewhere is said', (tester) async {
    final line = _wire({
      'status': 'pending',
      'allocations': [
        {'invoice_id': 'a', 'number': 'A', 'amount_cents': 10000, 'still_due_cents': 0, 'pending': true, 'day': '2026-10-26'},
      ],
      'credit_left_cents': 0,
    });
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showBankAllocationsDialog(context, line, canUndo: false),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Waits for approval'), findsOneWidget);
    expect(find.byKey(const ValueKey('bank-allocations-undo')), findsNothing);
    expect(find.byKey(const ValueKey('bank-allocations-elsewhere')), findsOneWidget);
  });

  testWidgets('the assign sheet names the day of a credit and the day its money was received', (tester) async {
    LedgerEntry entry(LedgerCategory category) => LedgerEntry(
      id: 'e1',
      memberId: 'm1',
      kind: LedgerKind.credit,
      category: category,
      amountCents: 5000,
      description: '',
      period: '2026-11',
      createdAt: DateTime.utc(2026, 11, 2, 12),
      // What a payment carries: the bank's day, which no time zone moves.
      occurredOn: category == LedgerCategory.payment ? DateTime.utc(2026, 10, 20) : null,
    );
    Future<void> show(LedgerCategory category) async {
      await tester.pumpWidget(
        ProviderScope(
          key: ValueKey(category),
          overrides: [
            creditReceiptDayProvider.overrideWith(
              (ref, id) async => (occurredOn: DateTime.utc(2026, 10, 20), createdAt: DateTime.utc(2026, 10, 26, 12)),
            ),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            home: Scaffold(body: AssignPaymentDays(entry(category))),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    await show(LedgerCategory.adjustment);
    expect(find.text('Credit of Nov 2, 2026'), findsOneWidget);
    expect(find.text('From the payment received on Oct 20, 2026'), findsOneWidget);

    await show(LedgerCategory.payment);
    expect(find.text('Received on Oct 20, 2026'), findsOneWidget);
    expect(find.byKey(const ValueKey('assign-payment-receipt-day')), findsNothing);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The review of money out, over the Demo's bank: what is ticked, what the
// button says, and a sending that fails or stays silent. At phone and desk width.
import 'dart:async';

import 'package:deskilo/core/demo/data/bank_line_ends.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// The open bills of the space, by their number: what each still owes.
class _Bills implements DemoBankBills {
  _Bills(this.remaining);

  final Map<String, int> remaining;
  final paid = <int>[];

  @override
  List<BillCandidate> openBills(String currency) => [
    for (final MapEntry(key: number, value: left) in remaining.entries)
      if (left > 0)
        BillCandidate(
          obligationId: 'bill-$number',
          revision: 1,
          supplier: 'Telecom Nord',
          reference: number,
          amountCents: left,
          remainingCents: left,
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
    paid.add(cents);
    remaining[bill.reference] = remaining[bill.reference]! - cents;
    return 'paid-${paid.length}';
  }

  @override
  Future<void> reverse(String allocationId, {required String reason, required String requestId}) async =>
      throw UnsupportedError('no test undoes a bill here');
}

/// The Demo's bank with a hand on what the payment of a bill answers.
class _Bank extends FakeBankStatementRepository {
  _Bank({required super.money, required super.today});

  final requests = <String>[];

  /// Answers lost on the way after the payment was made.
  int losses = 0;

  /// Holds the answer back until it is completed.
  Completer<void>? silence;

  @override
  Future<BankLineStatus?> payBill(String lineId, {required BillCandidate bill, required String requestId}) async {
    requests.add(requestId);
    final status = await super.payBill(lineId, bill: bill, requestId: requestId);
    if (losses-- > 0) throw StateError('the connection was lost');
    await silence?.future;
    return status;
  }
}

void main() {
  late DemoMoney money;
  late _Bank bank;
  late _Bills bills;
  late StoredBankStatement statement;

  Finder key(String k) => find.byKey(ValueKey(k));
  final confirm = key('bank-out-confirm');

  setUp(() {
    money = DemoMoney();
    bank = _Bank(money: money, today: DateTime.utc(2026, 10, 30));
  });

  /// Opens the list over the bills [owed] with one movement out of [cents] per text of [texts].
  Future<void> open(
    WidgetTester tester, {
    Map<String, int> owed = const {},
    int cents = 10000,
    List<String> texts = const ['transfer'],
    Size size = const Size(1200, 2400),
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    bills = _Bills({...owed});
    bank.bills = bills;
    final result = await bank.importStatement(
      'ws-1',
      statement: BankStatement(
        format: BankFileFormat.camt053,
        account: 'FR7630006000011234567890189',
        currency: 'EUR',
        lines: [
          for (final (i, text) in texts.indexed)
            BankLine(
              position: i + 1,
              bookingDate: DateTime.utc(2026, 10, 20),
              valueDate: DateTime.utc(2026, 10, 20),
              amountCents: -cents,
              currency: 'EUR',
              transactionId: 'T$i',
              remittance: text,
            ),
        ],
      ),
      sourceSha256: 'd' * 64,
      fileName: 'out.xml',
    );
    statement = (await bank.fetchStatements('ws-1')).singleWhere((s) => s.id == result.statementId);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          bankStatementRepositoryProvider.overrideWithValue(bank),
          invoicesProvider.overrideWith((ref) async => const []),
          invoiceMatchesProvider.overrideWith((ref) async => const {}),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: BankLinesView(
              workspaceId: 'ws-1',
              statement: statement,
              canMatch: true,
              canReconcile: true,
              panes: size.width > 1000,
              answerWait: const Duration(seconds: 3),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<StoredBankLine> line([int at = 0]) async => (await bank.fetchLines(statement.id))[at];

  Future<void> tap(WidgetTester tester, Finder what) async {
    await tester.ensureVisible(what);
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  Future<void> tapLine(WidgetTester tester, [int at = 0]) async => tap(tester, key('bank-line-tile-${(await line(at)).id}'));

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('the bill named in the text is ticked and paid in part, at ${size.width.toInt()}', (tester) async {
      await open(tester, owed: {'4711': 25000, '4712': 9000}, texts: ['Bill 4711'], size: size);
      await tapLine(tester);
      expect(key('bank-movement-facts').hitTestable(), findsOneWidget);
      expect(find.text('€250.00 due, €100.00 paid, €150.00 still due').hitTestable(), findsOneWidget);
      expect(FocusManager.instance.primaryFocus?.debugLabel, 'bank-review');
      expect(key('bank-out-bill-bill-4712'), findsOneWidget, reason: 'the other bills stay in reach');
      expect(find.descendant(of: confirm, matching: find.text('Confirm €100.00 for bill 4711')), findsOneWidget);
      await tap(tester, confirm);
      expect(key('bank-out-review'), findsNothing);
      expect(find.text('Paid on 4711, €150.00 still due'), findsOneWidget);
      expect(bills.remaining, {'4711': 15000, '4712': 9000});
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('two bills that fit equally leave the choice to the person', (tester) async {
    await open(tester, owed: {'4711': 10000, '4712': 10000});
    await tapLine(tester);
    expect(key('bank-out-equation'), findsNothing);
    expect(find.textContaining('Proposed'), findsNothing);
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull);
    await tap(tester, key('bank-out-bill-bill-4712'));
    expect(find.text('Confirm €100.00 for bill 4712'), findsOneWidget);
  });

  testWidgets('a lost answer keeps the choice; Try again books it once', (tester) async {
    await open(tester, owed: {'4711': 25000}, texts: ['Bill 4711']);
    bank.losses = 1;
    await tapLine(tester);
    await tap(tester, confirm);
    expect(find.textContaining('Not saved: '), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    await tap(tester, confirm);
    expect(key('bank-out-review'), findsNothing);
    expect(bank.requests, hasLength(2));
    expect(bank.requests.toSet(), hasLength(1));
    expect(bills.paid, [10000]);
  });

  testWidgets('no answer for a while offers a check, which finds the payment', (tester) async {
    await open(tester, owed: {'4711': 10000}, texts: ['Bill 4711']);
    bank.silence = Completer<void>();
    await tapLine(tester);
    await tester.tap(confirm);
    await tester.pump(const Duration(seconds: 4));
    expect(find.text('No answer yet.'), findsOneWidget);
    await tap(tester, find.text('Check again'));
    expect(key('bank-out-review'), findsNothing);
    expect(find.text('Settles 4711'), findsOneWidget);
    bank.silence!.complete();
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('two parts of one credit note with one amount are two rows, each booked and undone alone', (tester) async {
    money.invoices.add(
      Invoice(
        id: 'id-CN-1',
        workspaceId: 'ws-1',
        memberId: 'm1',
        number: 'CN-1',
        issuedAt: DateTime.utc(2026, 10),
        title: 'CN-1',
        lines: const [],
        totalCents: -10000,
        currency: 'EUR',
        memberName: 'Demo Member',
        memberAddress: '',
        workspaceName: 'Space',
        workspaceAddress: '',
        issuerName: 'Space',
        signature: '',
      ),
    );
    money.creditNoteRefundsStore['id-CN-1'] = [
      for (final (id, day) in const [('p1', 10), ('p2', 12)])
        CreditNoteRefund(id: id, invoiceId: 'id-CN-1', amountCents: 4000, paidAt: DateTime.utc(2026, 10, day), way: RefundWay.transfer),
    ];
    money.invoiceMatchesStore['id-CN-1'] = InvoiceMatch(
      invoiceId: 'id-CN-1',
      paidCents: 8000,
      resolution: 'refunded',
      matchedAt: DateTime.utc(2026, 10, 12),
    );
    await open(tester, cents: 4000, texts: ['first', 'second']);
    final (first, second) = (key('bank-out-refund-id-CN-1-p1'), key('bank-out-refund-id-CN-1-p2'));
    await tapLine(tester);
    expect(tester.widget<FilledButton>(confirm).onPressed, isNull, reason: 'two equal parts: the person chooses');
    await tap(tester, second);
    expect(tester.widget<Text>(key('bank-out-equation')).data, allOf(contains('Part of €40.00'), contains('12'), contains('€20.00 still')));
    expect(find.text('Confirm €40.00 refund for CN-1'), findsOneWidget);
    await tap(tester, confirm);
    expect((await line()).refund?.refundId, 'p2');
    expect(
      find.descendant(of: key('bank-line-tile-${(await line()).id}'), matching: find.textContaining('Part of €40.00 paid back on')),
      findsOneWidget,
      reason: 'the movement names the part it paid back',
    );
    await tapLine(tester, 1);
    expect(second, findsNothing);
    await tap(tester, first);
    await tap(tester, confirm);
    expect((await line(1)).refund?.refundId, 'p1');
    // The undo of the first movement frees its part and leaves the other.
    await tapLine(tester);
    await tester.enterText(key('bank-undo-reason'), 'Another transfer');
    await tap(tester, key('bank-undo-confirm'));
    expect([for (final r in (await line()).refundCandidates) r.refundId], ['p2']);
    expect((await line(1)).refund?.refundId, 'p1');
  });
}

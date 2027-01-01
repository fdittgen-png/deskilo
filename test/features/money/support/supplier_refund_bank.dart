// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A bank statement with a supplier's money on it, for the tests of the bank
// page: two movements in that a credit note could be, one movement out whose
// bill waits, and the page over them at a chosen width.
import 'package:deskilo/core/demo/data/bank_line_ends.dart';
import 'package:deskilo/core/demo/data/bank_statement_repository.dart';
import 'package:deskilo/core/demo/data/bank_supplier_refunds.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/bank/bank_records.dart';
import 'package:deskilo/features/money/domain/bank/bank_statement.dart';
import 'package:deskilo/features/money/domain/supplier_credit.dart';
import 'package:deskilo/features/money/presentation/widgets/bank_lines_sheet.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart' show PurchaseRecord;
import 'package:deskilo/features/money/providers/bank_statement_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

/// One credit of 97.59 and one held bill of 49.90, both of Fibre Nord.
class RefundPurchases implements DemoBankBills, DemoBankSupplierMoney {
  /// What each movement paid back of the credit, by the movement.
  final back = <String, int>{};

  @override
  List<SupplierCredit> credits() => [
    SupplierCredit(
      purchaseId: 'n1', reference: 'GS-7', billId: 'b1', currency: 'EUR', appliedCents: 0, creditId: 'c1',
      owedCents: 9759, leftCents: 9759 - back.values.fold(0, (a, b) => a + b), supplierId: 's1', supplierName: 'Fibre Nord',
    ),
  ];

  @override
  List<WaitingBill> waitingBills(String currency) => const [
    WaitingBill(purchaseId: 'b2', supplier: 'Fibre Nord', reference: 'FN-9', amountCents: 4990,
        state: WaitingBillState.held, holdReason: 'variance'),
  ];

  @override
  void refund(String lineId, String creditId, int cents) => back[lineId] = cents;

  @override
  void takeBack(String lineId) => back.remove(lineId);

  @override
  List<BillCandidate> openBills(String currency) => const [];

  @override
  List<BillCandidate> creditedBills(String currency) => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The Demo's bank with the statement of [RefundPurchases]: 97.59 and 120.00 in, 49.90 out, all of Fibre Nord.
Future<FakeBankStatementRepository> refundBank() async {
  final bank = FakeBankStatementRepository(money: DemoMoney(), today: DateTime.utc(2026, 11, 5))..bills = RefundPurchases();
  BankLine line(int n, int cents, String payer) => BankLine(
    position: n, bookingDate: DateTime.utc(2026, 11, 3), valueDate: DateTime.utc(2026, 11, 3), amountCents: cents,
    currency: 'EUR', transactionId: 'T$n', counterpartyName: payer, remittance: 'Line $n',
  );
  await bank.importStatement(
    'ws-1',
    statement: BankStatement(
      format: BankFileFormat.camt054, account: 'FR7630006000011234567890189', currency: 'EUR',
      lines: [line(1, 9759, 'FIBRE NORD'), line(2, 12000, 'Fibre Nord'), line(3, -4990, 'Fibre Nord')],
    ),
    sourceSha256: 'f' * 64,
    fileName: 'refunds.xml',
  );
  return bank;
}

/// The movement at place [n] of the statement of [refundBank], as the page reads it now.
Future<StoredBankLine> refundLine(FakeBankStatementRepository bank, int n) async {
  final statement = (await bank.fetchStatements('ws-1')).single;
  return (await bank.fetchLines(statement.id)).firstWhere((l) => l.position == n);
}

/// Opens the page of the statement of [bank], [width] wide and in the language [language].
Future<void> pumpRefundPage(
  WidgetTester tester,
  FakeBankStatementRepository bank, {
  required double width,
  String language = 'en',
  List<Override> overrides = const [],
}) async {
  tester.view
    ..physicalSize = Size(width, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final statement = (await bank.fetchStatements('ws-1')).single;
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: BankLinesView(
            workspaceId: 'ws-1', statement: statement, canMatch: true, canReconcile: true, canRecordBill: true,
            panes: width > 1000, onClose: () {},
          ),
        ),
      ),
      // the page of a bill, which the review of a movement leads to
      GoRoute(
        path: '${Routes.moneyPurchases}/doc/:id',
        builder: (_, state) => PurchaseRecord(workspaceId: 'ws-1', purchaseId: state.pathParameters['id']!, held: const {}),
      ),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        bankStatementRepositoryProvider.overrideWithValue(bank),
        invoicesProvider.overrideWith((ref) async => const []),
        invoiceMatchesProvider.overrideWith((ref) async => const {}),
        ...overrides,
      ],
      child: MaterialApp.router(
        locale: Locale(language),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Clicks the movement at place [n] of the page.
Future<void> tapRefundLine(WidgetTester tester, FakeBankStatementRepository bank, int n) async {
  await tester.tap(find.byKey(ValueKey('bank-line-tile-${(await refundLine(bank, n)).id}')));
  await tester.pumpAndSettle();
}

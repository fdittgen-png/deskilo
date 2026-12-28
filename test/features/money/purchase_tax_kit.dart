// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the tests of stating a bill's VAT share: the purchases of the Demo, its answers with failures in front of them, and
// the providers a page needs to read both.
import 'package:deskilo/app/realtime_invalidations.dart';
import 'package:deskilo/core/demo/data/book_profile_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/event_repository.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart';
import 'package:deskilo/features/money/domain/purchase_tax_repository.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/order_payments_left_out_providers.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRate;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

/// The Demo's answers, with failures put in front of them and every request id kept.
class TaxesUnderTest implements PurchaseTaxRepository {
  TaxesUnderTest(this._held);

  final PurchaseTaxRepository _held;
  Object? failSave;
  Object? failRead;
  final requests = <String>[];

  @override
  Future<PurchaseTaxStated> stateTax(
    String workspaceId,
    String purchaseId, {
    required List<PurchaseTaxStatement> lines,
    required String requestId,
    DateTime? originalDate,
  }) async {
    requests.add(requestId);
    if (failSave case final e?) Error.throwWithStackTrace(e, StackTrace.current);
    return _held.stateTax(workspaceId, purchaseId, lines: lines, requestId: requestId, originalDate: originalDate);
  }

  @override
  Future<List<VatLeftOut>> leftOut(String workspaceId, DateTime start, DateTime end) async {
    if (failRead case final e?) Error.throwWithStackTrace(e, StackTrace.current);
    return _held.leftOut(workspaceId, start, end);
  }
}

/// The purchases of the Demo without a document, on 10 July 2026.
FakePurchaseRepository purchasesWithoutDocument() {
  final purchases = FakePurchaseRepository();
  FakeBookProfileRepository(
    money: DemoMoney(clock: () => DateTime(2026, 7, 10), events: FakeEventRepository()),
    purchases: purchases,
  );
  purchases.held.clear();
  return purchases;
}

/// What a page needs to read [purchases] and [taxes], for somebody who [mayState] in a business that [chargesVat] at 20 %.
List<Override> purchaseTaxOverrides(
  FakePurchaseRepository purchases,
  PurchaseTaxRepository taxes, {
  bool mayState = true,
  bool chargesVat = true,
}) => [
  invalidationLookupProvider.overrideWithValue(invalidationFor),
  purchaseRepositoryProvider.overrideWithValue(purchases),
  purchaseTaxRepositoryProvider.overrideWithValue(taxes),
  purchaseApprovalAccessProvider.overrideWith((ref, ws) => mayState),
  businessChargesVatProvider.overrideWithValue(chargesVat),
  vatRatesProvider.overrideWith((ref) async => const [VatRate(id: 'n', label: 'Standard', percent: 20, isDefault: true)]),
];

/// Every payment on an order has its document.
class NoOrderPaymentLeftOut implements OrderPaymentsLeftOutReader {
  @override
  Future<List<OrderPaymentLeftOut>> read(OrderPaymentsPeriod period) async => const [];
}

/// The standard answers of a test about something else: nothing is missing from the return, so filing asks nothing.
List<Override> nothingLeftOut() => [
  purchaseTaxRepositoryProvider.overrideWithValue(purchasesWithoutDocument().taxes),
  orderPaymentsLeftOutReaderProvider.overrideWithValue(NoOrderPaymentLeftOut()),
];

/// Shows [child] alone in a window of [width] with text at [scale]; one that is a whole [page] scrolls by itself. A failed
/// read stays failed until it is asked again.
Future<void> pumpPurchaseTax(
  WidgetTester tester,
  Widget child, {
  required List<Override> overrides,
  double width = 1440,
  double scale = 1,
  bool page = false,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: overrides,
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: page ? child : Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

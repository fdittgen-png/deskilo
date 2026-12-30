// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5031 -- a payment of an invoice taken at the till is reversed from its receipt: "Reverse this payment" is offered on a
// payment receipt not yet reversed, asks first, and sends the receipt to the server under one request id. It is not
// offered on a payment already reversed, on the reversal itself, on a sale, or where the till takes no invoice payments.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/features/money/domain/counter_book.dart';
import 'package:deskilo/features/money/domain/till_invoice_payment.dart';
import 'package:deskilo/features/money/presentation/counter_receipts_screen.dart';
import 'package:deskilo/features/money/providers/counter_book_providers.dart';
import 'package:deskilo/features/money/providers/counter_hanging_providers.dart';
import 'package:deskilo/features/money/providers/till_invoice_payment_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/no_hanging_sales.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

CounterBookReceipt _receipt(String id, String kind, {String? corrects, String number = ''}) => CounterBookReceipt(
  id: id,
  kind: kind,
  state: 'finalized',
  currency: 'EUR',
  totalMinor: 4000,
  taxMinor: 0,
  revision: 1,
  lines: const [],
  tenders: const [CounterBookTender(id: 't', part: 1, kind: 'cash', amountMinor: 4000, state: 'accepted')],
  number: number,
  finalizedAt: DateTime.utc(2026, 12, 13, 10),
  correctsId: corrects,
);

class _Book extends DemoTill implements CounterBookPort {
  _Book(this.receipts) : super(country: 'ES', currency: 'EUR', vatPercent: 21);

  final List<CounterBookReceipt> receipts;

  @override
  Future<CounterBook> book(String workspaceId) async => CounterBook(receipts);
}

class _Reverser implements TillInvoicePaymentPort {
  final reversed = <String>[];

  @override
  Future<TillInvoicePaid> pay(String workspaceId,
          {required String requestId, required String? sessionId, required String invoiceId, required int amountMinor, required TillInvoiceTender tender}) =>
      throw UnimplementedError();

  @override
  Future<TillInvoicePaid> reverse(String workspaceId, {required String requestId, required String? sessionId, required String receiptId, String? approvalId}) async {
    reversed.add(receiptId);
    return const TillInvoicePaid(receiptId: 'rev-1', number: 'T-0009', dueAfterMinor: 4000);
  }
}

Future<void> _open(WidgetTester tester, List<CounterBookReceipt> receipts, TillInvoicePaymentPort? reverser) async {
  await pumpApp(
    tester,
    const CounterReceiptsScreen(workspaceId: 'ws-1'),
    size: const Size(1440, 900),
    overrides: [
      ...standardTestOverrides(),
      counterBookPortProvider.overrideWithValue(_Book(receipts)),
      counterHangingPortProvider.overrideWithValue(const NoHangingSales()),
      tillInvoicePaymentPortProvider.overrideWithValue(reverser),
    ],
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 200));
}

void main() {
  testWidgets('a payment receipt offers its reversal, asks first, and sends the receipt once agreed', (tester) async {
    final reverser = _Reverser();
    await _open(tester, [_receipt('pay-1', 'payment', number: 'T-0007')], reverser);
    final button = find.byKey(const ValueKey('counter-reverse-pay-1'));
    expect(button, findsOneWidget);
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(_en.counterPaymentReverseConfirm('T-0007')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('counter-reverse-cancel')));
    await tester.pumpAndSettle();
    expect(reverser.reversed, isEmpty, reason: 'nothing is sent when the question is cancelled');
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('counter-reverse-confirm')));
    await tester.pumpAndSettle();
    expect(reverser.reversed, ['pay-1']);
    expect(find.text(_en.counterPaymentReversed('T-0009')), findsOneWidget);
  });

  testWidgets('a payment already reversed, the reversal and a sale offer no reversal', (tester) async {
    await _open(tester, [
      _receipt('pay-1', 'payment'),
      _receipt('rev-1', 'payment', corrects: 'pay-1'),
      _receipt('sale-1', 'sale'),
    ], _Reverser());
    expect(find.byKey(const ValueKey('counter-reverse-pay-1')), findsNothing);
    expect(find.byKey(const ValueKey('counter-reverse-rev-1')), findsNothing);
    expect(find.byKey(const ValueKey('counter-reverse-sale-1')), findsNothing);
  });

  testWidgets('the list names a payment and the one that gives it back, whose amounts are below zero', (tester) async {
    await _open(tester, [
      _receipt('pay-1', 'payment', number: 'T-0008'),
      _receipt('rev-1', 'payment', corrects: 'pay-1', number: 'T-0009'),
    ], null);
    expect(find.text(_en.counterPaymentListed('T-0008')), findsOneWidget);
    expect(find.text(_en.counterPaymentListedBack('T-0009', 'T-0008')), findsOneWidget);
    expect(find.text(_en.counterSaleTotal('€40.00')), findsOneWidget);
    expect(find.text(_en.counterSaleTotal('-€40.00')), findsOneWidget);
  });

  testWidgets('where the till takes no payment of an invoice, none is offered', (tester) async {
    await _open(tester, [_receipt('pay-1', 'payment')], null);
    expect(find.byKey(const ValueKey('counter-reverse-pay-1')), findsNothing);
  });
}

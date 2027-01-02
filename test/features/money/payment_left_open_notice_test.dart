// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of an open invoice names the payment that was to pay it, why it did not, and leads to matching it; only for
// people who may match payments.
import 'package:deskilo/core/ui/async_read_body.dart';
import 'package:deskilo/features/events/domain/left_out_invoice.dart';
import 'package:deskilo/features/money/domain/payment_left_open.dart';
import 'package:deskilo/features/money/presentation/widgets/payment_left_open_notice.dart';
import 'package:deskilo/features/money/providers/payments_left_open_provider.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/linked_invoices.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// A payment of the server's row that left the invoice 'inv-1' open; [left] of it is free.
PaymentLeftOpen _row({int left = 0, String invoice = 'inv-1'}) => PaymentLeftOpen.fromJson({
  'invoice_id': invoice,
  'number': 'F-1',
  'payment_id': 'pay-1',
  'payer_member_id': 'member-2',
  'way': 'online',
  'reason': 'other_currency',
  'amount_cents': 6000,
  'left_cents': left,
  'currency': 'EUR',
  'paid_on': '2026-12-16',
});

/// The notice of 'inv-1' over [read], for somebody who may match payments when [mayMatch].
Future<void> _pump(WidgetTester tester, Future<List<PaymentLeftOpen>> Function() read, {bool mayMatch = true}) async {
  await pumpApp(
    tester,
    Scaffold(body: PaymentLeftOpenNotice(invoice: soldTo('member-2'))),
    overrides: [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace()),
      myPermissionsProvider.overrideWithValue({
        for (final p in WorkspacePermission.values)
          if (mayMatch || p != WorkspacePermission.issueInvoices) p,
      }),
      paymentsLeftOpenProvider.overrideWith((ref, id) => read()),
    ],
  );
  await tester.pump(const Duration(milliseconds: 100));
}

void main() {
  const words = 'Invoice F-1 is still open: the payment is in another currency.';
  final match = find.byKey(const ValueKey('payment-left-open-match-pay-1'));

  testWidgets('it says which payment, why, and leads to matching what is left of it', (tester) async {
    await _pump(tester, () async => [_row(left: 6000), _row(invoice: 'another')]);
    expect(find.text(words), findsOneWidget);
    expect(find.textContaining('60.00'), findsOneWidget);
    expect(match, findsOneWidget);
  });

  testWidgets('a payment that is used up offers no matching', (tester) async {
    await _pump(tester, () async => [_row()]);
    expect(find.text(words), findsOneWidget);
    expect(match, findsNothing);
  });

  testWidgets('somebody who may not match payments reads nothing of it', (tester) async {
    await _pump(tester, () async => [_row(left: 6000)], mayMatch: false);
    expect(find.textContaining('F-1'), findsNothing);
  });

  testWidgets('a list that cannot be read is said, never taken for none', (tester) async {
    await _pump(tester, () => Future.error(StateError('no line')));
    expect(find.byType(ReadFailureBanner), findsOneWidget);
  });

  test('a row without a reason the app knows still has words', () {
    expect(LeftOutReason.fromWire('something new'), LeftOutReason.other);
  });
}

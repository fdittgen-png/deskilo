// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A closed rest that is open again stands in the order's history with the credit note whose cancellation opened it.
import 'package:deskilo/features/money/domain/customer_order_status.dart';
import 'package:deskilo/features/money/presentation/orders/order_text.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter_test/flutter_test.dart';

final _en = AppLocalizationsEn();

/// What the history says of an event as the server sends it, with [number] as the credit note's.
String _said(String? number) => orderEventText(
  _en,
  OrderEvent.fromJson({'kind': 'reopened', 'at': '2026-12-20T10:00:00Z', 'invoice_number': ?number}),
);

void main() {
  test('the rest opened again names its credit note, and stands without one', () {
    expect(_said('G-3'), _en.orderEventReopenedBy('G-3'));
    expect(_said(null), _en.orderEventReopened);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The block of the delivery charges on a phone, a tablet and a laptop with text at 1.3, in the longest of the five
// languages: nothing runs out of the page. Words are measured in the app's own font; with SHEET=1 each page is written to
// build/sheets/order_charges/ for a person to look at.
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/customer_order_header.dart';
import 'package:deskilo/features/money/domain/document_charge.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/money/providers/charge_code_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show vatRatesProvider;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../ux/experience_guards.dart' show loadRealFonts, writeSheet;
import 'support/document_page.dart' show documentRates;
import 'unfinished_draft_bench.dart';

/// One unit of a charge at [price], a part of [group] taxed at [rateId]; one the server made when it is [auto].
StandaloneLine _part(String label, String price, {required String group, required bool auto, String? rateId}) => StandaloneLine(
  description: label,
  quantity: '1',
  unitCode: 'flat',
  unitLabel: 'flat',
  unEceCode: 'LS',
  unitPrice: price,
  vatRateId: rateId,
  charge: DocumentCharge(code: group, auto: auto, group: group),
);

void main() {
  setUpAll(loadRealFonts);
  // the first page keeps which columns it shows on the device
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final lines = [
    const StandaloneLine(description: 'Mug', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unEceCode: 'C62', unitPrice: '8'),
    _part('Freight', '6', group: 'FREIGHT', auto: true, rateId: 'r-20'),
    _part('Freight', '4', group: 'FREIGHT', auto: true, rateId: 'r-55'),
    _part('Packing and handling of fragile goods in a wooden crate', '12450.50', group: 'CRATE', auto: false),
  ];

  for (final (kind, address) in [('quote', Routes.moneyQuoteEdit('quote-1')), ('order', Routes.moneyOrderEdit('order-1'))]) {
    for (final size in const [Size(390, 844), Size(768, 1024), Size(1280, 800)]) {
      testWidgets('the charges of the $kind stay inside the page at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
        await openUnfinishedDraft(
          tester,
          address,
          width: size.width,
          height: size.height,
          scale: 1.3,
          locale: const Locale('de'),
          lines: lines,
          // stopped, so that the sentence stands beside the charges
          orderHeader: const CustomerOrderHeader({'policies': {'delivery_charges': false}}),
          extra: [
            enabledFeatureKeysProvider.overrideWithValue({'customerQuotes', 'salesOrders', 'deliveryCharges'}),
            chargeCodeRepositoryProvider.overrideWithValue(InMemoryChargeCodes.starter()),
            vatRatesProvider.overrideWith((ref) async => documentRates),
          ],
        );
        await tester.ensureVisible(find.byKey(ValueKey('$kind-charge-1-remove')));
        await settleDraft(tester);
        await writeSheet(tester, sheet: 'order_charges', name: '$kind-${size.width.toInt()}', whole: true);
        for (final part in const ['charge-0-parts', 'charge-0-total', 'charge-0-remove', 'charge-1-amount', 'charge-1-remove']) {
          final at = tester.getRect(find.byKey(ValueKey('$kind-$part')));
          expect(at.left, greaterThanOrEqualTo(0), reason: part);
          expect(at.right, lessThanOrEqualTo(size.width), reason: part);
        }
        expect(find.byKey(ValueKey('$kind-${kind == 'order' ? 'charges-stopped' : 'add-charge'}')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

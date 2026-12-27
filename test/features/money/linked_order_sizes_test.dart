// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A line of a purchase order whose linked supplier has a code for each size says, at the line, that its text has to name the
// size; every other line, and a line of a server that says nothing of it, stands as ever.
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/presentation/widgets/purchase_order_lines.dart';
import 'package:deskilo/features/money/providers/credit_providers.dart' show businessChargesVatProvider;
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// A line as the server sends it, with the mark [several]; null leaves it out, as an older server does.
Map<String, Object?> _line(int no, String text, {bool? several}) => {
  'line_no': no,
  'description': text,
  'quantity': 2,
  'unit': '',
  'unit_price_cents': 900,
  'received_quantity': 0,
  'rejected_quantity': 0,
  'several_codes': ?several,
};

/// Shows the lines of a draft order on a surface [width] wide, in [locale].
Future<void> _show(WidgetTester tester, {required double width, String locale = 'en'}) async {
  tester.view
    ..physicalSize = Size(width, 900)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final order = PurchaseOrder.fromJson({
    'id': 'o',
    'reference': 'PO-1',
    'year': 2026,
    'number': 1,
    'supplier_id': 's',
    'supplier_name': 'Oak & Co',
    'state': 'draft',
    'currency': 'EUR',
    'revision': 1,
    'created_at': '2026-12-01T09:00:00Z',
    'lines': [_line(1, 'Shirt', several: true), _line(2, 'Cup', several: false), _line(3, 'Hat')],
  });
  await tester.pumpWidget(
    ProviderScope(
      overrides: [businessChargesVatProvider.overrideWithValue(false)],
      child: MaterialApp(
        locale: Locale(locale),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: SingleChildScrollView(child: PurchaseOrderLines(order: order))),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  for (final (name, width) in [('table', 1000.0), ('cards', 320.0)]) {
    testWidgets('the line with a code for each size asks for the size in its text: $name', (tester) async {
      await _show(tester, width: width);
      final said = find.text('Say in the text which size you want: the supplier has a code for each');
      expect(said, findsOneWidget);
      expect(find.descendant(of: find.byKey(const ValueKey('purchase-order-line-PO-1-1')), matching: said), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('it is said in the language of the reader', (tester) async {
    await _show(tester, width: 320, locale: 'de');
    expect(find.textContaining('welche Größe Sie möchten'), findsOneWidget);
  });

  test('an order of a server that does not say it has no mark', () {
    expect(PurchaseOrderLine.fromJson(_line(1, 'Hat')).severalCodes, isFalse);
  });
}

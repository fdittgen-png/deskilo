// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Marking an invoice erroneous asks where its goods are: what is chosen beforehand, when the button waits, a list that
// cannot be read, a server of before, and that exactly the answers seen are given back.
import 'package:deskilo/core/help/help_dot.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_void_dialog.dart';
import 'package:deskilo/features/money/providers/goods_with_customer_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/linked_invoices.dart';
import '../../helpers/pump_app.dart';

/// Answers what a test says; throws while [fails].
class _Port implements GoodsWithCustomerPort {
  _Port(this.goods, {this.fails = false});

  final List<GoodsWithCustomer>? goods;
  bool fails;

  @override
  Future<List<GoodsWithCustomer>?> ofInvoice(String workspaceId, String invoiceId) async =>
      fails ? throw StateError('unreadable') : goods;

  @override
  Future<List<GoodsWithCustomer>?> ofCustomer(String workspaceId, String memberId) async => goods;

  @override
  Future<Map<String, Object?>> draftAgain(String workspaceId, String invoiceId) => throw UnimplementedError();
}

/// Four mugs of line [lineId], which left with the invoice, or [onDelivery].
GoodsWithCustomer _mugs(String lineId, {bool onDelivery = false}) => GoodsWithCustomer(
  invoiceId: 'inv-1',
  number: 'F-1',
  lineId: lineId,
  name: 'Mugs',
  quantity: '4',
  unit: 'pcs',
  onDelivery: onDelivery,
  since: DateTime.utc(2026, 12, 15, 12),
  movements: const ['m-1'],
);

/// An invoice that sold goods.
Invoice _invoice() => soldTo('m-1').copyWith(lines: [invoiceLineFromSnapshot(const {
      'kind': 'service',
      'label': 'Mugs',
      'supply': 'goods',
      'amount_cents': 1200,
      'vat_percent': 0,
      'vat_category': 'S',
      'commercial': {
        'version': 1,
        'line_id': 'l-1',
        'quantity': '1',
        'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
        'unit_price': {'amount': '12', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
        'supply': 'goods',
        'tax_facts': <String, Object?>{},
        'amounts': {
          'currency': 'EUR',
          'net_minor': '1200',
          'tax_minor': '0',
          'gross_minor': '1200',
          'rule': 'half_up_per_line',
        },
      },
    })]);

/// Opens the question over [port] in a window [width] wide and answers what it closed with.
Future<List<InvoiceVoidChoice?>> _open(WidgetTester tester, _Port port, {double width = 390, double? textScale}) async {
  final closed = <InvoiceVoidChoice?>[];
  await pumpApp(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () async => closed.add(
          await showDialog<InvoiceVoidChoice>(context: context, builder: (_) => InvoiceVoidDialog(invoice: _invoice())),
        ),
        child: const Text('open'),
      ),
    ),
    overrides: [goodsWithCustomerPortProvider.overrideWithValue(port)],
    size: Size(width, 844),
    textScale: textScale,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return closed;
}

/// Whether the button that marks the invoice erroneous can be pressed.
bool _ready(WidgetTester tester) =>
    tester.widget<FilledButton>(find.byKey(const ValueKey('invoice-void-confirm'))).onPressed != null;

/// Presses what carries [key].
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at $width a delivered line waits for its answer, and the answers seen are given back', (tester) async {
      final closed = await _open(tester, _Port([_mugs('l-1'), _mugs('l-2', onDelivery: true)]), width: width);
      expect(_ready(tester), isFalse);
      await _tap(tester, 'invoice-void-goods-l-2-out');
      expect(_ready(tester), isTrue);
      await _tap(tester, 'invoice-void-confirm');
      expect(closed.single?.goods, {'l-1': GoodsWhere.back, 'l-2': GoodsWhere.out});
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the question about the goods carries the help symbol of its guide section', (tester) async {
    await _open(tester, _Port([_mugs('l-1')]));
    final help = tester.widget<HelpDot>(find.byType(HelpDot));
    expect(help.anchor, 'user.money.invoices.goods-cancelled');
  });

  testWidgets('large text fits', (tester) async {
    await _open(tester, _Port([_mugs('l-1', onDelivery: true)]), textScale: 2);
    expect(find.byKey(const ValueKey('invoice-void-goods-l-1-back')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a list that cannot be read is said, the button waits, and it is read again', (tester) async {
    final port = _Port([_mugs('l-1')], fails: true);
    await _open(tester, port);
    expect(find.byKey(const ValueKey('invoice-void-goods-failed')), findsOneWidget);
    expect(_ready(tester), isFalse);
    port.fails = false;
    await _tap(tester, 'invoice-void-goods-retry');
    expect(_ready(tester), isTrue);
  });

  testWidgets('a server of before asks nothing and gets no answer', (tester) async {
    final closed = await _open(tester, _Port(null));
    expect(find.byKey(const ValueKey('invoice-void-goods-hint')), findsNothing);
    await _tap(tester, 'invoice-void-confirm');
    expect(closed.single, isNotNull);
    expect(closed.single!.goods, isNull);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The whole way of cancelling a credit note: the question is opened from the document, answered and confirmed, exactly the
// answers are sent, and everything that shows the document, its goods and its order is read again. A refusal is said in
// words, and the question asks from a list read anew.
import 'dart:convert';

import 'package:deskilo/app/realtime_invalidations.dart' show invalidationFor;
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/invoice_action_commands.dart';
import 'package:deskilo/features/money/domain/invoice_queries.dart';
import 'package:deskilo/features/money/presentation/invoice_actions.dart';
import 'package:deskilo/features/money/providers/customer_order_providers.dart';
import 'package:deskilo/features/money/providers/goods_with_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/stock/providers/stock_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/linked_invoices.dart';
import '../../helpers/mock_providers.dart' show formatPinOverrides;
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

/// The server: the goods of the credit note, what is sent to cancel it, and how often each page is read.
class _Server extends Fake implements CreditNoteGoodsPort, InvoiceActionCommands, GoodsDeliveryPort, CustomerOrderRepository {
  final reads = <String, int>{};
  final sent = <CreditGoodsAnswers?>[];
  Exception? refusal;

  /// Counts a reading of [what].
  void read(String what) => reads[what] = (reads[what] ?? 0) + 1;

  @override
  Future<List<GoodsOfCreditNote>?> ofCreditNote(String workspaceId, String creditNoteId) async {
    read('goods');
    return const [
      GoodsOfCreditNote(lineId: 'a', name: 'Mugs', quantity: '2', unit: 'pc', place: 'Shelf 1', mayGoAgain: true, closedOrder: 'O-7'),
      GoodsOfCreditNote(lineId: 'b', name: 'Tea', quantity: '1', unit: 'kg', place: 'Main store', mayGoAgain: true),
    ];
  }

  @override
  Future<void> voidInvoice(
    String invoiceId, {
    required String requestId,
    String reason = '',
    GoodsAnswers? goods,
    CreditGoodsAnswers? creditGoods,
  }) async {
    expect((invoiceId, goods), (_note.id, null));
    if (refusal case final refusal?) throw refusal;
    sent.add(creditGoods);
  }

  @override
  Future<List<GoodsDelivery>> deliveries(String workspaceId, GoodsDeliverySource source, String sourceId) async {
    read('deliveries');
    return const [];
  }

  @override
  Future<CustomerOrder> orderById(String workspaceId, String orderId) async {
    read('order');
    throw StateError('nobody looks at it here');
  }

  @override
  Future<OrderHistoryPage> history(String workspaceId, String orderId, {int limit = orderHistoryPageSize, Map<String, Object?>? before}) async {
    read('history');
    return const OrderHistoryPage(events: []);
  }
}

/// The answers of earlier cancellations: nobody asks for one here.
class _NoReceipts extends Fake implements InvoiceQueries {}

/// A credit note over two lines of goods.
final _note = soldTo('m-1').copyWith(creditOfInvoiceId: 'inv-1', totalCents: -1200, lines: [
  invoiceLineFromSnapshot({
    'kind': 'service',
    'label': 'Mugs',
    'amount_cents': -1200,
    'vat_percent': 0,
    'vat_category': 'S',
    'commercial': {
      'version': 1,
      'line_id': 'a',
      'credits_line_id': 'l-1',
      'quantity': '2',
      'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
      'unit_price': {'amount': '6', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
      'supply': 'goods',
      'tax_facts': <String, Object?>{},
      'amounts': {'currency': 'EUR', 'net_minor': '-1200', 'tax_minor': '0', 'gross_minor': '-1200', 'rule': 'half_up_per_line'},
    },
  }),
]);

/// A page that shows what the cancellation changes, and the button of the credit note.
class _Page extends ConsumerWidget {
  const _Page();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ws = _note.workspaceId;
    ref
      ..watch(invoicesProvider)
      ..watch(stockReversibleProvider((workspaceId: ws, movementId: 'm')))
      ..watch(goodsDeliveriesProvider((workspaceId: ws, source: GoodsDeliverySource.order, sourceId: 'o')))
      ..watch(customerOrderProvider((workspaceId: ws, orderId: 'o')))
      ..watch(customerOrderHistoryProvider((workspaceId: ws, orderId: 'o')));
    return Scaffold(
      body: TextButton(onPressed: () => voidInvoiceWithConfirm(context, ref, _note), child: const Text('cancel it')),
    );
  }
}

/// Shows the page over [server].
Future<void> _show(WidgetTester tester, _Server server) => pumpApp(
  tester,
  const _Page(),
  size: const Size(390, 844),
  overrides: [
    ...formatPinOverrides(),
    invalidationLookupProvider.overrideWithValue(invalidationFor),
    creditNoteGoodsPortProvider.overrideWithValue(server),
    invoiceActionCommandsProvider.overrideWithValue(server),
    invoiceQueriesProvider.overrideWithValue(_NoReceipts()),
    goodsDeliveryPortProvider.overrideWithValue(server),
    customerOrderRepositoryProvider.overrideWithValue(server),
    invoicesProvider.overrideWith((ref) async {
      server.read('invoices');
      return const <Invoice>[];
    }),
    stockReversibleProvider.overrideWith((ref, key) async {
      server.read('stock');
      return null;
    }),
  ],
);

/// Opens the question and answers that the mugs stay and the tea went.
Future<void> _answer(WidgetTester tester) async {
  await tester.tap(find.text('cancel it'));
  await tester.pumpAndSettle();
  for (final key in ['invoice-void-goods-a-here', 'invoice-void-goods-b-gone', 'invoice-void-confirm']) {
    await tester.ensureVisible(find.byKey(ValueKey(key)));
    await tester.tap(find.byKey(ValueKey(key)));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets('the answers are sent, the end names a credit note, and all that shows it is read again', (tester) async {
    final server = _Server();
    await _show(tester, server);
    await tester.pumpAndSettle();
    final before = {...server.reads};
    expect(before.keys, unorderedEquals(['invoices', 'stock', 'deliveries', 'order', 'history']));
    await _answer(tester);
    expect(server.sent, [
      {'a': CreditGoodsWhere.here, 'b': CreditGoodsWhere.gone},
    ]);
    expect(find.text(_en.creditVoided), findsOneWidget);
    for (final MapEntry(key: what, value: times) in before.entries) {
      expect(server.reads[what], greaterThan(times), reason: '$what is read again');
    }
  });

  testWidgets('goods that are not there any more are named, and the next question starts anew', (tester) async {
    final server = _Server()
      ..refusal = PostgrestException(
        message: 'not there',
        code: DkCode.dki04,
        details: jsonEncode({'reason': 'goods_not_there', 'goods': 'Tea', 'place': 'Main store'}),
      );
    await _show(tester, server);
    await _answer(tester);
    expect(find.textContaining(_en.creditVoidGoodsNotThere('Tea', 'Main store')), findsOneWidget);
    expect(find.text(_en.creditVoided), findsNothing);
    final read = server.reads['goods']!;

    await tester.tap(find.text('cancel it'));
    await tester.pumpAndSettle();
    expect(server.reads['goods'], greaterThan(read));
    expect(tester.widget<FilledButton>(find.byKey(const ValueKey('invoice-void-confirm'))).onPressed, isNull);
    expect(find.textContaining(_en.invoiceVoidGoodsUnanswered), findsOneWidget);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The goods of an issued invoice are delivered from its page: a part, then the rest, at 360 and at 1440 with the text
// twice as large, and what follows from a delivery is read again. Nothing of it stands there with goods deliveries off, on
// a cancelled invoice, on a credit note, on an invoice without goods and for somebody who does not issue invoices; the
// sheet of the invoice says the same in each of these.
import 'package:deskilo/app/realtime_invalidations.dart' show invalidationFor, realtimeWiringFromApp;
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoice_page.dart';
import 'package:deskilo/features/money/presentation/widgets/invoice_detail_sheet.dart';
import 'package:deskilo/features/money/providers/goods_delivery_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
Finder _key(String key) => find.byKey(ValueKey(key));

/// What an invoice of the tests is.
enum _Kind { sale, cancelled, creditNote, noGoods }

/// An issued invoice for five bags of beans, or one of the [kind] that delivers nothing.
Invoice _invoice([_Kind kind = _Kind.sale]) => Invoice.fromRow({
  'id': 'F-1', 'workspace_id': 'ws-1', 'member_id': 'c-1', 'issuer_member_id': 'm-1', 'number': 'F-1',
  'issued_at': '2026-01-20T09:00:00Z', 'period': '2026-01', 'title': 'Goods', 'currency': 'EUR',
  'total_cents': kind == _Kind.creditNote ? -5000 : 5000,
  'member_name': 'Hafen GmbH', 'member_address': '', 'workspace_name': 'Atelier', 'workspace_address': '', 'issuer_name': 'Ada',
  'signature': '',
  if (kind == _Kind.creditNote) 'credits_invoice_id': 'F-0',
  if (kind == _Kind.cancelled) 'voided_at': '2026-01-21T09:00:00Z',
  'lines': [
    {
      'label': 'Beans 1 kg',
      'amount_cents': kind == _Kind.creditNote ? -5000 : 5000,
      if (kind != _Kind.noGoods)
        'commercial': {
          'version': 1, 'supply': 'goods', 'line_id': 'l1', 'quantity': '5',
          'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
          'unit_price': {'amount': '10', 'currency': 'EUR', 'basis': 'net', 'base_quantity': '1'},
          'amounts': {'currency': 'EUR', 'net_minor': '5000', 'tax_minor': '0', 'gross_minor': '5000'},
        },
    },
  ],
}, clock: (at) => at);

/// The deliveries of the invoice, kept as the server keeps them.
class _Deliveries implements GoodsDeliveryPort {
  final made = <GoodsDelivery>[];

  /// The code the server refuses the next delivery with; null: it takes it.
  String? refuses;

  @override
  Future<List<GoodsDelivery>> deliveries(String workspaceId, GoodsDeliverySource source, String sourceId) async => [...made];

  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async => const DeliveryFacts();

  @override
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
    DeliveryExtras extras = const DeliveryExtras(),
  }) async {
    expect((workspaceId, source, sourceId), ('ws-1', GoodsDeliverySource.invoice, 'F-1'));
    if (refuses case final code?) throw PostgrestException(message: 'no', code: code);
    made.add(GoodsDelivery(id: 'd${made.length + 1}', deliveredAt: DateTime(2026, 1, 22), lines: lines));
    return DeliveryMade(deliveryId: 'd${made.length}', replayed: false);
  }

  @override
  Future<void> track(String workspaceId, String deliveryId, DeliveryCarriage carriage) async {}
}

/// The tables a save named, in the order it named them.
final _saved = <String>[];

/// Opens [home] over [port] for a person with [rights], with goods deliveries on or off.
Future<void> _open(
  WidgetTester tester,
  Widget home,
  Invoice invoice,
  _Deliveries port, {
  bool deliveriesOn = true,
  Set<WorkspacePermission> rights = const {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances},
  Size size = const Size(500, 3000),
  double textScale = 1,
}) async {
  _saved.clear();
  await pumpApp(
    tester,
    home,
    size: size,
    textScale: textScale,
    overrides: [
      // the test hears itself which tables a save names
      for (final o in standardTestOverrides(
        workspace: FakeWorkspaceRepository.withWorkspace(),
        clock: FixedClock(DateTime(2026, 1, 22, 12)),
      ))
        if (!realtimeWiringFromApp.any((wired) => identical(wired, o))) o,
      ...realtimeWiringFromApp.skip(1),
      enabledFeaturesProvider.overrideWithValue(
        AsyncData({
          ...WorkspaceFeature.values.toSet().difference({WorkspaceFeature.goodsDelivery}),
          if (deliveriesOn) WorkspaceFeature.goodsDelivery,
        }),
      ),
      myPermissionsProvider.overrideWithValue(rights),
      invoicesProvider.overrideWith((ref) async => [invoice]),
      invoiceMatchesProvider.overrideWith((ref) async => const {}),
      goodsDeliveryPortProvider.overrideWithValue(port),
      invalidationLookupProvider.overrideWithValue((table, {scopes}) {
        _saved.add(table);
        return invalidationFor(table, scopes: scopes);
      }),
    ],
  );
  await tester.pumpAndSettle();
}

/// The page of [invoice] on its own.
Widget _page(Invoice invoice) => InvoicePage(invoiceId: invoice.id);

/// A page whose button opens the sheet of [invoice].
Widget _sheet(Invoice invoice) => Scaffold(
  body: Consumer(
    builder: (context, ref, _) => TextButton(
      key: const ValueKey('open-sheet'),
      onPressed: () => showInvoiceDetailSheet(
        context,
        ref: ref,
        view: InvoiceDetailView(invoice: invoice, match: null, canIssue: mayIssueInvoices(ref), isEu: false),
      ),
      child: const Text('open'),
    ),
  ),
);

/// Presses [key], scrolled into view first.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.pumpAndSettle();
  await tester.tap(_key(key));
  await tester.pumpAndSettle();
}

/// Delivers [quantity] of the beans in the sheet that Deliver opens; null delivers what is proposed: all that is left.
Future<void> _deliver(WidgetTester tester, {String? quantity}) async {
  await _press(tester, 'goods-deliver');
  if (quantity != null) {
    await tester.enterText(find.descendant(of: _key('goods-deliver-l1'), matching: find.byType(EditableText)), quantity);
  }
  await _press(tester, 'goods-deliver-submit');
}

void main() {
  for (final width in const [360.0, 1440.0]) {
    testWidgets('the page of an issued invoice delivers a part, then the rest, at ${width.toInt()} with large text', (tester) async {
      final port = _Deliveries();
      final invoice = _invoice();
      await _open(tester, _page(invoice), invoice, port, size: Size(width, 6000), textScale: 2);
      expect(find.text(_en.goodsToDeliverTitle), findsOneWidget);
      expect(find.text(_en.goodsLineLeft('5', '5')), findsOneWidget);

      await _deliver(tester, quantity: '2');
      expect(port.made.single.lines.values.single.text, '2');
      expect(find.text(_en.goodsLineLeft('3', '5')), findsOneWidget);
      expect(_saved, containsAll(['goods_deliveries', 'stock_movements', 'invoices']), reason: 'the page, the stock and the list are read again');

      await _deliver(tester);
      expect([for (final d in port.made) d.lines.values.single.text], ['2', '3']);
      expect(find.text(_en.goodsDeliveredTitle), findsOneWidget);
      expect(_key('goods-deliver'), findsNothing, reason: 'nothing is left');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a delivery the server refuses says why, moves nothing, and can be made afterwards', (tester) async {
    final port = _Deliveries()..refuses = DkCode.dkg03;
    final invoice = _invoice();
    await _open(tester, _page(invoice), invoice, port);
    await _deliver(tester, quantity: '2');
    expect(_key('form-sheet-error'), findsOneWidget);
    expect(port.made, isEmpty);

    port.refuses = null;
    await _press(tester, 'goods-deliver-submit');
    expect(_key('form-sheet-error'), findsNothing);
    expect(find.text(_en.goodsLineLeft('3', '5')), findsOneWidget);
  });

  group('the page and the sheet agree', () {
    const viewer = {WorkspacePermission.viewFinances};
    const issuer = {WorkspacePermission.issueInvoices, WorkspacePermission.viewFinances};
    for (final (said, kind, on, rights, shown) in const [
      ('an issued invoice shows its goods', _Kind.sale, true, issuer, true),
      ('with goods deliveries off there is nothing', _Kind.sale, false, issuer, false),
      ('a cancelled invoice has nothing', _Kind.cancelled, true, issuer, false),
      ('a credit note has nothing', _Kind.creditNote, true, issuer, false),
      ('an invoice without goods has nothing', _Kind.noGoods, true, issuer, false),
      ('who does not issue invoices sees nothing', _Kind.sale, true, viewer, false),
    ]) {
      for (final onPage in const [true, false]) {
        testWidgets('$said: ${onPage ? 'page' : 'sheet'}', (tester) async {
          final invoice = _invoice(kind);
          await _open(tester, (onPage ? _page : _sheet)(invoice), invoice, _Deliveries(), deliveriesOn: on, rights: rights);
          if (!onPage) await _press(tester, 'open-sheet');
          expect(onPage ? _key('invoice-page-lines') : _key('invoice-detail-number'), findsOneWidget);
          expect(_key('goods-delivery'), shown ? findsOneWidget : findsNothing);
          expect(_key('invoice-page-delivery'), shown && onPage ? findsOneWidget : findsNothing, reason: 'no empty card');
        });
      }
    }
  });
}

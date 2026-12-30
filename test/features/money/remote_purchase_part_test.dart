// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A purchase order whose supplier is on another server, on its page: sent there first, every state in words with its time,
// taken back while nobody confirmed it, sent once after a lost answer, and nothing of it without the function or the right.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_remote_links.dart';
import 'package:deskilo/core/demo/data/fake_remote_orders.dart';
import 'package:deskilo/core/demo/data/purchase_order_repository.dart';
import 'package:deskilo/core/demo/data/purchases/demo_purchase_rules.dart' show demoRefused;
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/remote_link.dart';
import 'package:deskilo/features/money/domain/remote_order.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/presentation/other_server/remote_purchase_part.dart';
import 'package:deskilo/features/money/providers/purchase_order_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_de.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show SupplierDraft;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _l10n = AppLocalizationsEn();
final _now = DateTime.utc(2026, 12, 3, 9);

/// A draft purchase order, its supplier's connection in some state, and the server between them.
class _Buyer {
  _Buyer._(this.orders, this.suppliers, this.order, this.server);

  /// The buyer with [rounds] of the order behind them.
  static Future<_Buyer> withRounds([List<RemoteOrder> Function(String orderId) rounds = _none]) async {
    final suppliers = FakeSupplierRepository();
    final alpha = await suppliers.save('ws', const SupplierDraft(name: 'Werkhof'));
    final orders = FakePurchaseOrderRepository(suppliers: () => suppliers.suppliers, services: () => const <ServiceItem>[], now: () => _now);
    final order = await orders.save('ws', 'seed', PurchaseOrderDraft(supplierId: alpha, lines: const [
      PurchaseOrderLineDraft(description: 'Mugs', quantity: 12, unitPriceCents: 150),
    ]));
    final server = FakeRemoteOrders(now: () => _now, orders: rounds(order.id));
    server
      ..onSend = (id) async {
        final now = orders.orders.byId(id)!;
        await orders.markSentByLink(id, now.revision, 'sent-${server.requests.length}');
        return (partyId: alpha, business: 'Werkhof', lines: const <RemoteOrderLine>[]);
      }
      ..onBack = (id) async => orders.cameBack(id);
    return _Buyer._(orders, suppliers, order, server);
  }

  static List<RemoteOrder> _none(String orderId) => const [];

  final FakePurchaseOrderRepository orders;
  final FakeSupplierRepository suppliers;
  final PurchaseOrder order;
  final FakeRemoteOrders server;

  /// Shows the part of the page; the connection stands in [link], or there is none.
  Future<void> pump(WidgetTester tester, {RemoteLinkState? link = RemoteLinkState.active, bool on = true, bool right = true,
      Size size = const Size(360, 800), double textScale = 1, Locale? locale}) async {
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpApp(
      tester,
      Scaffold(
        body: SingleChildScrollView(
          child: Consumer(builder: (context, ref, _) {
            final now = ref.watch(purchaseOrdersProvider('ws')).value?.firstOrNull;
            return now == null ? const SizedBox.shrink() : RemotePurchasePart(workspaceId: 'ws', order: now);
          }),
        ),
      ),
      size: size,
      locale: locale,
      overrides: [
        ...standardTestOverrides(
          remoteOrders: server,
          remoteLinks: FakeRemoteLinks(now: () => _now, links: [
            if (link != null)
              RemoteLink(id: 'link', side: RemoteSide.buyer, partyId: order.supplierId, state: link,
                  business: const OtherBusiness(server: 'https://werkhof.example', name: 'Werkhof')),
          ]),
        ),
        purchaseOrderRepositoryProvider.overrideWithValue(orders),
        supplierRepositoryProvider.overrideWithValue(suppliers),
        enabledFeaturesSyncProvider.overrideWithValue({if (on) WorkspaceFeature.businessesOnOtherServers}),
        if (!right) myPermissionsProvider.overrideWithValue(const {WorkspacePermission.manageMembers}),
      ],
    );
    await tester.pumpAndSettle();
  }
}

/// A round of the order [id] in [state].
RemoteOrder _round(String id, RemoteOrderState state, {RemoteOrderCheck? reason, String because = '', List<RemoteOrderLine> lines = const []}) =>
    RemoteOrder(id: 'r', side: RemoteSide.buyer, state: state, sentAt: _now, documentId: id, business: 'Werkhof', reason: reason,
        declinedBecause: because, lines: lines);

/// Presses [key] and lets the page settle.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// The line with the state begins with [words].
void _stands(String words) =>
    expect(find.descendant(of: find.byKey(const ValueKey('remote-purchase-part')), matching: find.textContaining('$words · ')), findsOneWidget);

void main() {
  for (final (size, scale, locale) in const [
    (Size(360, 800), 1.0, null),
    (Size(1200, 900), 1.0, null),
    (Size(360, 800), 2.0, Locale('de')),
    (Size(1200, 900), 2.0, Locale('de')),
  ]) {
    testWidgets('a draft is sent and taken back at ${size.width.round()} px, text $scale, ${locale ?? 'en'}', (tester) async {
      final AppLocalizations words = locale == null ? _l10n : AppLocalizationsDe();
      final buyer = await _Buyer.withRounds();
      await buyer.pump(tester, size: size, textScale: scale, locale: locale);
      expect(find.text(words.otherOrderSend), findsOneWidget);
      await _tap(tester, 'remote-order-send');
      _stands(words.otherOrderSending);
      expect(find.text(words.otherOrderNotAccepted), findsOneWidget);
      expect(find.byKey(const ValueKey('remote-order-send')), findsNothing);
      await _tap(tester, 'remote-order-back');
      expect(find.text(words.otherOrderTakeBackAsk('Werkhof')), findsOneWidget);
      await _tap(tester, 'remote-order-back-confirm');
      _stands(words.otherOrderWithdrawn);
      expect(find.text(words.otherOrderDraftAgain), findsOneWidget);
      expect(find.byKey(const ValueKey('remote-order-send')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('an order that arrived is asked back, and one keeps it when the question is left', (tester) async {
    final buyer = await _Buyer.withRounds((id) => [_round(id, RemoteOrderState.received)]);
    await buyer.pump(tester);
    _stands(_l10n.otherOrderReceived);
    await _tap(tester, 'remote-order-back');
    await _tap(tester, 'remote-order-back-cancel');
    _stands(_l10n.otherOrderReceived);
    await _tap(tester, 'remote-order-back');
    await _tap(tester, 'remote-order-back-confirm');
    _stands(_l10n.otherOrderWithdrawing);
    expect(find.byKey(const ValueKey('remote-order-back')), findsNothing);
  });

  testWidgets('a confirmation says what the supplier chose, line by line', (tester) async {
    final buyer = await _Buyer.withRounds((id) => [
      _round(id, RemoteOrderState.confirmed, lines: const [
        RemoteOrderLine(id: '1', description: 'Mugs', choice: RemoteLineChoice(asWritten: false, name: 'Mug', variant: 'large')),
        RemoteOrderLine(id: '2', description: 'Tea', choice: RemoteLineChoice(asWritten: true)),
        RemoteOrderLine(id: '3', description: 'Spoons'),
      ]),
    ]);
    await buyer.pump(tester);
    _stands(_l10n.otherOrderConfirmed);
    expect(find.text(_l10n.otherOrderChosenItem('Mugs', 'Mug · large')), findsOneWidget);
    expect(find.text(_l10n.otherOrderChosenWritten('Tea')), findsOneWidget);
    expect(find.textContaining('Spoons'), findsNothing);
    expect(find.byKey(const ValueKey('remote-order-back')), findsNothing);
  });

  testWidgets('a declined order says why, is a draft again and can go once more', (tester) async {
    final buyer = await _Buyer.withRounds((id) => [_round(id, RemoteOrderState.declined, because: 'Sold out')]);
    await buyer.pump(tester);
    _stands(_l10n.otherOrderDeclinedBecause('Sold out'));
    expect(find.text(_l10n.otherOrderDraftAgain), findsOneWidget);
    await _tap(tester, 'remote-order-send');
    _stands(_l10n.otherOrderSending);
  });

  testWidgets('a declined order that went another way since says nothing of the refusal any more', (tester) async {
    final buyer = await _Buyer.withRounds((id) => [_round(id, RemoteOrderState.declined, because: 'Sold out')]);
    await buyer.orders.markSentByLink(buyer.order.id, buyer.orders.orders.byId(buyer.order.id)!.revision, 'another-way');
    await buyer.pump(tester);
    expect(find.byKey(const ValueKey('remote-purchase-part')), findsNothing);
    expect(remoteOrderOf(buyer.server.orders, buyer.order.id, draft: false), isNull);
    expect(remoteOrderOf(buyer.server.orders, buyer.order.id), isNotNull);
  });

  testWidgets('please check gives every reason in its own words, until somebody looked at it', (tester) async {
    final said = <String>{};
    for (final reason in RemoteOrderCheck.values) {
      final buyer = await _Buyer.withRounds((id) => [_round(id, RemoteOrderState.check, reason: reason)]);
      await buyer.pump(tester);
      _stands(_l10n.otherOrderCheck);
      said.add(tester.widget<Text>(find.byKey(const ValueKey('remote-order-check'))).data!);
      await _tap(tester, 'remote-order-seen');
      expect(buyer.server.orders.single.seen, isTrue);
      expect(find.byKey(const ValueKey('remote-order-seen')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    }
    expect(said, hasLength(RemoteOrderCheck.values.length));
  });

  testWidgets('a supplier with enough open orders is said in words, and the same order is sent again', (tester) async {
    final buyer = await _Buyer.withRounds((id) => [_round(id, RemoteOrderState.check, reason: RemoteOrderCheck.enoughOpenOrders)]);
    await buyer.pump(tester);
    expect(find.text('The supplier takes no further order until some of the open ones are answered. You can send this one again later.'), findsOneWidget);
    await _tap(tester, 'remote-order-send');
    _stands(_l10n.otherOrderSending);
    expect(buyer.server.orders, hasLength(2));
  });

  testWidgets('after a lost answer the second tap sends the same request, and there is one order', (tester) async {
    final buyer = await _Buyer.withRounds();
    buyer.server.refuseNext = const TransportFailure('lost');
    await buyer.pump(tester);
    await _tap(tester, 'remote-order-send');
    expect(find.byKey(const ValueKey('remote-order-problem')), findsOneWidget);
    await _tap(tester, 'remote-order-send');
    expect(buyer.server.requests, hasLength(2));
    expect(buyer.server.requests.toSet(), hasLength(1));
    expect(buyer.server.orders, hasLength(1));
    _stands(_l10n.otherOrderSending);
  });

  testWidgets('without a connection, or over one that ended, the way is absent; waiting or paused it says why', (tester) async {
    for (final (state, words) in [
      (null, null),
      (RemoteLinkState.ended, null),
      (RemoteLinkState.waitingUs, _l10n.otherOrderWayWaits('Werkhof')),
      (RemoteLinkState.waitingThem, _l10n.otherOrderWayWaits('Werkhof')),
      (RemoteLinkState.pausedUs, _l10n.otherOrderWayPaused('Werkhof')),
      (RemoteLinkState.pausedThem, _l10n.otherOrderWayPaused('Werkhof')),
    ]) {
      final buyer = await _Buyer.withRounds();
      await buyer.pump(tester, link: state);
      expect(find.byKey(const ValueKey('remote-order-send')), findsNothing, reason: '$state');
      expect(find.byKey(const ValueKey('remote-order-no-way')), words == null ? findsNothing : findsOneWidget, reason: '$state');
      if (words != null) expect(find.text(words), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('each refusal to send is said in words, and an e-mail on its way has its own', (tester) async {
    for (final (refusal, words) in [
      (demoRefused(DkCode.dkr17, 'x', {'currency': 'CHF'}), _l10n.refusalOtherOrderCurrency),
      (demoRefused(DkCode.dkr18, 'x', {'problem': 'lines'}), _l10n.refusalOtherOrderSize),
      (demoRefused(DkCode.dkr19, 'x', {'state': 'sending'}), _l10n.refusalOtherOrderUnderWay),
      (demoRefused(DkCode.dkr19, 'x', {'state': 'email'}), _l10n.otherOrderEmailUnderWay),
      (demoRefused(DkCode.dkr22, 'x', {'state': 'sent'}), _l10n.refusalOtherOrderState),
    ]) {
      final buyer = await _Buyer.withRounds();
      buyer.server.refuseNext = refusal;
      await buyer.pump(tester);
      await _tap(tester, 'remote-order-send');
      expect(find.text(words), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('nothing of it without the right to purchases', (tester) async {
    final buyer = await _Buyer.withRounds((id) => [_round(id, RemoteOrderState.declined, because: 'Sold out')]);
    await buyer.pump(tester, right: false);
    expect(find.byKey(const ValueKey('remote-purchase-part')), findsNothing);
  });

  testWidgets('with the function off nothing is sent, but an order under way is still taken back', (tester) async {
    final idle = await _Buyer.withRounds();
    await idle.pump(tester, on: false);
    expect(find.byKey(const ValueKey('remote-purchase-part')), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
    final buyer = await _Buyer.withRounds((id) => [_round(id, RemoteOrderState.received)]);
    await buyer.pump(tester, on: false);
    await _tap(tester, 'remote-order-back');
    await _tap(tester, 'remote-order-back-confirm');
    expect(buyer.server.orders.single.canTakeBack, isFalse);
    expect(find.byKey(const ValueKey('remote-order-send')), findsNothing);
  });
}

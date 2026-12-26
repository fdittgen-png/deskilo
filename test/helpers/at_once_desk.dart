// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An accepted quote with three goods, and the orders and deliveries one press makes of it, whose answers can be lost.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/fake_customer_orders.dart';
import 'package:deskilo/core/demo/data/fake_customer_quotes.dart';
import 'package:deskilo/features/money/application/customer_order_commands.dart';
import 'package:deskilo/features/money/application/deliver_and_invoice.dart';
import 'package:deskilo/features/money/domain/customer_order.dart';
import 'package:deskilo/features/money/domain/customer_quote.dart';
import 'package:deskilo/features/money/domain/delivery_facts.dart';
import 'package:deskilo/features/money/domain/delivery_picks.dart' show DeliveryExtras;
import 'package:deskilo/features/money/domain/goods_delivery.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show ClientException;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// The error of a request whose answer did not come.
final _lost = ClientException('the connection was closed');

/// The Demo's orders; the answer to the command named in [lose] is lost once, after it was carried out.
class LosingOrders extends FakeCustomerOrderRepository {
  LosingOrders({required super.clock, super.vatPercent = 20});

  String? lose;

  /// Refuses every invoice while set.
  OrderRefusal? refuseInvoice;

  /// Whether an order that has its invoice cannot be read.
  bool readsFailAfterInvoice = false;

  /// What an invoice would come to instead of the agreed total; null: the agreed one.
  int? otherTotalCents;

  /// The commands that were carried out.
  final done = <String>[];

  /// The service dates the invoices were prepared with.
  final serviceDates = <DateTime>[];

  Future<T> _answer<T>(String command, Future<T> Function() act) async {
    final value = await act();
    done.add(command);
    if (lose != command) return value;
    lose = null;
    throw _lost;
  }

  @override
  Future<CustomerOrder> orderById(String workspaceId, String orderId) async {
    final order = await super.orderById(workspaceId, orderId);
    return readsFailAfterInvoice && order.invoice != null ? throw _lost : order;
  }

  @override
  Future<OrderFromQuote> fromQuote(String workspaceId, String quoteId) =>
      _answer('fromQuote', () => super.fromQuote(workspaceId, quoteId));

  @override
  Future<OrderConfirmed> confirm(String workspaceId, String orderId, {required int revision, required int version}) =>
      _answer('confirm', () => super.confirm(workspaceId, orderId, revision: revision, version: version));

  @override
  Future<QuoteConversionPrep> prepareInvoice(
    String workspaceId,
    String orderId, {
    required DateTime serviceDate,
    required DateTime dueOn,
  }) async {
    serviceDates.add(serviceDate);
    final prep = await super.prepareInvoice(workspaceId, orderId, serviceDate: serviceDate, dueOn: dueOn);
    return QuoteConversionPrep(
      draftRevision: prep.draftRevision,
      missing: prep.missing,
      acceptedTotalCents: prep.acceptedTotalCents,
      wouldBeTotalCents: otherTotalCents ?? prep.wouldBeTotalCents,
      currency: prep.currency,
      contextChanged: prep.contextChanged,
      reviewDigest: prep.reviewDigest,
    );
  }

  @override
  Future<QuoteConverted> invoice(
    String workspaceId,
    String orderId, {
    required int draftRevision,
    required String requestId,
    String? reviewedDigest,
  }) async {
    if (refuseInvoice case final refusal?) throw refusal;
    return _answer(
      'invoice',
      () => super.invoice(
        workspaceId,
        orderId,
        draftRevision: draftRevision,
        requestId: requestId,
        reviewedDigest: reviewedDigest,
      ),
    );
  }
}

/// Deliveries that keep one per request, as the server does.
class LosingDeliveries implements GoodsDeliveryPort {
  LosingDeliveries(this.orders);

  final LosingOrders orders;
  final made = <String, GoodsDelivery>{};
  bool lose = false;

  /// What the next delivery is refused with.
  Exception? refuse;

  /// How the lines are tracked, by line id; a line kept piece by piece is refused without its pieces, as the server does.
  Map<String, LineTracking> tracked = const {};

  /// The lines whose units bear a code of the customer each.
  Map<String, UnitCodesAsked> unitCodes = const {};

  /// Whether the facts of a delivery cannot be read.
  bool factsLost = false;

  /// What left of each line.
  Map<String, ExactQuantity> taken(String orderId, String? invoiceId) {
    final sum = <String, ExactQuantity>{};
    for (final d in made.values) {
      for (final MapEntry(:key, :value) in d.lines.entries) {
        sum[key] = (sum[key] ?? ExactQuantity.zero) + value;
      }
    }
    return sum;
  }

  @override
  Future<List<GoodsDelivery>> deliveries(String workspaceId, GoodsDeliverySource source, String sourceId) async => [
    if (source == GoodsDeliverySource.order) ...made.values,
  ];

  @override
  Future<DeliveryMade> deliver(
    String workspaceId,
    GoodsDeliverySource source,
    String sourceId, {
    required Map<String, ExactQuantity> lines,
    required String requestId,
    DeliveryExtras extras = const DeliveryExtras(),
  }) async {
    if (refuse case final refusal?) throw refusal;
    for (final MapEntry(key: line, value: quantity) in lines.entries) {
      final how = tracked[line];
      if (how != null && how.byPiece && !how.named && how.piecesOf(quantity) != extras.picks[line]?.length) {
        throw const PostgrestException(message: 'the pieces are not named', code: DkCode.dkj11);
      }
    }
    final replayed = made.containsKey(requestId);
    final delivery = made[requestId] ??= GoodsDelivery(
      id: 'd${made.length + 1}',
      deliveredAt: AtOnceDesk.day,
      deliveredOn: extras.day,
      lines: lines,
    );
    if (lose) {
      lose = false;
      throw _lost;
    }
    return DeliveryMade(deliveryId: delivery.id, replayed: replayed);
  }

  @override
  Future<DeliveryFacts> facts(String workspaceId, GoodsDeliverySource source, String sourceId) async =>
      factsLost ? throw _lost : DeliveryFacts(today: AtOnceDesk.day, lines: tracked, unitCodes: unitCodes);

  @override
  Future<void> track(String workspaceId, String deliveryId, DeliveryCarriage carriage) async {}
}

/// The desk one press is made at: the quotes, the orders and the deliveries.
class AtOnceDesk {
  AtOnceDesk({int vatPercent = 20})
    : quotes = FakeCustomerQuoteRepository(clock: () => day, vatPercent: vatPercent),
      orders = LosingOrders(clock: () => day, vatPercent: vatPercent) {
    orders
      ..quoteOf = quotes.forOrder
      ..deliveredOf = port.taken;
    quotes.orderOf = orders.orderOfQuote;
  }

  static final day = DateTime(2026, 10, 5);
  static const workspaceId = 'w';

  /// Three lines of goods, two of one item.
  static List<StandaloneLine> lines({DateTime? wantedOn}) => [
    for (final (id, item, quantity) in const [('l1', 'mug', '20'), ('l2', 'mug', '5'), ('l3', 'cap', '2')])
      StandaloneLine(
        lineId: id,
        description: 'Goods $id',
        quantity: quantity,
        unitCode: 'C62',
        unitLabel: 'piece',
        unitPrice: '10',
        supply: 'goods',
        itemId: item,
        requestedOn: id == 'l3' ? wantedOn : null,
      ),
  ];

  final FakeCustomerQuoteRepository quotes;
  final LosingOrders orders;
  late final port = LosingDeliveries(orders);

  /// A desk with the quote `quote-1` of [lines], accepted.
  static Future<AtOnceDesk> accepted() async {
    final desk = AtOnceDesk();
    await desk.accept(workspaceId);
    return desk;
  }

  /// Sends the quote of [lines] in [workspace], the last one wanted on [wantedOn], and records that it was accepted.
  Future<void> accept(String workspace, {DateTime? wantedOn}) async {
    quotes.seedSent(workspace, subjectId: 'c-1', lines: lines(wantedOn: wantedOn), issuedOn: day, validUntil: DateTime(2026, 11, 5));
    await quotes.recordDecision(
      workspace,
      'quote-1',
      QuoteDecisionInput(accepted: true, revision: 1, decidedOn: day, source: 'email', evidence: 'by mail'),
    );
  }

  /// Loses the answer to [step] once.
  void lose(String step) => step == 'deliver' ? port.lose = true : orders.lose = step;

  /// The order [id] as it stands now.
  Future<CustomerOrder> order(String id) => orders.orderById(workspaceId, id);

  /// A run over the quote, whose sheet said [saidTotalCents] (270.00 and 20 % VAT when not given).
  DeliverAndInvoice run({int saidTotalCents = 32400}) => DeliverAndInvoice(
    workspaceId: workspaceId,
    orders: CustomerOrderCommands(orders),
    deliveries: port,
    today: () => day,
    dueOn: () => DateTime(2026, 11, 4),
    saidTotalCents: saidTotalCents,
    quoteId: 'quote-1',
  );

  /// One order was confirmed, one delivery made and one invoice issued, whatever was asked again.
  void expectOnce() {
    expect(orders.done.where((c) => c == 'confirm'), hasLength(1));
    expect(orders.done.where((c) => c == 'invoice'), hasLength(1));
    expect(port.made, hasLength(1));
  }
}

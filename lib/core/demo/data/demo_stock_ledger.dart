// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4170 (B) -- the Demo's ONE goods ledger. The reference business keeps a
// small shop stock (beans by the kilogram, oat milk by the litre, mugs, a syrup
// received in thirds of a litre) at a main store with a shelf and at a branch
// shop, with the movements behind each figure, one transfer already on its way
// and one sale of two mugs from the shelf to a customer (#4173: the movement a
// customer return reverses). The Stock screen's reads, a delivery put away from a purchase order and
// the transfer and take-out commands all read and write THIS object, so what
// one does is what the others show: a put-away raises the figure the Stock
// screen reads, a transfer moves it between the places and through the
// in-transit place, and nothing is invented twice. Quantities are exact. A
// source that holds less than asked refuses the whole command and moves
// nothing, as the server does. Another Demo business keeps no ledger.
import 'package:deskilo/features/stock/domain/stock_ledger.dart';
import 'package:deskilo/features/stock/domain/unit_conversions.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show LineTrack, LineTrackKind;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../trace/trace_logger.dart';
import '../demo_names.dart';
import 'demo_stock_candidates.dart';
import 'demo_stock_config_commands.dart';
import 'demo_stock_domain.dart';
import 'demo_stock_ids.dart';
import 'demo_unit_conversions.dart';
import 'money/demo_standalone_invoice_commands.dart' show DemoInvoiceGoods;
import 'till/demo_till_goods.dart';

// #4366 -- the beans are weighed at the counter and sit under their own key colour; the till categories are the shop's shelves, named by their codes (the Demo drawer keeps them).
StockItem get _beans => StockItem(
  id: 'demo-item-beans',
  name: DemoNames.of(DemoName.coffeeBeans),
  unit: 'kg',
  tillCategory: 'coffee',
  quickKeyColour: '#6d4c41',
  soldByWeight: true,
);
StockItem get _milk =>
    StockItem(id: 'demo-item-milk', name: DemoNames.of(DemoName.oatMilk), unit: 'l', tillCategory: 'fresh');
StockItem get _mugs => StockItem( // #4520
  id: 'demo-item-mugs',
  name: DemoNames.of(DemoName.mugs),
  unit: 'piece',
  tillCategory: 'gifts',
  tillShowsStock: true,
);
// #4487 -- the syrup comes in a glass bottle: its deposit goes with it at the till, and is taken back there (#4478).
StockItem get _syrup => StockItem(
  id: 'demo-item-syrup',
  name: DemoNames.of(DemoName.syrup),
  unit: 'l',
  tillCategory: 'coffee',
  depositItemId: _bottleDeposit,
);
StockItem get _bottle =>
    StockItem(id: _bottleDeposit, name: DemoNames.of(DemoName.bottleDeposit), unit: 'piece', tillCategory: 'coffee');
// A T-shirt with no stock yet: the item the Demo's variants are edited on.
const _shirt = StockItem(id: 'demo-item-shirt', name: 'T-shirt', unit: 'piece');
// #4362 -- a gift basket, each piece tagged one by one, and a crate of apples, one tag per crate.
StockItem get _basket => StockItem(id: 'demo-item-basket', name: DemoNames.of(DemoName.giftBasket), unit: 'piece');
// A set the shop packs from its mugs and beans: it has no stock of its own.
StockItem get _coffeeSet => StockItem(
  id: DemoStockLedger.coffeeSetId,
  name: DemoNames.of(DemoName.coffeeSet),
  unit: 'piece',
);
StockItem get _apples => StockItem(id: 'demo-item-apples', name: DemoNames.of(DemoName.applesCrate), unit: 'piece');
// #4442 -- installation cable: bought by the km, counted and sold by the metre through the business's km-to-m conversion.
StockItem get _cable => StockItem(id: 'demo-item-cable', name: DemoNames.of(DemoName.installationCable), unit: 'm');

/// What the shop uses up itself: bought, never sold.
StockItem get _cloths => StockItem(id: 'demo-item-cloths', name: DemoNames.of(DemoName.cleaningCloths), unit: 'piece');
/// What the shop hands out for nothing: sold at a price of 0.
StockItem get _postcards => StockItem(id: 'demo-item-postcards', name: DemoNames.of(DemoName.postcards), unit: 'piece');

/// #4487 -- the Demo's one deposit item: the glass bottle of its syrup.
const _bottleDeposit = 'demo-item-bottle';

/// One movement of the Demo's story: the item, what was stored and entered,
/// the reason, how long ago, where to, and from where (a supplier when none).
typedef _Story = ({
  int n,
  StockItem item,
  String stored,
  String enteredUnit,
  String entered,
  String reason,
  int daysAgo,
  String to,
  String? from,
});

/// #4819 -- built when read: its items are named in the Demo's language.
List<_Story> get _stories => <_Story>[
  (n: 8, item: _mugs, stored: '6', enteredUnit: 'piece', entered: '6', reason: 'transfer', daysAgo: 0, to: DemoStockPlace.transit, from: DemoStockPlace.main),
  (n: 11, item: _cable, stored: '25', enteredUnit: 'm', entered: '25', reason: 'sale', daysAgo: 1, to: DemoStockPlace.customer, from: DemoStockPlace.main),
  (n: 9, item: _mugs, stored: '2', enteredUnit: 'piece', entered: '2', reason: 'sale', daysAgo: 2, to: DemoStockPlace.customer, from: DemoStockPlace.shelf),
  // the goods that are followed: the gift baskets piece by piece, the crates of apples by their lot
  (
    n: 14, item: _apples, stored: '1', enteredUnit: 'piece', entered: '1', reason: 'receipt',
    daysAgo: 2, to: DemoStockPlace.back, from: null,
  ),
  (n: 7, item: _syrup, stored: '0.333333', enteredUnit: 'third', entered: '1', reason: 'receipt', daysAgo: 3, to: DemoStockPlace.main, from: null),
  (n: 6, item: _syrup, stored: '0.333333', enteredUnit: 'third', entered: '1', reason: 'receipt', daysAgo: 4, to: DemoStockPlace.main, from: null),
  (
    n: 12, item: _basket, stored: '5', enteredUnit: 'piece', entered: '5', reason: 'receipt',
    daysAgo: 5, to: DemoStockPlace.main, from: null,
  ),
  (n: 5, item: _syrup, stored: '0.333333', enteredUnit: 'third', entered: '1', reason: 'receipt', daysAgo: 5, to: DemoStockPlace.main, from: null),
  (n: 10, item: _cable, stored: '2000', enteredUnit: 'km', entered: '2', reason: 'receipt', daysAgo: 6, to: DemoStockPlace.main, from: null),
  (n: 4, item: _mugs, stored: '12', enteredUnit: 'piece', entered: '12', reason: 'transfer', daysAgo: 8, to: DemoStockPlace.shelf, from: DemoStockPlace.main),
  (
    n: 13, item: _apples, stored: '1', enteredUnit: 'piece', entered: '1', reason: 'receipt',
    daysAgo: 10, to: DemoStockPlace.shelf, from: null,
  ),
  (n: 3, item: _mugs, stored: '54', enteredUnit: 'piece', entered: '54', reason: 'receipt', daysAgo: 12, to: DemoStockPlace.main, from: null),
  // both lie in the depot, where no journey and no count of the Demo goes
  (
    n: 16, item: _postcards, stored: '150', enteredUnit: 'piece', entered: '150', reason: 'receipt', daysAgo: 14,
    to: DemoStockPlace.depotBack, from: null,
  ),
  (
    n: 15, item: _cloths, stored: '24', enteredUnit: 'piece', entered: '24', reason: 'receipt', daysAgo: 15,
    to: DemoStockPlace.depotBack, from: null,
  ),
  (n: 2, item: _milk, stored: '24', enteredUnit: 'l', entered: '24', reason: 'receipt', daysAgo: 16, to: DemoStockPlace.main, from: null),
  (n: 1, item: _beans, stored: '12.5', enteredUnit: 'kg', entered: '12.5', reason: 'receipt', daysAgo: 20, to: DemoStockPlace.main, from: null),
];

/// The lots of the story's receipts, by the movement's number: those the expiry page names for the same places.
const _lotOfStory = {12: 'BASKET-1', 13: 'APPLES-OLD', 14: 'APPLES-1'};

/// What leaves on a delivery: [quantity] of an item in its inventory unit, of a lot where one is said, for the line [n].
typedef DemoLeaving = ({int n, String itemId, ExactQuantity quantity, String? lotId, String? lotCode});

/// A lot of the ledger and the item it is of.
typedef DemoLedgerLot = ({String itemId, String lotId, String lotCode});

/// The Demo's "today": the story's own fixed day, so the figures never depend
/// on the machine's calendar.
final _anchor = DateTime.utc(2026, 11);

/// #4403 -- one movement to book on the ledger: the domain's own.
typedef DemoStockPost = StockPost;

/// What is left to deliver of one goods line of a customer order, in the line's own unit.
typedef DemoPromisedLine = ({String itemId, String unit, ExactQuantity left});

/// The in-memory goods ledger of the reference business: the domain's [StockLedger], seeded with the story and
/// reading the places and units of the Demo's configuration.
class DemoStockLedger implements DemoInvoiceGoods, DemoCounterGoods {
  DemoStockLedger(this.workspaceId, this._config, [DateTime Function()? now, this.candidates, UnitConversions? conversions]) {
    core = StockLedger(
      workspaceId,
      items: () => itemList,
      places: () => _config.placeMap,
      units: _config.unitsOf,
      conversions: conversions is DemoUnitConversions ? () => conversions.rows(workspaceId) : null,
      clock: now ?? (() => _anchor),
      prefix: 'demo',
    );
    // #4873 -- the seeded story is dated back from the Demo's day (its clock), never from a fixed month after it
    final anchor = now?.call() ?? _anchor;
    for (final s in _stories.reversed) {
      core.book(
        DemoStockPost(
          id: 'demo-stock-movement-${s.n}',
          item: s.item,
          quantity: ExactQuantity.parse(s.stored),
          entered: ExactQuantity.parse(s.entered),
          enteredUnit: s.enteredUnit,
          lotId: switch (_lotOfStory[s.n]) { final code? => 'demo-lot-${code.toLowerCase()}', null => null },
          lotCode: _lotOfStory[s.n],
          from: s.from ?? DemoStockPlace.supplier,
          to: s.to,
          reason: s.reason,
          at: anchor.subtract(Duration(days: s.daysAgo)),
        ),
      );
    }
    core.addTransfer(
      StockTransfer(
        id: 'demo-transfer-1',
        fromLocationId: DemoStockPlace.main,
        fromCode: 'MAIN',
        toLocationId: DemoStockPlace.branch,
        toCode: 'BRANCH',
        status: 'loaded',
        loadedAt: anchor,
        revision: 1,
        lines: [
          StockTransferLine(
            id: 'demo-transfer-line-1',
            itemId: _mugs.id,
            itemName: _mugs.name,
            unit: _mugs.unit,
            loaded: ExactQuantity.parse('6'),
            received: ExactQuantity.zero,
          ),
        ],
      ),
    );
  }

  /// The business that keeps the shop stock.
  final String workspaceId;
  final DemoStockConfigCommands _config;

  /// The ledger every Demo stock fake reads and writes.
  late final StockLedger core;

  /// What the opening stock of an item cost, as it was entered: the quantity and its cost in minor units, or null when
  /// nobody knew it. The Demo keeps one cost per item, so a second opening adds to the first.
  /// The followed goods of the story start with the cost of their receipts.
  final Map<String, ({ExactQuantity quantity, int? totalMinor})> openingCosts = {
    _basket.id: (quantity: ExactQuantity.parse('5'), totalMinor: 11000),
    _apples.id: (quantity: ExactQuantity.parse('2'), totalMinor: 2400),
  };

  /// #4819 -- named in the language the Demo was entered in.
  static List<StockItem> get items => [
    _beans, _milk, _mugs, _syrup, _shirt, _basket, _apples, _bottle, _cable, _cloths, _postcards, //
    _coffeeSet,
  ];

  /// The item the Demo makes of others.
  static const coffeeSetId = 'demo-item-coffee-set';

  /// #4350 -- the services turned into items in this session.
  final DemoStockCandidates? candidates;

  /// The shop's items and the ones its owner has started keeping since.
  List<StockItem> get itemList => [...items, ...?candidates?.added];

  @override
  bool mine(String id) => id == workspaceId;
  DateTime get today => core.today;
  List<StockMovementRow> get movements => core.movements;
  List<StockTransfer> get openTransfers => core.openTransfers;
  StockItem? itemOf(String id) => core.itemOf(id);

  /// Whether the item [id] is sold, by its stock settings.
  bool isSold(String id) => _config.isSold(id);

  /// The name of the item [id]; null when it is none of the business's.
  String? nameOf(String id) => itemOf(id)?.name;

  /// When the stock of the item [id] first moved; null while it never has.
  DateTime? movedSince(String id) => [
    for (final m in movements)
      if (m.itemId == id) m.occurredAt,
  ].fold(null, (first, at) => first == null || at.isBefore(first) ? at : first);
  ExactQuantity balance(String itemId, String place, {String? lotId}) => core.balance(itemId, place, lotId: lotId);

  /// The places with their kind and whether they are virtual, by id.
  Future<Map<String, StockPlaceConfig>> placeConfigs() async => {for (final p in await _config.places(workspaceId)) p.id: p};

  /// The rows the Stock screen reads: what is on hand where, items in the
  /// order of the catalogue, places in the order they were first used.
  Future<List<StockOnHandRow>> onHand({String? itemId, String? locationId}) async =>
      core.onHand(itemId: itemId, locationId: locationId, order: [for (final i in items) i.id]);

  /// The places a filter can name: every active place, the road included.
  Future<List<StockPlace>> filterPlaces() async => [
    for (final p in (await placeConfigs()).values)
      if (p.active) StockPlace(id: p.id, code: p.code, name: p.name),
  ];

  /// Books [p] on the ledger. A real place or the road that holds less than
  /// asked refuses it, whole; a supplier or an opening place is the server's
  /// and holds whatever.
  Future<StockMovementRow> post(DemoStockPost p) async => core.post(p);

  @override
  bool sells(String itemId) => itemOf(itemId) != null;

  /// The unit the item [itemId] is counted in; null for one the ledger does not keep.
  @override
  String? unitOf(String itemId) => itemOf(itemId)?.unit;

  @override
  ExactQuantity? inInventoryUnit(String itemId, String unit, ExactQuantity quantity) {
    final item = itemOf(itemId);
    return item == null ? null : core.tryToInventory(item, quantity, unit);
  }

  /// #4433 -- the goods an issued invoice sells leave the main store for the customer, one sale per line, linked to the
  /// invoice. A line the main store cannot serve refuses them all and moves nothing, as the server does.
  @override
  Future<Map<int, List<LineTrack>>> sellOnInvoice(
    String invoiceId,
    List<({int n, String itemId, ExactQuantity quantity})> lines,
  ) async => _sell(lines, {'invoice': invoiceId});

  /// #4623 -- a delivery from an order: the sale names the delivery, as the server's does (goods_delivery_id).
  @override
  Future<void> sellOnDelivery(String deliveryId, List<({String itemId, ExactQuantity quantity})> lines) =>
      _sell([
        for (final (i, l) in lines.indexed) (n: i + 1, itemId: l.itemId, quantity: l.quantity),
      ], {'goods_delivery': deliveryId});

  /// Takes [goods] out of the place [from] for the customer, one movement each, linked to [causes]. A place that holds less
  /// of one of them refuses them all and moves nothing.
  void leave(String from, List<DemoLeaving> goods, Map<String, String> causes) {
    final wanted = <(String, String?), ExactQuantity>{};
    for (final g in goods) {
      final total = (wanted[(g.itemId, g.lotId)] ?? ExactQuantity.zero) + g.quantity;
      wanted[(g.itemId, g.lotId)] = total;
      if (itemOf(g.itemId) == null || balance(g.itemId, from, lotId: g.lotId) < total) {
        throw StockNotEnough('line ${g.n}');
      }
    }
    for (final g in goods) {
      core.book(DemoStockPost(item: itemOf(g.itemId)!, quantity: g.quantity, from: from, to: DemoStockPlace.customer,
          reason: 'sale', lotId: g.lotId, lotCode: g.lotCode, causes: causes));
    }
  }

  /// Every lot a movement of the ledger names, each once.
  Iterable<DemoLedgerLot> get lots => {
    for (final m in movements)
      if ((m.lotId, m.lotCode) case (final id?, final code?)) (itemId: m.itemId, lotId: id, lotCode: code),
  };

  /// The places goods can be sold from: every active, real one, by its code.
  List<StockPlaceConfig> get sellingPlaces =>
      [for (final p in _config.placeMap.values) if (takesGoods(p.id)) p]..sort((a, b) => a.code.compareTo(b.code));

  /// #4811 -- the goods of a counter sale leave the main store (the business's selling place, MAIN, where the Demo's
  /// tills sell from) for the customer, linked to the receipt, as counter_receipt_finalize posts them.
  @override
  Future<Map<int, List<LineTrack>>> sellAtCounter(String receiptId, List<DemoCounterGoodsLine> lines) =>
      _sell(lines, {'counter_receipt': receiptId});

  /// #4904 -- a product a member consumed on their bill leaves the main store, linked to the confirmed event. An item
  /// the ledger does not keep moves nothing; a shelf that holds less moves nothing either, and says so in the trace.
  Future<void> sellOnCharge(String eventId, String itemId, int quantity) async {
    if (!sells(itemId) || quantity < 1) return;
    try {
      await _sell([(n: 1, itemId: itemId, quantity: ExactQuantity.parse('$quantity'))], {'event': eventId});
    } on StockNotEnough catch (e, st) {
      TraceLogger.instance.warn('stock', 'a consumption the shelf cannot serve moves nothing',
          error: e, stackTrace: st);
    }
  }

  Future<Map<int, List<LineTrack>>> _sell(
    List<({int n, String itemId, ExactQuantity quantity})> lines,
    Map<String, String> causes,
  ) async {
    final short = shortLine([for (final l in lines) (itemId: l.itemId, quantity: l.quantity)]);
    if (short != null) throw StockNotEnough('line ${short + 1}');
    final took = <int, List<LineTrack>>{};
    for (final l in lines) {
      final item = itemOf(l.itemId)!;
      var left = l.quantity;
      // the lots the main store holds, in the order they were received; what they do not hold leaves the loose stock
      for (final lot in core.lotsAt(item.id, DemoStockPlace.main)) {
        if (!(ExactQuantity.zero < left)) break;
        final part = lot.quantity < left ? lot.quantity : left;
        core.book(DemoStockPost(item: item, quantity: part, from: DemoStockPlace.main, to: DemoStockPlace.customer,
            reason: 'sale', lotId: lot.id, lotCode: lot.code, causes: causes));
        (took[l.n] ??= []).add(LineTrack(kind: LineTrackKind.lot, code: lot.code, quantity: part.text));
        left = left - part;
      }
      if (ExactQuantity.zero < left) {
        core.book(DemoStockPost(item: item, quantity: left, from: DemoStockPlace.main, to: DemoStockPlace.customer,
            reason: 'sale', causes: causes));
      }
    }
    return took;
  }

  /// The name of the main store, which sales leave from.
  @override
  String get soldFrom => _config.placeMap[DemoStockPlace.main]!.name;

  /// Whether [placeId] is an active, real place.
  @override
  bool takesGoods(String? placeId) => switch (_config.placeMap[placeId]) {
    final place? => place.active && !place.virtual,
    null => false,
  };

  /// What a credit note gives back goes from the customer to [to], or to the main store, linked to the credit note.
  @override
  Future<void> returnOnCredit(
    String creditId,
    List<({String itemId, ExactQuantity quantity})> lines, {
    String? to,
  }) async {
    for (final l in lines) {
      core.book(DemoStockPost(item: itemOf(l.itemId)!, quantity: l.quantity, from: DemoStockPlace.customer, to: to ?? DemoStockPlace.main, reason: 'return_in', causes: {'invoice': creditId}));
    }
  }

  /// The index of the first of [lines] the main store does not hold (an unknown item included), or null.
  @override
  int? shortLine(List<({String itemId, ExactQuantity quantity})> lines) {
    final wanted = <String, ExactQuantity>{};
    for (final (i, l) in lines.indexed) {
      final total = (wanted[l.itemId] ?? ExactQuantity.zero) + l.quantity;
      wanted[l.itemId] = total;
      if (itemOf(l.itemId) == null || core.held(l.itemId, DemoStockPlace.main) < total) return i;
    }
    return null;
  }
}

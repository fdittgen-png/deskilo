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
import 'package:deskilo/features/stock/domain/stock_reversal_book.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show LineTrack, LineTrackKind;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../codes/dk_code.dart';
import '../../trace/trace_logger.dart';
import '../demo_names.dart';
import 'demo_sold_parts.dart';
import 'demo_stock_candidates.dart';
import 'demo_stock_config_commands.dart';
import 'demo_stock_domain.dart';
import 'demo_stock_ids.dart';
import 'demo_unit_conversions.dart';
import 'money/demo_credit_returns.dart';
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
  tillShowsStock: true,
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
/// [revision] is the composition it comes from, null for an item sold as itself.
typedef DemoLeaving = ({int n, String itemId, ExactQuantity quantity, String? lotId, String? lotCode, int? revision});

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
    core.isComposed = isComposed;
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

  /// What the items are made of; null where nothing is composed.
  DemoMadeOf? madeOf;

  /// The day the lot of an item expires; null where none is known.
  DateTime? Function(String itemId, String lotCode)? expiryOf;

  /// What each sold line took out of stock.
  final DemoSoldBook sold = DemoSoldBook();

  /// Whether [itemId] is made of others today, and so has no stock of its own.
  bool isComposed(String itemId) => madeOf?.composed(itemId) ?? false;

  /// #4350 -- the services turned into items in this session.
  final DemoStockCandidates? candidates;

  /// The shop's items and the ones its owner has started keeping since.
  List<StockItem> get itemList => [...items, ...?candidates?.added];

  /// The items as the pages and the till read them: each with whether it is sold and kept in sizes, by its stock settings.
  List<StockItem> get itemsRead => [
    for (final i in itemList) i.withSale(sellable: isSold(i.id), hasVariants: _config.keepsVariants(i.id)),
  ];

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

  /// Takes [goods] out of the place [from] for the customer, one movement each, linked to [causes], and keeps for the sold
  /// [lines] what each took. A place that holds less of one of them refuses them all and moves nothing.
  List<DemoSoldGoods> leave(
    String from,
    List<DemoLeaving> goods,
    Map<String, String> causes,
    List<DemoCounterGoodsLine> lines,
  ) {
    final wanted = <(String, String?), ExactQuantity>{};
    for (final g in goods) {
      final total = (wanted[(g.itemId, g.lotId)] ?? ExactQuantity.zero) + g.quantity;
      wanted[(g.itemId, g.lotId)] = total;
      final held = itemOf(g.itemId) == null ? null : balance(g.itemId, from, lotId: g.lotId);
      if (held != null && held >= total) continue;
      if (g.revision != null) throw _short(g.itemId, null, from, held ?? ExactQuantity.zero, total);
      throw StockNotEnough('line ${g.n}');
    }
    final all = <DemoSoldGoods>[];
    for (final l in lines) {
      final kept = DemoSoldGoods(documentId: causes.values.first, line: l.n, itemId: l.itemId, quantity: l.quantity);
      for (final g in goods.where((g) => g.n == l.n)) {
        final moved = core.book(DemoStockPost(item: itemOf(g.itemId)!, quantity: g.quantity, from: from,
            to: DemoStockPlace.customer, reason: 'sale', lotId: g.lotId, lotCode: g.lotCode, causes: causes));
        kept.movements.add(DemoSoldMovement(movementId: moved.id, itemId: g.itemId, quantity: g.quantity, from: from,
            lotId: g.lotId, lotCode: g.lotCode, revision: g.revision));
      }
      sold.keep(kept);
      all.add(kept);
    }
    return all;
  }

  /// The returns and the counts of the business: one book, whoever brings the goods back.
  late final StockReversalBook returns = StockReversalBook(core);

  /// Books in that book what the credit note [creditId] brings back on [lines], and answers the movements made.
  List<String> bringBack(String creditId, List<StockReturnLineDraft> lines) =>
      returns.makeReturn('credit-$creditId', StockReturnKind.customer, lines, invoiceId: creditId).movementIds;

  /// What the credit notes brought back, each as a return of that book.
  late final DemoCreditReturns credits = DemoCreditReturns(this);

  /// How much of the movement [id] came back by a return or a correction, less what was undone of those.
  ExactQuantity reversedOf(String id) => returns.backOf(id);

  /// How much of the movement [id] lies here to be sent again: what came back for that, less what was undone of it and what
  /// credit notes took off its order.
  ExactQuantity againOf(String id) => credits.againOf(id);

  /// What of the movement [id] is still out, less [other] that came back beside the book of returns, and of the movements by
  /// which a corrected return put its goods back with the customer.
  List<DemoGoodsOut> stillOut(String id, {ExactQuantity? other}) {
    final moved = core.movement(id), known = returns.reversible([id])[id];
    if (moved == null || known == null) return const [];
    final left = known.remaining - (other ?? ExactQuantity.zero);
    final back = returns.reversible([for (final r in known.reversals) r.movementId]).values;
    return [
      if (left > ExactQuantity.zero) (movementId: id, from: moved.fromLocationId, at: moved.occurredAt, left: left),
      for (final r in back.expand((b) => b.reversals))
        if (r.kind == StockReturnKind.correction.wire) ...stillOut(r.movementId),
    ];
  }

  /// The deliveries of the order that became an invoice: what it credits left on them. Unset, none.
  Iterable<String> Function(String invoiceId) deliveriesOf = (_) => const [];

  /// Told when goods that had left came back. Unset, nobody is told.
  Future<void> Function()? onBack;

  /// What the sold [line] takes at [from] beside the goods already [taken]: a plain item itself, a composed one its
  /// components of today. Lots leave first expiring first, one past its day never, and loose goods after them. A component
  /// that is short answers its `refusal`, a plain item that is short what is missing in `left`.
  ({List<DemoLeaving> goods, ExactQuantity left, PostgrestException? refusal}) choose(
    String from,
    DemoCounterGoodsLine line,
    Iterable<DemoLeaving> taken, {
    bool atTill = false,
  }) {
    final day = DateTime(today.year, today.month, today.day);
    final made = madeOf?.partsOf(line.itemId, line.quantity, day);
    if (made?.unread case final unread?) {
      final refusal = PostgrestException(
        message: 'no conversion for the unit of a component',
        code: DkCode.dkg02,
        hint: nameOf(unread) ?? unread,
      );
      return (goods: const [], left: ExactQuantity.zero, refusal: refusal);
    }
    final parts = made?.parts ?? [(itemId: line.itemId, variantId: null, quantity: line.quantity, revision: null)];
    final goods = <DemoLeaving>[];
    var short = ExactQuantity.zero;
    for (final p in parts) {
      final part = _choosePart(from, line.n, p, [...taken, ...goods], day);
      goods.addAll(part.goods);
      if (part.left <= ExactQuantity.zero) continue;
      if (p.revision == null) {
        short = part.left;
        continue;
      }
      final refusal = _short(p.itemId, p.variantId, from, p.quantity - part.left, p.quantity,
          expired: atTill ? part.expired : null);
      return (goods: const [], left: part.left, refusal: refusal);
    }
    return (goods: goods, left: short, refusal: null);
  }

  /// What the part [p] of the line [n] takes at [from] on [day] beside the goods already [taken], what is missing of it, and
  /// how much of it is past its day; null for one that is not kept in lots.
  ({List<DemoLeaving> goods, ExactQuantity left, ExactQuantity? expired}) _choosePart(
    String from,
    int n,
    DemoPart p,
    List<DemoLeaving> taken,
    DateTime day,
  ) {
    ExactQuantity gone(String? lotId) => taken
        .where((g) => g.itemId == p.itemId && g.lotId == lotId)
        .fold(ExactQuantity.zero, (sum, g) => sum + g.quantity);
    DateTime expires(String code) => expiryOf?.call(p.itemId, code) ?? _never;
    final lots = core.lotsAt(p.itemId, from)..sort((a, b) => expires(a.code).compareTo(expires(b.code)));
    final goods = <DemoLeaving>[];
    var left = p.quantity;
    var expired = ExactQuantity.zero;
    void take(ExactQuantity free, String? lotId, String? code) {
      final part = free < left ? free : left;
      if (part <= ExactQuantity.zero) return;
      goods.add((n: n, itemId: p.itemId, quantity: part, lotId: lotId, lotCode: code, revision: p.revision));
      left = left - part;
    }

    for (final lot in lots) {
      if (expires(lot.code).isBefore(day)) {
        expired = expired + lot.quantity;
      } else {
        take(lot.quantity - gone(lot.id), lot.id, lot.code);
      }
    }
    take(balance(p.itemId, from) - gone(null), null, null);
    return (goods: goods, left: left, expired: lots.isEmpty ? null : expired);
  }

  /// The day of a lot without one: it leaves after every dated lot.
  static final _never = DateTime(9999);

  /// The refusal that names the component [itemId]: [held] of the [asked] is at [from]. At the till a component kept in
  /// lots says how much of it is [expired], everywhere else the place is said.
  PostgrestException _short(String itemId, String? variantId, String from, ExactQuantity held, ExactQuantity asked,
          {ExactQuantity? expired}) =>
      demoComponentShort(
        itemId: itemId,
        name: nameOf(itemId) ?? itemId,
        held: held,
        asked: asked,
        expired: expired,
        place: expired != null ? null : (id: from, name: _config.placeMap[from]?.name ?? from),
      );

  /// Every lot a movement of the ledger names, each once.
  Iterable<DemoLedgerLot> get lots => {
    for (final m in movements)
      if ((m.lotId, m.lotCode) case (final id?, final code?)) (itemId: m.itemId, lotId: id, lotCode: code),
  };

  /// The places goods can be sold from: every active, real one, by its code.
  List<StockPlaceConfig> get sellingPlaces =>
      [for (final p in _config.placeMap.values) if (takesGoods(p.id)) p]..sort((a, b) => a.code.compareTo(b.code));

  /// The place the Demo's tills sell from, the main store; null when it takes no goods any more.
  StockPlaceConfig? get tillPlace => sellingPlaces.where((p) => p.id == DemoStockPlace.main).firstOrNull;

  /// #4811 -- the goods of a counter sale leave the main store (the business's selling place, MAIN, where the Demo's
  /// tills sell from) for the customer, linked to the receipt, as counter_receipt_finalize posts them.
  @override
  Future<Map<int, List<LineTrack>>> sellAtCounter(String receiptId, List<DemoCounterGoodsLine> lines) =>
      _sell(lines, {'counter_receipt': receiptId}, atTill: true);

  /// The goods of the line [line] of the receipt [receiptId] come back to the main store on the correction
  /// [correctionId]: `quantity` of it, in the `unit` it was sold in. What moved nothing when it was sold brings nothing.
  @override
  void takeBackAtCounter(
    String receiptId,
    String correctionId, {
    required int line,
    required ExactQuantity quantity,
    required String unit,
  }) {
    for (final goods in sold.of(receiptId, line: line)) {
      final back = inInventoryUnit(goods.itemId, unit, quantity) ?? quantity;
      _giveBack([goods], back, {'counter_receipt': correctionId}, to: DemoStockPlace.main);
    }
  }

  /// Brings [quantity] of the sold [lines] back, the oldest first, to [to] or to the place each part left; answers what no
  /// line had left to give.
  ExactQuantity _giveBack(List<DemoSoldGoods> lines, ExactQuantity quantity, Map<String, String> causes, {String? to}) {
    var left = quantity;
    for (final goods in lines) {
      final open = goods.quantity - goods.returned;
      final part = open < left ? open : left;
      if (part <= ExactQuantity.zero) continue;
      left = left - part;
      for (final (m, back) in goods.takeBack(part)) {
        core.book(DemoStockPost(item: itemOf(m.itemId)!, quantity: back, from: DemoStockPlace.customer,
            to: to ?? m.from, reason: 'return_in', lotId: m.lotId, lotCode: m.lotCode, causes: causes));
      }
    }
    return left;
  }

  /// #4904 -- a product a member consumed on their bill leaves the main store, linked to the confirmed event. An item
  /// the ledger does not keep moves nothing; a shelf that holds less moves nothing either, and says so in the trace.
  Future<void> sellOnCharge(String eventId, String itemId, int quantity) async {
    if (!sells(itemId) || quantity < 1) return;
    final asked = ExactQuantity.parse('$quantity');
    if (shortLine([(itemId: itemId, quantity: asked)])?.component case final refusal?) {
      TraceLogger.instance.warn('stock', 'a consumption whose component is short moves nothing', error: refusal);
      return;
    }
    try {
      await _sell([(n: 1, itemId: itemId, quantity: asked)], {'event': eventId});
    } on StockNotEnough catch (e, st) {
      TraceLogger.instance.warn('stock', 'a consumption the shelf cannot serve moves nothing',
          error: e, stackTrace: st);
    }
  }

  /// Every sale out of the main store: all [lines] leave, linked to [causes], or none does. Answers the lots each line of a
  /// plain item took.
  Future<Map<int, List<LineTrack>>> _sell(
    List<DemoCounterGoodsLine> lines,
    Map<String, String> causes, {
    bool atTill = false,
  }) async {
    final goods = <DemoLeaving>[];
    for (final l in lines) {
      if (itemOf(l.itemId) == null) throw StockNotEnough('line ${l.n}');
      final chosen = choose(DemoStockPlace.main, l, goods, atTill: atTill);
      if (chosen.refusal case final refusal?) throw refusal;
      if (chosen.left > ExactQuantity.zero) throw StockNotEnough('line ${l.n}');
      goods.addAll(chosen.goods);
    }
    leave(DemoStockPlace.main, goods, causes, lines);
    final took = <int, List<LineTrack>>{};
    for (final g in goods) {
      final code = g.lotCode;
      if (code == null || g.revision != null) continue;
      (took[g.n] ??= []).add(LineTrack(kind: LineTrackKind.lot, code: code, quantity: g.quantity.text));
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

  /// What a credit note gives back of the invoice [soldOn] goes to [to], or to the place it left, linked to the credit note.
  /// Goods no sale of the invoice is known for (its order delivered them) come back as themselves, to the main store.
  @override
  Future<void> returnOnCredit(
    String creditId,
    List<DemoCreditedGoods> lines, {
    String? to,
    String? soldOn,
  }) async {
    credits.take(creditId, lines, to: to, soldOn: soldOn);
    await onBack?.call();
  }

  /// The first of [lines] the main store cannot serve (an unknown item included), with the refusal that names a component;
  /// null when it serves them all.
  @override
  DemoShortLine? shortLine(List<({String itemId, ExactQuantity quantity})> lines, {bool atTill = false}) {
    final goods = <DemoLeaving>[];
    for (final (i, l) in lines.indexed) {
      if (itemOf(l.itemId) == null) return (line: i, component: null);
      final asked = (n: i + 1, itemId: l.itemId, quantity: l.quantity);
      final chosen = choose(DemoStockPlace.main, asked, goods, atTill: atTill);
      if (chosen.refusal != null || chosen.left > ExactQuantity.zero) return (line: i, component: chosen.refusal);
      goods.addAll(chosen.goods);
    }
    return null;
  }
}

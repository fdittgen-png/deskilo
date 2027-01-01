// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the credit notes of the Demo bring back into its stock, as invoice_credit_goods_return and goods_again_credit book it:
// each return is one of the business's returns, so that it can be undone and counted like every other. Goods that lie here
// to be sent again are taken off their order first, and only the rest comes in from the customer.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;

import '../../../../features/stock/domain/stock_reversal_book.dart' show StockReturnLineDraft;
import '../demo_sold_parts.dart';
import '../demo_stock_ids.dart' show DemoStockPlace;
import '../demo_stock_ledger.dart';

/// The goods one line of a credit note credits, in the unit the item is kept in: what it [asked] for, of how much its
/// invoice sold of the item in all ([invoiced]), and the [quantity] of it that is beyond what never left.
typedef DemoCreditedGoods = ({
  String lineId,
  String itemId,
  ExactQuantity quantity,
  ExactQuantity asked,
  ExactQuantity invoiced,
});

/// Goods a credit note brought in: the line of the note, the movement they left the customer from and the one that brought
/// them, and how much of that is not reversed again.
typedef DemoCreditedBack = ({String lineId, String sourceId, String movementId, ExactQuantity still});

/// One credit note: the invoice it credits, its lines, what each brought in, and what it took off an order of goods that
/// lay here to be sent again.
class _Note {
  _Note(this.soldOn, this.lines);

  final String? soldOn;
  final List<DemoCreditedGoods> lines;
  final List<({String lineId, String sourceId, String movementId})> moved = [];
  final Map<String, ExactQuantity> takenOff = {};
}

/// The returns of the credit notes of one business, on its [DemoStockLedger].
class DemoCreditReturns {
  DemoCreditReturns(this._ledger);

  final DemoStockLedger _ledger;
  final Map<String, _Note> _notes = {};

  /// Whether the credit note of this id counts, that is, was not cancelled. Unset, every one does.
  bool Function(String creditId) counts = (_) => true;

  Iterable<_Note> get _live => _notes.entries.where((n) => counts(n.key)).map((n) => n.value);

  static ExactQuantity _sum(Iterable<ExactQuantity> all) => all.fold(ExactQuantity.zero, (a, b) => a + b);
  static ExactQuantity _least(ExactQuantity a, ExactQuantity b) => a < b ? a : b;
  static ExactQuantity _notBelowZero(ExactQuantity q) => q.isNegative ? ExactQuantity.zero : q;

  /// Whether the credit note [creditId] takes goods off its invoice: its customer does not keep them, and it was not cancelled.
  bool takes(String creditId) => _notes.containsKey(creditId) && counts(creditId);

  /// The part of [all] that [part] is of [whole], rounded half up to six decimals.
  static ExactQuantity _share(ExactQuantity all, ExactQuantity part, ExactQuantity whole) => ExactQuantity.fromMicro(
    (all.micro * part.micro * BigInt.two + whole.micro) ~/ (whole.micro * BigInt.two),
  );

  /// How much of the movement [id] lies here to be sent again: what came back for that, less what credit notes took off.
  ExactQuantity againOf(String id) =>
      _ledger.returns.backOf(id, again: true) - _sum([for (final n in _live) n.takenOff[id] ?? ExactQuantity.zero]);

  /// What of the sales [goods] of one item left, by the item and variant that moved.
  static Map<(String, String?), List<DemoSoldMovement>> partsOf(List<DemoSoldGoods> goods) {
    final parts = <(String, String?), List<DemoSoldMovement>>{};
    for (final m in goods.expand((g) => g.movements)) {
      (parts[(m.itemId, m.variantId)] ??= []).add(m);
    }
    return parts;
  }

  /// What the invoice [soldOn] and its deliveries sold of [itemId].
  List<DemoSoldGoods> soldOf(String soldOn, String itemId) => [
    for (final document in {soldOn, ..._ledger.deliveriesOf(soldOn)}) ..._ledger.sold.of(document, itemId: itemId),
  ];

  /// How much of [goods] is open to be sent again, in the unit of what was sold: of an item made of others, as much as of
  /// each part is.
  ExactQuantity _againIn(DemoSoldGoods goods) {
    ExactQuantity? least;
    for (final moved in partsOf([goods]).values) {
      final again = _sum(moved.map((m) => againOf(m.movementId)));
      final part = _share(goods.quantity, again, _sum(moved.map((m) => m.quantity)));
      least = least == null ? part : _least(least, part);
    }
    return least ?? ExactQuantity.zero;
  }

  /// Books what the credit note [creditId] over [soldOn] gives back of [lines]: to [to], or each part to the place it left.
  void take(String creditId, List<DemoCreditedGoods> lines, {String? to, String? soldOn}) {
    final note = _notes[creditId] = _Note(soldOn, lines);
    final drafts = <StockReturnLineDraft>[];
    final from = <String>[];
    for (final itemId in {for (final l in lines) l.itemId}) {
      final mine = [for (final l in lines) if (l.itemId == itemId) l];
      final goods = soldOn == null ? const <DemoSoldGoods>[] : soldOf(soldOn, itemId);
      if (goods.isEmpty) {
        _unknown(creditId, itemId, _sum(mine.map((l) => l.quantity)), to);
        continue;
      }
      for (final (part, quantity) in _due(note, goods, mine.first)) {
        var left = quantity;
        final out = [for (final m in part) ..._ledger.stillOut(m.movementId, other: m.back)]
          // the sales first, then what a corrected return or a cancelled credit note put back with the customer
          ..sort((a, b) => _put(a.movementId) - _put(b.movementId));
        for (final o in out) {
          final some = _least(o.left, left);
          if (some <= ExactQuantity.zero) continue;
          left = left - some;
          from.add(mine.first.lineId);
          drafts.add((
            lineId: '$creditId-${o.movementId}', sourceMovementId: o.movementId, quantity: some.text,
            locationId: to ?? o.from, note: '', again: null, //
          ));
        }
      }
    }
    if (drafts.isEmpty) return;
    for (final (i, id) in _ledger.bringBack(creditId, drafts).indexed) {
      note.moved.add((lineId: from[i], sourceId: drafts[i].sourceMovementId, movementId: id));
    }
  }

  /// Nought for a sale, one for a movement that put goods back with the customer.
  int _put(String movementId) => _ledger.returns.firstLeft(movementId) == movementId ? 0 : 1;

  /// Brings [quantity] of [itemId] in that the ledger never saw leave. Of an item made of others nobody knows the parts.
  void _unknown(String creditId, String itemId, ExactQuantity quantity, String? to) {
    if (quantity <= ExactQuantity.zero || _ledger.isComposed(itemId)) return;
    _ledger.core.book(DemoStockPost(item: _ledger.itemOf(itemId)!, quantity: quantity, from: DemoStockPlace.customer,
        to: to ?? DemoStockPlace.main, reason: 'return_in', causes: {'invoice': creditId}));
  }

  /// How much of each part of [goods] the credit note [note] still brings in from the customer. [line] says what the invoice
  /// sold of the item. What the live credit notes reach is taken off the order where it lies here to be sent again.
  List<(List<DemoSoldMovement>, ExactQuantity)> _due(_Note note, List<DemoSoldGoods> goods, DemoCreditedGoods line) {
    final gone = _sum(goods.map((g) => g.quantity));
    final again = _sum(goods.map(_againIn));
    // open: as much of it as the invoice still misses at the customer
    final rest = _least(again, _notBelowZero(line.invoiced - (gone - again)));
    final due = gone - again + rest;
    if (due <= ExactQuantity.zero) return const [];
    final reached = _least(line.invoiced, _sum([
      for (final n in _live)
        if (n.soldOn == note.soldOn)
          for (final l in n.lines)
            if (l.itemId == line.itemId) l.asked,
    ]));
    final parts = partsOf(goods).values.toList();
    ExactQuantity soldIn(List<DemoSoldMovement> part) => _sum(part.map((m) => m.quantity));
    ExactQuantity backIn(List<DemoSoldMovement> part) =>
        _sum(part.map((m) => m.back + _ledger.returns.backOf(m.movementId)));

    // of an item made of others, the part of which most came back decides
    var off = rest;
    for (final part in parts) {
      off = _least(off, _notBelowZero(reached - (_share(gone, backIn(part), soldIn(part)) - again)));
    }
    final back = [for (final part in parts) backIn(part)];
    _takeOff(note, goods, off);
    final open = again - off;
    // what never left is credited before what is at the customer
    final fetched = _notBelowZero(reached - _notBelowZero(line.invoiced - due));
    return [
      for (final (i, part) in parts.indexed)
        (
          part,
          // goods sent again count on neither side: neither as sold twice nor as brought back
          _share(_share(soldIn(part), due, gone), fetched, due) - (back[i] - _share(soldIn(part), open, gone)),
        ),
    ];
  }

  /// Takes [quantity] of what lies here of [goods] off their order for [note], from the last delivery first.
  void _takeOff(_Note note, List<DemoSoldGoods> goods, ExactQuantity quantity) {
    var left = quantity;
    for (final g in goods.reversed) {
      final some = _least(_againIn(g), left);
      if (some <= ExactQuantity.zero) continue;
      left = left - some;
      for (final moved in partsOf([g]).values) {
        var part = _share(_sum(moved.map((m) => m.quantity)), some, g.quantity);
        for (final m in moved) {
          final off = _least(againOf(m.movementId), part);
          if (off <= ExactQuantity.zero) continue;
          part = part - off;
          note.takenOff[m.movementId] = (note.takenOff[m.movementId] ?? ExactQuantity.zero) + off;
        }
      }
    }
  }

  /// What the credit note [creditId] brought in that still lies here, by its lines.
  List<DemoCreditedBack> backOf(String creditId) => [
    for (final m in _notes[creditId]?.moved ?? const <({String lineId, String sourceId, String movementId})>[])
      if (_ledger.returns.leftOf(m.movementId) case final still when still > ExactQuantity.zero)
        (lineId: m.lineId, sourceId: m.sourceId, movementId: m.movementId, still: still),
  ];

  /// The line [lineId] of the credit note [creditId] and the invoice it credits.
  ({String soldOn, DemoCreditedGoods goods})? lineOf(String creditId, String lineId) => switch (_notes[creditId]) {
    _Note(:final soldOn?, :final lines) => (soldOn: soldOn, goods: lines.firstWhere((l) => l.lineId == lineId)),
    _ => null,
  };
}

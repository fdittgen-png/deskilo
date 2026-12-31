// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A shared order as the server keeps it, what one side asks the other to change on it, and how the lines of its two
// documents belong together.

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import '../demo_table.dart';
import 'demo_orders_domain.dart';

/// Why a document cannot take what was agreed: the reason, and the line and the bill that hold it, which only the buyer
/// reads.
typedef SharedOrderHold = ({CounterpartSyncReason reason, int? line, String bill});

/// Where a change stands.
enum SharedOrderChangeState {
  /// It waits for the other side.
  waiting,

  /// It came into the document.
  applied,

  /// A person refused it, or the document could not take it.
  refused,

  /// A newer one took its place.
  superseded,
}

/// What one side changed or wishes on a joined order.
class SharedOrderChange {
  SharedOrderChange({
    required this.id,
    required this.number,
    required this.side,
    required this.kind,
    required this.terms,
    required this.reason,
    required this.madeAt,
    this.requestId,
    this.revision,
  });

  final String id;

  /// Its number at the side that made it.
  final int number;
  final CounterpartSide side;
  final CounterpartAskKind kind;

  /// What it asks for; null for a cancellation. A wish follows the prices of its order.
  CounterpartTerms? terms;
  final String reason;
  final DateTime madeAt;

  /// The request that made it; null when it came with a command of the own document.
  final String? requestId;

  /// The revision of the document it was said from; null for a wish, which has none.
  final int? revision;
  SharedOrderChangeState state = SharedOrderChangeState.waiting;

  /// The limit it was weighed by where the side that answers takes over by itself, and why it asks.
  WeighedChange? weighed;

  /// When the other side agreed; the seller's draft may still wait to be confirmed then.
  DateTime? agreedAt;
  DateTime? answeredAt;

  /// Why a person refused it.
  String answerReason = '';

  /// Why the document could not take it.
  CounterpartSyncReason? refusal;
  bool automatic = false;

  /// The request that answered it.
  String? answeredRequest;

  bool get waits => state == SharedOrderChangeState.waiting;

  /// Ends it as [end], at [at].
  void close(SharedOrderChangeState end, DateTime at, {CounterpartSyncReason? because}) {
    state = end;
    answeredAt = at;
    refusal = because;
  }
}

/// A delivery of the seller as the buyer was told it: [id] is the seller's own, by which it is known when it is told again;
/// nobody reads it. [again] is what of each line, by its number, went back to be sent again.
typedef ToldDelivery = ({String id, SentDelivery said, Map<int, ExactQuantity> again});

/// One shared order as the server keeps it, read by both businesses.
class SharedOrderRow {
  SharedOrderRow(this.id, this.seller, this.buyer, this.origin, this.services);

  final String id;
  final String seller;
  final String buyer;
  final CounterpartKind origin;

  /// The lines that are services and need no item.
  final Set<String> services;
  final Map<CounterpartKind, String> documents = {};
  final Map<String, String> items = {};
  final List<CounterpartVersion> versions = [];
  int revision = 1;
  CounterpartState state = CounterpartState.proposed;

  /// Whether it was accepted by itself.
  bool automatic = false;

  /// The request that sent it back.
  String? answered;

  /// Every change of either side, the oldest first.
  final List<SharedOrderChange> changes = [];

  /// The purchase order line of each line of the seller's terms, by their ids.
  Map<String, String> matches = {};

  /// The bills that were there when an agreed change added a line, by the line's number: they do not charge it.
  final Map<int, Set<String>> billsBefore = {};

  /// What the buyer was told of the seller's deliveries, the first one first; it keeps them when the link ends.
  final DemoTable<ToldDelivery> told = DemoTable((t) => t.id);

  /// How many deliveries the buyer had been told of when it last booked goods of a line, by the line's number: a later one
  /// is none of the booked, as long as the earlier ones cover them.
  final Map<int, int> toldAtBooking = {};

  /// How the two stood when something was last said, answered or written; an ended link keeps it.
  CounterpartSyncState syncState = CounterpartSyncState.inSync;
  CounterpartSyncReason? syncReason;

  /// The line and the bill behind [syncReason].
  SharedOrderHold? hold;

  /// Whether it was made from the document [documentId] of [kind].
  bool isOf(CounterpartKind kind, String documentId) => origin == kind && documents[kind] == documentId;

  /// Whether it stands between these two businesses.
  bool isBetween(({String seller, String buyer}) pair) => seller == pair.seller && buyer == pair.buyer;

  /// The business that proposed it.
  String get sender => origin == CounterpartKind.purchaseOrder ? buyer : seller;

  /// The side that received the proposal.
  CounterpartSide get receiver =>
      origin == CounterpartKind.purchaseOrder ? CounterpartSide.seller : CounterpartSide.buyer;

  /// The business on [side].
  String businessOf(CounterpartSide side) => side == CounterpartSide.seller ? seller : buyer;

  /// The side of the business [workspaceId]; null when it is neither.
  CounterpartSide? sideOf(String workspaceId) =>
      CounterpartSide.values.where((s) => businessOf(s) == workspaceId).firstOrNull;

  /// The change of [side] that waits; null for none.
  SharedOrderChange? waiting(CounterpartSide side) => changes.where((c) => c.side == side && c.waits).firstOrNull;
}

/// The other one of the two sides.
CounterpartSide otherSide(CounterpartSide side) =>
    side == CounterpartSide.seller ? CounterpartSide.buyer : CounterpartSide.seller;

/// A line of the seller beside the line of the buyer it belongs to; one is null for a line only the other has.
typedef PairedLines = ({CounterpartLine? sale, CounterpartLine? purchase});

/// The lines of [sales] beside those of [purchase]: by [matches] or by one id, and what is left by its words, first come
/// first, because a draft that was saved again has new lines.
List<PairedLines> pairedLines(Map<String, String> matches, CounterpartTerms? sales, CounterpartTerms? purchase) {
  final left = [...?purchase?.lines], alone = <CounterpartLine>[];
  CounterpartLine? take(bool Function(CounterpartLine line) test) {
    final found = left.where(test).firstOrNull;
    left.remove(found);
    return found;
  }

  final paired = <PairedLines>[];
  for (final sale in sales?.lines ?? const <CounterpartLine>[]) {
    final own = take((l) => l.id == matches[sale.id]) ?? take((l) => l.id == sale.id);
    own == null ? alone.add(sale) : paired.add((sale: sale, purchase: own));
  }
  for (final sale in alone) {
    paired.add((sale: sale, purchase: take((l) => sameWords(sale, l))));
  }
  return [...paired, for (final l in left) (sale: null, purchase: l)];
}

/// Whether two lines name the same thing.
bool sameWords(CounterpartLine a, CounterpartLine b) => a.description == b.description && a.unit == b.unit;

/// [line] with what is given here in place of its own; [pricedAs] is the line whose price it gets.
CounterpartLine lineWith(
  CounterpartLine line, {
  String? match,
  num? quantity,
  CounterpartLine? pricedAs,
}) => CounterpartLine(
  id: line.id,
  description: line.description,
  quantity: quantity ?? line.quantity,
  unitPriceCents: (pricedAs ?? line).unitPriceCents,
  unit: line.unit,
  unitCode: line.unitCode,
  articleCode: line.articleCode,
  priced: line.priced || pricedAs != null,
  priceWithVat: (pricedAs ?? line).priceWithVat,
  match: match ?? line.match,
);

/// [terms] with [lines] and [wantedOn], their total worked out again.
CounterpartTerms termsWith(CounterpartTerms terms, List<CounterpartLine> lines, {required DateTime? wantedOn}) =>
    CounterpartTerms(
      reference: terms.reference,
      currency: terms.currency,
      netCents: lines.fold(0, (sum, l) => sum + l.netCents),
      lines: lines,
      validUntil: terms.validUntil,
      wantedOn: wantedOn,
    );

/// [terms] of the side [of], each line naming the line of [mine], the reader's own, it belongs to.
CounterpartTerms? matchedTerms(
  Map<String, String> matches,
  CounterpartTerms? terms,
  CounterpartTerms? mine, {
  required CounterpartSide of,
}) {
  if (terms == null) return null;
  final seller = of == CounterpartSide.seller;
  final own = {
    for (final p in pairedLines(matches, seller ? terms : mine, seller ? mine : terms))
      if (seller ? p.sale : p.purchase case final theirs?) theirs.id: seller ? p.purchase?.id : p.sale?.id,
  };
  return termsWith(terms, [for (final l in terms.lines) lineWith(l, match: own[l.id])], wantedOn: terms.wantedOn);
}

/// Whether the seller's and the buyer's terms are the same, which they are only in one currency; a line without a price
/// agrees with none.
bool termsAgree(Map<String, String> matches, CounterpartTerms? sales, CounterpartTerms? purchase) {
  if (sales == null || purchase == null || sales.currency != purchase.currency) return false;
  if (!sales.priced || !purchase.priced) return false;
  if (pairedLines(matches, sales, purchase).any((p) => p.sale == null || p.purchase == null)) return false;
  final change = counterpartDifference(
    purchase,
    counterpartOnOwnLines(matchedTerms(matches, sales, purchase, of: CounterpartSide.seller)!),
  );
  return !change.dates && change.changed.isEmpty;
}

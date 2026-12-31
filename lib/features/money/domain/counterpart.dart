// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One quote or order that two linked businesses share: what one proposed, what the other answered, and its terms. The
// terms are all either side reads of the other's document.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'counterpart_shipment.dart';
import 'counterpart_sync.dart';
import 'link_auto_accept.dart';
import 'order_line_variant.dart';
import 'purchase_line_amounts.dart';
import 'purchase_match.dart' show orderQuantityOf;

export 'counterpart_shipment.dart';
export 'counterpart_sync.dart';
export 'link_auto_accept.dart';

/// The side of the open business in a shared order.
enum CounterpartSide { seller, buyer }

/// The document a proposal was made from.
enum CounterpartKind {
  quote('quote'),
  salesOrder('sales_order'),
  purchaseOrder('purchase_order');

  const CounterpartKind(this.wire);

  /// The kind in the server's word.
  final String wire;

  /// The kind the server names [wire]; a quote, a sales order or a purchase order.
  static CounterpartKind of(String wire) => values.firstWhere((k) => k.wire == wire);
}

/// Where a proposal stands.
enum CounterpartState {
  /// Sent, and not answered.
  proposed,

  /// Accepted: both businesses have their document.
  linked,

  /// Sent back with a reason.
  refused,

  /// The link between the businesses has ended; the documents stay.
  ended,

  /// A state of a newer server: nothing is offered.
  unknown;

  /// The state the server names [wire].
  static CounterpartState of(String wire) => values.asNameMap()[wire] ?? unknown;
}

/// Whether a line of a proposal has an item at the business that received it.
enum CounterpartLineItem {
  mapped,
  service,
  unmapped,

  /// An answer of a newer server: nothing is offered.
  unknown;

  /// The answer the server names [wire].
  static CounterpartLineItem of(String wire) => values.asNameMap()[wire] ?? unknown;
}

/// One line of the shared terms.
@immutable
class CounterpartLine {
  const CounterpartLine({
    required this.id,
    required this.description,
    required this.quantity,
    required this.unitPriceCents,
    this.unit = '',
    this.unitCode = '',
    this.articleCode = '',
    this.priced = true,
    this.priceWithVat,
    this.match,
  });

  /// Reads one line of a payload.
  factory CounterpartLine.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counterparts_v1 line');
    return CounterpartLine(
      id: r.string('id'),
      // the variant stands beside the text: whoever reads the line reads both
      description: withVariantName(r.stringOr('description'), r.stringOr('variant')),
      quantity: num.parse('${r.raw('quantity')}'),
      unitPriceCents: r.intOrNull('unit_price_cents') ?? 0,
      priced: r.intOrNull('unit_price_cents') != null,
      priceWithVat: switch (r.objectOrNull('price_with_vat')) {
        final p? => (cents: p.integer('cents'), percent: double.parse('${p.raw('percent')}')), // the terms say it as text
        null => null,
      },
      unit: r.objectOrNull('unit')?.stringOrNull('label') ?? '',
      unitCode: r.objectOrNull('unit')?.stringOrNull('code') ?? '',
      articleCode: r.stringOrNull('article_code')?.trim() ?? '',
      match: r.stringOrNull('match'),
    );
  }

  final String id;
  final String description;
  final num quantity;
  /// The price of one before VAT, in whole cents: what every server says.
  final int unitPriceCents;

  /// The price as it was typed with the VAT in it, and the percent of that VAT; null where the price is one before VAT.
  final ({int cents, double percent})? priceWithVat;

  /// The unit as the sender names it; empty for none.
  final String unit;

  /// The unit in the code of the business that wrote the line; empty for none.
  final String unitCode;

  /// The supplier's article code; empty when the line names none.
  final String articleCode;

  /// Whether the line names a price: one the buyer wishes for has none until the seller says it.
  final bool priced;

  /// The id of the line of the reader's own document this one belongs to; null for none.
  final String? match;

  /// The line's amount before VAT: of a price with VAT the VAT leaves the amount, not the price of one.
  int get netCents => netCentsOf(quantity);

  /// What [quantity] of it comes to before VAT.
  int netCentsOf(num quantity) => purchaseLineAmounts(
    quantity: orderQuantityOf(quantity),
    unitPriceCents: priceWithVat?.cents ?? unitPriceCents,
    percent: priceWithVat?.percent,
    priceGross: priceWithVat != null,
  ).netCents;

  /// Whether the price is the one of [other], as the server compares two lines: before VAT, and with VAT where both say it. Where only one
  /// says it, the lines come to the same amount before VAT but for the cent of one rounding.
  bool samePrice(CounterpartLine other) =>
      unitPriceCents == other.unitPriceCents &&
      ((priceWithVat == null) == (other.priceWithVat == null)
          ? priceWithVat == other.priceWithVat
          : (netCents - other.netCents).abs() <= 1);
}

/// The terms the two businesses share: nothing else of a document passes between them.
@immutable
class CounterpartTerms {
  const CounterpartTerms({
    required this.reference,
    required this.currency,
    required this.netCents,
    required this.lines,
    this.validUntil,
    this.wantedOn,
  });

  /// Reads a payload.
  factory CounterpartTerms.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counterparts_v1 payload');
    return CounterpartTerms(
      reference: r.stringOr('reference'),
      currency: r.string('currency'),
      netCents: r.intOrNull('net_cents') ?? 0,
      validUntil: r.dateTimeOrNull('valid_until'),
      wantedOn: r.dateTimeOrNull('wanted_on'),
      lines: [for (final l in r.listOrAbsent('lines')) CounterpartLine.fromJson(l)],
    );
  }

  final String reference;
  final String currency;
  final int netCents;
  final DateTime? validUntil;
  final DateTime? wantedOn;
  final List<CounterpartLine> lines;

  /// Whether every line has a price, so that [netCents] is the total of all of them.
  bool get priced => lines.every((l) => l.priced);
}

/// What the server found different in a version against the one before it: the ids of the lines, in their order. The
/// words before and after stand in the terms of the two versions.
typedef CounterpartChange = ({
  int netCentsBefore,
  bool dates,
  List<String> added,
  List<String> removed,
  List<String> changed,
});

/// One version of a proposal, and why it was sent back when it was.
@immutable
class CounterpartVersion {
  const CounterpartVersion({
    required this.version,
    required this.terms,
    required this.proposedAt,
    this.reason = '',
    this.change,
  });

  /// Reads one entry of a row's versions.
  factory CounterpartVersion.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counterparts_v1 version');
    return CounterpartVersion(
      version: r.integer('version'),
      terms: CounterpartTerms.fromJson(r.raw('payload')),
      proposedAt: r.dateTime('proposed_at'),
      reason: r.stringOr('reason'),
      change: _changeOf(r.objectOrEmpty('change')),
    );
  }

  /// The change the server names; null for the first version, which has no amount before it.
  static CounterpartChange? _changeOf(Map<String, Object?> json) {
    final r = JsonReader.of(json, context: 'counterparts_v1 change');
    final before = r.intOrNull('net_cents_before');
    if (before == null) return null;
    List<String> ids(String key) => [for (final id in r.listOrAbsent(key)) '$id'];
    return (
      netCentsBefore: before,
      dates: r.isTrue('dates'),
      added: ids('added'),
      removed: ids('removed'),
      changed: ids('changed'),
    );
  }

  final int version;
  final CounterpartTerms terms;
  final DateTime proposedAt;
  final String reason;

  /// What changed since the version before; null for the first one.
  final CounterpartChange? change;
}

/// One order two linked businesses share, as the open business sees it.
@immutable
class Counterpart {
  const Counterpart({
    required this.id,
    required this.side,
    required this.partner,
    required this.origin,
    required this.received,
    required this.state,
    required this.version,
    required this.revision,
    required this.terms,
    required this.proposedAt,
    this.partnerId,
    this.accepted = false,
    this.automatic = false,
    this.canAnswer = false,
    this.canAddItems = false,
    this.reason = '',
    this.documents = const {},
    this.versions = const [],
    this.items = const {},
    this.sync,
    this.shipment,
  });

  /// Reads one row of `counterparts_v1`.
  factory Counterpart.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'counterparts_v1');
    final documents = r.objectOrEmpty('documents');
    return Counterpart(
      id: r.string('id'),
      side: r.string('side') == 'seller' ? CounterpartSide.seller : CounterpartSide.buyer,
      partnerId: r.stringOrNull('partner_id'),
      partner: r.stringOr('partner_name'),
      origin: CounterpartKind.of(r.string('origin')),
      received: r.isTrue('received'),
      state: CounterpartState.of(r.string('state')),
      version: r.integer('version'),
      revision: r.integer('revision'),
      terms: CounterpartTerms.fromJson(r.raw('payload')),
      proposedAt: r.dateTime('proposed_at'),
      accepted: r.stringOrNull('answered_at') != null && r.stringOr('reason').isEmpty,
      automatic: r.isTrue('automatic'),
      canAnswer: r.isTrue('can_answer'),
      canAddItems: r.isTrue('can_add_items'),
      reason: r.stringOr('reason'),
      documents: {
        for (final kind in CounterpartKind.values)
          if (documents[kind.wire] case final String id) kind: id,
      },
      versions: [
        for (final v in r.listOrAbsent('versions'))
          CounterpartVersion.fromJson(v),
      ],
      items: {
        for (final l in r.listOrAbsent('lines'))
          if (JsonReader.of(l, context: 'counterparts_v1 lines') case final e)
            e.string('id'): (state: CounterpartLineItem.of(e.string('item')), itemId: e.stringOrNull('item_id')),
      },
      sync: CounterpartSync.of(r),
      shipment: CounterpartShipment.of(r.objectOrNull('shipment')),
    );
  }

  final String id;
  final CounterpartSide side;

  /// The business a new version goes to; null on a proposal the open business received.
  final String? partnerId;

  /// The name of the other business.
  final String partner;
  final CounterpartKind origin;

  /// Whether the open business received the proposal; else it sent it.
  final bool received;
  final CounterpartState state;
  final int version;

  /// The revision of the sender's document the current version was made from.
  final int revision;
  final CounterpartTerms terms;
  final DateTime proposedAt;

  /// Whether it was accepted, also after its link ended: the document is offered to nobody else then.
  final bool accepted;

  /// Whether the open business accepted it by itself; the business that sent it never reads this.
  final bool automatic;

  /// Whether the open business can answer now.
  final bool canAnswer;

  /// Whether a line can become an item of the open business.
  final bool canAddItems;

  /// Why it was sent back; empty when it was not.
  final String reason;

  /// The documents of the open business, by kind.
  final Map<CounterpartKind, String> documents;

  /// Every version, the oldest first and the current one last.
  final List<CounterpartVersion> versions;

  /// The item of each line at the business that received the proposal, by the line's id.
  final Map<String, ({CounterpartLineItem state, String? itemId})> items;

  /// How the two documents stand to each other; null before both have one, and on a server that does not compare them.
  final CounterpartSync? sync;

  /// What the seller says it ships, at the buyer; null while it said nothing, at the seller, and on a server that does
  /// not tell it.
  final CounterpartShipment? shipment;
}

/// Whether the other business reads what the seller of [order] ships now: the order is joined, both businesses share
/// orders (else the server sends no `theirs`), and neither document is a draft or cancelled, nor the buyer's closed.
bool sellerShipmentTold(Counterpart order) {
  /// Whether a document that stands as [state] takes part.
  bool stands(CounterpartDocumentState? state) =>
      state == CounterpartDocumentState.stands || state == CounterpartDocumentState.unstated;
  final sync = order.sync;
  return order.side == CounterpartSide.seller &&
      order.state == CounterpartState.linked &&
      stands(sync?.mine.state) &&
      stands(sync?.theirs?.state) &&
      sync?.reason != CounterpartSyncReason.closed;
}

/// The shared order of the document [documentId] of [kind] among [rows]: one that stands before one that has ended; null
/// when it is not shared, or [rows] could not be read.
Counterpart? counterpartOf(List<Counterpart>? rows, CounterpartKind kind, String documentId) {
  final own = [
    for (final r in rows ?? const <Counterpart>[]) // empty-ok: a document whose shared order cannot be read is shown as any other
      if (r.documents[kind] == documentId) r,
  ];
  return own.where((r) => r.state != CounterpartState.ended).firstOrNull ?? own.firstOrNull;
}

/// One line of an order as the buyer wishes it: a line it has by its [id] with another quantity, or a new one, without
/// an id, by its words. It names no price.
typedef CounterpartWish = ({String? id, num quantity, String description, String unit, String articleCode});

/// What an accepted proposal made at the business that accepted it.
typedef MadeCounterpart = ({CounterpartKind kind, String documentId});

/// What an added item did to the line of the order that was made from the proposal.
enum AddedOrderLine {
  /// There is no order yet, or its line names the item.
  named,

  /// The draft was changed since: its line is written by the person.
  changed,

  /// The order was sent, and keeps its line.
  asSent;

  /// The word of the server: `named`, `changed`, `as_sent`, or none without an order.
  static AddedOrderLine of(String? wire) => switch (wire) {
    'changed' => changed,
    'as_sent' => asSent,
    _ => named,
  };
}

/// What became of a line that was added to the items, and whether the next order finds the item by itself.
typedef AddedItem = ({String itemId, bool nextOrderFindsIt, AddedOrderLine orderLine});

/// The shared orders of linked businesses.
abstract interface class CounterpartRepository {
  /// Every shared order the person may read in [workspaceId]; null on a server that knows none.
  Future<List<Counterpart>?> of(String workspaceId);

  /// Sends revision [revision] of the document to the business [partnerId] its customer or supplier is linked with, once
  /// per [requestId].
  Future<void> propose(
    String workspaceId,
    CounterpartKind kind,
    String documentId, {
    required String partnerId,
    required int revision,
    required String requestId,
  });

  /// Accepts [version] of the proposal; asked again after a lost answer it names the same document.
  Future<MadeCounterpart> accept(String workspaceId, String id, {required int version, required String requestId});

  /// Sends [version] of the proposal back with a [reason].
  Future<void> refuse(
    String workspaceId,
    String id, {
    required int version,
    required String reason,
    required String requestId,
  });

  /// Makes the line [lineId] an item of the open business, once.
  Future<AddedItem> addItem(
    String workspaceId,
    String id,
    String lineId, {
    required int version,
    required String requestId,
  });

  /// Accepts the change [ask] that was read; asked again after a lost answer it has one effect.
  Future<void> acceptChange(String workspaceId, CounterpartAsk ask, {required String requestId});

  /// Refuses the change [ask] that was read, with a [reason].
  Future<void> refuseChange(
    String workspaceId,
    CounterpartAsk ask, {
    required String reason,
    required String requestId,
  });

  /// Asks the seller to change revision [revision] of the buyer's sent order [id] to [lines], wanted on [wantedOn]; a line
  /// that is left out goes.
  Future<void> wish(
    String workspaceId,
    String id, {
    required int revision,
    required List<CounterpartWish> lines,
    required DateTime? wantedOn,
    required String requestId,
  });

  /// Takes what the other document of the order [id] states, as it was read under [digest], into the own one.
  Future<void> takeTheirs(String workspaceId, String id, {required String digest, required String requestId});

  /// Sends what the own document of the order [id] states to the other business, where it waits for an answer.
  Future<void> sendMine(String workspaceId, String id, {required String requestId});

  /// Switches [on] or off, at the open business's own link [linkId], that what the linked business sends is taken over by
  /// itself; how it stands then, null for off.
  Future<LinkAutoAccept?> setAutoAccept(String workspaceId, String linkId, {required bool on, required String requestId});

  /// Sets up to where a change is taken over by itself at the own link [linkId].
  Future<void> setAutoLimit(String workspaceId, String linkId, LinkAutoLimit limit, {required String requestId});

  /// Confirms the notice that changes ask since the limit came; the limit stays.
  Future<void> confirmAutoLimit(String workspaceId, String linkId, {required String requestId});
}

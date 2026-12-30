// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An order between this business and one on another DesKilo server, as this side sees it: where it stands, what was asked,
// which lines the supplier still has to choose an item for, and what the other side answered. The buyer's purchase order and
// the supplier's sales order each have a record of their own; the two servers only exchange messages. Pure: no provider.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

import 'remote_link.dart' show RemoteSide;

/// Where an order with another server stands. The buyer has the states from [sending] on, the supplier [open] and the answers.
enum RemoteOrderState {
  sending,
  received,
  confirmed,
  declined,
  withdrawing,
  withdrawn,
  check,
  open,

  /// A state this app does not know yet: it is said as something to look at, and nothing is offered on it.
  unknown;

  /// The state the server calls [word].
  static RemoteOrderState of(String word) => values.firstWhere((s) => s.name == word, orElse: () => unknown);
}

/// Why a person has to look at an order, as far as the next step differs.
enum RemoteOrderCheck {
  termsDiffer({'terms_differ', 'event_conflict', 'order_differs'}),
  answerDoesNotFit({'answer_does_not_fit', 'unknown_order'}),
  linkEnded({'link_ended'}),
  cancelledHere({'cancelled_here'}),
  notAvailable({'not_available'}),
  currencyDiffers({'currency_differs'}),
  tooManyLines({'too_many_lines'}),
  orderRefused({'order_refused'}),

  /// As many orders wait at the supplier as it takes at one time: the same order can be sent again later.
  enoughOpenOrders({'too_many_open_orders'}),
  liveWithTest({'environment_differs'}),

  /// The other server could not read the message, or this app does not know the reason.
  unknown({'malformed', 'unknown_method', 'other_business', 'bad_digest', 'unknown_kind', 'wrong_side'});

  const RemoteOrderCheck(this.wires);

  /// The server's words for it.
  final Set<String> wires;

  /// The reason the server calls [word].
  static RemoteOrderCheck of(String? word) =>
      values.firstWhere((r) => r.wires.contains(word), orElse: () => unknown);
}

/// Why it cannot be told which item a line means.
enum RemoteLineDoubt {
  noItem('no_item'),
  severalItems('several_items'),
  variantMissing('variant_missing'),
  unitUnknown('unit_unknown'),
  unknown('');

  const RemoteLineDoubt(this.wire);

  /// The server's word.
  final String wire;

  /// The doubt the server calls [word].
  static RemoteLineDoubt of(String word) => values.firstWhere((d) => d.wire == word, orElse: () => unknown);
}

/// What the supplier chose for a line: an item, with its variant if it has some, or the line as it was written.
@immutable
class RemoteLineChoice {
  const RemoteLineChoice({required this.asWritten, this.name, this.variant, this.code});

  /// The choice as the server keeps it, or as the other server sent it.
  factory RemoteLineChoice.fromJson(JsonReader r) => RemoteLineChoice(
    asWritten: r.stringOrNull('choice') != 'item',
    name: r.stringOrNull('name'),
    variant: r.stringOrNull('variant'),
    code: r.stringOrNull('code'),
  );

  final bool asWritten;
  final String? name;
  final String? variant;
  final String? code;

  /// The item in one phrase: its name, its variant and its code, as far as they are known.
  String get item => [
    for (final part in [name, variant, code])
      if (part != null && part.isNotEmpty) part,
  ].join(' · ');
}

/// One line of the order as the buyer sent it, with what became of it.
@immutable
class RemoteOrderLine {
  const RemoteOrderLine({
    required this.id,
    required this.description,
    this.articleCode = '',
    this.doubts = const [],
    this.choice,
  });

  final String id;
  final String description;
  final String articleCode;

  /// Why the line cannot be told exactly here; empty when it can, and always on the buyer's side.
  final List<RemoteLineDoubt> doubts;
  final RemoteLineChoice? choice;

  /// The supplier still has to choose.
  bool get open => doubts.isNotEmpty && choice == null;
}

/// Where the buyer wants the goods, as it was sent; every part may be empty.
typedef RemoteDelivery = ({String name, String street, String postalCode, String city, String country});

/// One order with a business on another server.
@immutable
class RemoteOrder {
  const RemoteOrder({
    required this.id,
    required this.side,
    required this.state,
    required this.sentAt,
    this.documentId,
    this.partyId = '',
    this.business = '',
    this.fingerprint = '',
    this.reason,
    this.declinedBecause = '',
    this.lines = const [],
    this.delivery,
    this.actedAt,
    this.seen = false,
    this.partnerMoved = false,
  });

  /// One entry of the server's list.
  factory RemoteOrder.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'remote_orders_v1');
    final side = r.string('side') == RemoteSide.buyer.name ? RemoteSide.buyer : RemoteSide.seller;
    final state = RemoteOrderState.of(r.string('state'));
    final answer = r.objectOrNull('answer');
    final delivery = r.objectOrNull('terms')?.objectOrNull('delivery');
    // the supplier's own list says what is in doubt and what was chosen; the buyer has the choices in the answer
    final said = {
      for (final e in side == RemoteSide.seller ? r.listOrAbsent('lines') : answer?.listOrAbsent('lines') ?? const <Object?>[])
        if (JsonReader.of(e, context: 'remote_orders_v1') case final line) line.stringOr('id'): line,
    };
    return RemoteOrder(
      id: r.string('id'),
      side: side,
      state: state,
      sentAt: r.dateTime('sent_at'),
      documentId: r.stringOrNull(side == RemoteSide.buyer ? 'purchase_order_id' : 'sales_order_id'),
      partyId: r.stringOr('party_id'),
      business: r.stringOr('name'),
      fingerprint: r.stringOr('fingerprint'),
      reason: state == RemoteOrderState.check ? RemoteOrderCheck.of(r.stringOrNull('reason')) : null,
      declinedBecause: answer?.stringOr('reason') ?? '',
      lines: [
        for (final e in r.objectOrNull('terms')?.listOrAbsent('lines') ?? const <Object?>[])
          _line(JsonReader.of(e, context: 'remote_orders_v1'), said, side),
      ],
      delivery: delivery == null
          ? null
          : (
              name: delivery.stringOr('name'),
              street: delivery.stringOr('street'),
              postalCode: delivery.stringOr('postal_code'),
              city: delivery.stringOr('city'),
              country: delivery.stringOr('country'),
            ),
      actedAt: r.dateTimeOrNull('acted_at'),
      seen: r.stringOrNull('seen_at') != null,
      partnerMoved: r.stringOrNull('moved_to') != null,
    );
  }

  /// The line [r] of the terms with what [said] knows of it.
  static RemoteOrderLine _line(JsonReader r, Map<String, JsonReader> said, RemoteSide side) {
    final id = r.stringOr('id');
    final own = said[id];
    final choice = side == RemoteSide.seller ? own?.objectOrNull('choice') : own;
    return RemoteOrderLine(
      id: id,
      description: r.stringOr('description'),
      articleCode: r.stringOr('article_code'),
      doubts: [
        if (side == RemoteSide.seller)
          for (final why in own?.listOrAbsent('why') ?? const <Object?>[]) RemoteLineDoubt.of('$why'),
      ],
      choice: choice == null ? null : RemoteLineChoice.fromJson(choice),
    );
  }

  final String id;
  final RemoteSide side;
  final RemoteOrderState state;

  /// When the buyer sent it, or when it arrived at the supplier.
  final DateTime sentAt;

  /// The purchase order here, or the sales order here; null once the supplier's draft is gone.
  final String? documentId;

  /// The supplier or the customer here that the other business is.
  final String partyId;

  /// The name of the other business.
  final String business;

  /// What the supplier confirms: the exact terms, by their fingerprint.
  final String fingerprint;

  /// Why somebody has to look at it; null in every other state.
  final RemoteOrderCheck? reason;

  /// The supplier's reason for declining.
  final String declinedBecause;
  final List<RemoteOrderLine> lines;

  /// Where the goods go; null when the buyer's server named no address.
  final RemoteDelivery? delivery;

  /// When it came into its state, once something happened after it was sent.
  final DateTime? actedAt;

  /// Somebody looked at what had to be checked.
  final bool seen;

  /// Since when it stands where it stands.
  DateTime get since => actedAt ?? sentAt;

  /// The lines the supplier still has to choose something for.
  List<RemoteOrderLine> get openLines => [for (final l in lines) if (l.open) l];

  /// The lines something was chosen for.
  List<RemoteOrderLine> get chosenLines => [for (final l in lines) if (l.choice != null) l];

  /// Nobody confirmed it yet, so the buyer can still take it back.
  bool get canTakeBack => state == RemoteOrderState.sending || state == RemoteOrderState.received;

  /// It is with the other business: no second way to send it is offered.
  bool get underWay => switch (state) {
    RemoteOrderState.sending || RemoteOrderState.received || RemoteOrderState.withdrawing || RemoteOrderState.open => true,
    _ => false,
  };

  /// The purchase order can be sent once more: this round is over without an order.
  bool get canSendAgain => switch (state) {
    RemoteOrderState.declined || RemoteOrderState.withdrawn || RemoteOrderState.check => true,
    _ => false,
  };

  /// The two agreed that nothing comes of it: declined or taken back.
  bool get isOver => state == RemoteOrderState.declined || state == RemoteOrderState.withdrawn;

  /// The other business says it is on another server now, and nothing goes there before both agreed again.
  final bool partnerMoved;

  /// Something of this order waits for that: it was not answered yet, or is on its way.
  bool get waitsForMove =>
      partnerMoved &&
      switch (state) {
        RemoteOrderState.sending || RemoteOrderState.received || RemoteOrderState.withdrawing || RemoteOrderState.open => true,
        _ => false,
      };

  /// Something is to be done for it here: answer it, or look at it.
  bool get waitsForUs => state == RemoteOrderState.open || state == RemoteOrderState.check && !seen;
}

/// What stands for the document [documentId] in [orders], newest first as the server lists them: the round under way or
/// confirmed, else the last one. A round that was declined or taken back counts only while the document is a [draft] again:
/// once it went another way, that round says nothing of it any more.
RemoteOrder? remoteOrderOf(List<RemoteOrder> orders, String documentId, {bool draft = true}) {
  final own = [
    for (final o in orders)
      if (o.documentId == documentId && (draft || !o.isOver)) o,
  ];
  return own.where((o) => o.underWay || o.state == RemoteOrderState.confirmed).firstOrNull ?? own.firstOrNull;
}

/// The most letters of a supplier's reason for declining.
const remoteDeclineMax = 300;

/// Where the orders with other servers are read and changed. The Demo and the tests answer it from memory.
abstract interface class RemoteOrderRepository {
  /// Those of [workspaceId] the person may see: every one that waits, the longest first, and the last hundred of the others; or
  /// those of one document. Empty where the server has none of it.
  Future<List<RemoteOrder>> of(String workspaceId, {String? documentId});

  /// Those of the documents [documentIds], newest first and however old they are.
  Future<List<RemoteOrder>> ofDocuments(String workspaceId, List<String> documentIds);

  /// Sends the draft purchase order to its supplier's server; the same [requestId] sends it once.
  Future<void> send(String purchaseOrderId, String requestId);

  /// Takes an order back nobody confirmed yet.
  Future<void> withdraw(String purchaseOrderId);

  /// Says what the line [lineId] means: the item [itemId] with its [variantId], or, without an item, the line as written.
  Future<void> choose(String salesOrderId, String lineId, {String? itemId, String? variantId});

  /// Confirms the terms with this [fingerprint].
  Future<void> confirm(String salesOrderId, String fingerprint, String requestId);

  /// Declines with the [reason] the buyer reads.
  Future<void> decline(String salesOrderId, String reason, String requestId);

  /// Says that somebody looked at the order [id] that had to be checked.
  Future<void> seen(String id);
}

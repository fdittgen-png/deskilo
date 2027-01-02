// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business at rest, as the operator of the server reads it: the list of what rests, and one business looked at before it is put
// to rest. Pure.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// Why a business rests.
enum RestReason {
  movingAway('moving_away'),

  /// A copy from another server that has not started: only its move starts it, and nobody chooses this reason.
  arrived('arrived'),

  /// This server has let it go: only the code of the hand-back wakes it here, and nobody chooses this reason.
  movedAway('moved_away'),

  /// Visitors may look at it: only showing it gives this reason, and nobody chooses it.
  shown('shown'),
  other('other');

  const RestReason(this.wire);

  /// The word the server uses.
  final String wire;

  /// The reasons a person chooses from.
  static const chosen = [movingAway, other];

  /// The reason [wire] names; [other] for one this app does not know.
  static RestReason of(String? wire) => values.where((r) => r.wire == wire).firstOrNull ?? other;
}

/// What can be half done in a business and has to end before it rests.
enum RestObstacle {
  messageToOtherServer('message_to_other_server'),
  einvoiceHandedOver('einvoice_handed_over'),
  purchaseOrderOnItsWay('purchase_order_on_its_way'),
  invoiceOnItsWay('invoice_on_its_way'),
  reminderOnItsWay('reminder_on_its_way'),
  import('import'),
  cardPaymentAtTheTill('card_payment_at_the_till'),
  openTill('open_till'),
  einvoicesBeingFetched('einvoices_being_fetched'),
  paymentsBeingCompared('payments_being_compared'),
  payoutsBeingFetched('payouts_being_fetched'),

  /// A kind this app does not know yet: it still keeps the business from its rest.
  unknown('');

  const RestObstacle(this.wire);

  /// The word the server uses.
  final String wire;

  /// The kind [wire] names, or [unknown].
  static RestObstacle of(String? wire) => values.where((o) => o.wire == wire).firstOrNull ?? unknown;
}

/// One entry of the list: a business that rests, together with its test room.
@immutable
class BusinessAtRest {
  const BusinessAtRest({
    required this.id,
    required this.name,
    required this.since,
    required this.reason,
    this.note = '',
    this.rightsUsed = 0,
    this.rightLastAt,
  });

  /// One entry of the answer of `operator_businesses_at_rest_v1`.
  factory BusinessAtRest.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'operator_businesses_at_rest_v1');
    return BusinessAtRest(
      id: r.string('business_id'),
      name: r.string('name'),
      since: r.dateTime('since'),
      reason: RestReason.of(r.stringOrNull('reason')),
      note: r.stringOrNull('note') ?? '',
      rightsUsed: r.integer('rights_used'),
      rightLastAt: r.dateTimeOrNull('right_last_at'),
    );
  }

  final String id;
  final String name;
  final DateTime since;
  final RestReason reason;

  /// What the operator wrote for themselves.
  final String note;

  /// How often a person left or was erased meanwhile, and when last.
  final int rightsUsed;
  final DateTime? rightLastAt;

  /// The same entry under another [name] and [note].
  BusinessAtRest named(String name, String note) => BusinessAtRest(
    id: id,
    name: name,
    since: since,
    reason: reason,
    note: note,
    rightsUsed: rightsUsed,
    rightLastAt: rightLastAt,
  );
}

/// What rests on this server, or that the second factor is asked before it is told.
@immutable
class BusinessesAtRest {
  const BusinessesAtRest(this.businesses) : locked = false;

  /// The session has no second factor yet, so the server does not say.
  const BusinessesAtRest.locked() : businesses = const [], locked = true;

  final List<BusinessAtRest> businesses;
  final bool locked;
}

/// One business before it is put to rest: enough to know that it is the right one, and what keeps it from resting.
@immutable
class BusinessLook {
  const BusinessLook({required this.id, required this.name, required this.hasTestRoom, this.left = const []});

  /// The answer of `operator_business_look_v1`.
  factory BusinessLook.fromJson(Object? json) {
    final r = JsonReader.of(json, context: 'operator_business_look_v1');
    return BusinessLook(
      id: r.string('business_id'),
      name: r.string('name'),
      hasTestRoom: r.boolOr('has_test_room', fallback: false),
      left: r.objects('left', (row) => (kind: RestObstacle.of(row.stringOrNull('kind')), count: row.integer('count'))),
    );
  }

  final String id;
  final String name;
  final bool hasTestRoom;

  /// What is half done, each kind with its number; empty: the business can rest.
  final List<({RestObstacle kind, int count})> left;

  /// The same business under another [name].
  BusinessLook named(String name) => BusinessLook(id: id, name: name, hasTestRoom: hasTestRoom, left: left);
}

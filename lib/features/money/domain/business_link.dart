// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Two linked businesses: what a decision makes in the opposite direction, what a linked business states about itself,
// what a linked customer rents, and a new customer or supplier made from a code. An answer this app does not know is a failed read, never an empty one.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

/// Where a link stands.
enum BillingPartyLinkState {
  requested,
  confirmed,
  refused,
  revoked;

  /// The wire word; an unknown word reads as [requested], which grants nothing.
  static BillingPartyLinkState fromWire(Object? word) => switch (word) {
    'confirmed' => confirmed,
    'refused' => refused,
    'revoked' => revoked,
    _ => requested,
  };
}

/// What a confirmation asks of the opposite direction: nothing, a new record, or one of the business's own records.
class MirrorChoice {
  /// Nothing: only the link that was asked is confirmed.
  const MirrorChoice.none() : wire = 'none';

  /// A new supplier or customer, written from the other business's own details.
  const MirrorChoice.newRecord() : wire = 'new';

  /// The supplier or customer [recordId] of the business that decides.
  const MirrorChoice.record(String recordId) : wire = recordId;

  /// The word or the id the server reads.
  final String wire;

  /// Whether nothing is asked.
  bool get isNone => wire == 'none';

  /// Whether a new record is asked.
  bool get isNew => wire == 'new';
}

/// What became of the opposite direction.
enum MirrorState {
  /// Nothing was asked.
  none('none'),

  /// A new record was made and linked.
  made('made'),

  /// A record that existed is linked.
  linked('linked'),

  /// The opposite link waits for an admin of the asking business: whoever asked is none.
  asked('asked'),

  /// The link asked is confirmed, the opposite one was not made: see [MirrorReason].
  notMade('not_made');

  const MirrorState(this.wire);

  /// The server's word.
  final String wire;
}

/// Why the opposite direction was not made.
enum MirrorReason {
  /// The person may not manage the suppliers, or the customers.
  right('right'),

  /// Another supplier already carries that tax number.
  taxIdTaken('tax_id_taken'),

  /// The record named is none of this business.
  unknownRecord('unknown_record'),

  /// The asking business refused or ended such a link since it asked, or this link's opposite was ended: a new code.
  ended('ended'),

  /// The record is already linked to another business.
  linkedElsewhere('linked_elsewhere'),

  /// The record was refused for another reason, for instance a missing name.
  refused('refused');

  const MirrorReason(this.wire);

  /// The server's word.
  final String wire;
}

/// The answer about the opposite direction of a decision.
class MirrorOutcome {
  const MirrorOutcome(this.state, {this.linkId, this.recordId, this.reason});

  /// Nothing was asked, nothing was made.
  static const none = MirrorOutcome(MirrorState.none);

  /// The `mirror` of a decision's answer; throws [JsonShapeException] on a word or a shape it does not know.
  factory MirrorOutcome.fromJson(JsonReader r) {
    final state = _known(r, 'state', MirrorState.values, (s) => s.wire);
    final linked = state != MirrorState.none && state != MirrorState.notMade;
    return MirrorOutcome(
      state,
      linkId: linked ? r.string('link_id') : null,
      recordId: linked ? r.string('record_id') : null,
      reason: state == MirrorState.notMade ? _known(r, 'reason', MirrorReason.values, (s) => s.wire) : null,
    );
  }

  final MirrorState state;

  /// The opposite link, when it stands or waits.
  final String? linkId;

  /// The supplier or customer it is on.
  final String? recordId;

  /// Why it was not made; only with [MirrorState.notMade].
  final MirrorReason? reason;
}

/// What the answer [r] of a decision says about the opposite direction; an answer without it is one this app cannot read.
MirrorOutcome mirrorOutcomeOf(JsonReader r) {
  final mirror = r.objectOrNull('mirror');
  if (mirror == null) throw JsonShapeException(r.context, 'mirror', 'object', 'null');
  return MirrorOutcome.fromJson(mirror);
}

/// The value of [values] whose word stands under [key]; an unknown word is a shape this app cannot read.
T _known<T extends Object>(JsonReader r, String key, List<T> values, String Function(T) wire) {
  final word = r.string(key);
  for (final v in values) {
    if (wire(v) == word) return v;
  }
  throw JsonShapeException(r.context, key, 'one of ${values.map(wire).join(', ')}', word);
}

/// The record of this business with the tax number the asking business states: its own name, and the name that [business]
/// states. Nobody has checked the number, so a person compares the two names.
typedef LinkMatch = ({String id, String name, String business});

/// The `match` of an asked link; null when the server names none.
LinkMatch? linkMatchOf(JsonReader r) {
  final match = r.objectOrNull('match');
  return match == null ? null : (id: match.string('id'), name: match.string('name'), business: match.string('business'));
}

/// What the code of another business makes here.
enum NewLinkedRecordKind {
  /// A billing customer.
  customer('customer'),

  /// A supplier.
  supplier('supplier');

  const NewLinkedRecordKind(this.wire);

  /// The server's word.
  final String wire;
}

/// The customer or supplier a code stands for, and the link asked for it. Before the other business confirms, its name
/// is all that is known.
class NewLinkedRecord {
  const NewLinkedRecord({
    required this.recordId,
    required this.linkId,
    required this.state,
    required this.name,
    required this.replayed,
  });

  /// The answer of link_new_record_by_code_v1; throws [JsonShapeException] on a word or a shape it does not know.
  factory NewLinkedRecord.fromJson(JsonReader r) => NewLinkedRecord(
    recordId: r.string('record_id'),
    linkId: r.string('link_id'),
    state: _known(r, 'state', BillingPartyLinkState.values, (s) => s.name),
    name: r.string('name'),
    replayed: _flag(r, 'replayed'),
  );

  /// The customer's subject, or the supplier's id.
  final String recordId;
  final String linkId;
  final BillingPartyLinkState state;

  /// The name of the record in this business.
  final String name;

  /// Whether the record was there before: the same request again, or a business that is already linked or asked.
  final bool replayed;
}

/// The yes or no under [key]; anything else is a shape this app cannot read.
bool _flag(JsonReader r, String key) {
  final value = r.raw(key);
  if (value is! bool) throw JsonShapeException(r.context, key, 'bool', '${value.runtimeType}');
  return value;
}

/// What a linked business prints about itself on its invoices: no bank details, person or e-mail address.
class BusinessCard {
  const BusinessCard({
    required this.legalName,
    required this.street,
    required this.postalCode,
    required this.city,
    required this.countryCode,
    required this.vatId,
    required this.legalId,
    required this.currency,
    required this.chargesVat,
  });

  /// The answer of business_card_v1: every key is there, or the read has failed.
  factory BusinessCard.fromJson(JsonReader r) => BusinessCard(
    legalName: r.string('legal_name'),
    street: r.string('street'),
    postalCode: r.string('postal_code'),
    city: r.string('city'),
    countryCode: r.string('country_code'),
    vatId: r.string('vat_id'),
    legalId: r.string('legal_id'),
    currency: r.string('currency'),
    chargesVat: _flag(r, 'charges_vat'),
  );

  final String legalName;
  final String street;
  final String postalCode;
  final String city;
  final String countryCode;
  final String vatId;
  final String legalId;
  final String currency;

  /// Whether the business charges VAT.
  final bool chargesVat;
}

/// One booking in the name of a linked customer: the place, the times and the charge.
class LinkedRental {
  const LinkedRental({
    required this.place,
    required this.from,
    required this.until,
    required this.chargeCents,
    required this.currency,
  });

  /// One entry of the `rentals` of linked_rentals_v1.
  factory LinkedRental.fromJson(JsonReader r) => LinkedRental(
    place: r.string('place'),
    from: r.dateTime('from'),
    until: r.dateTime('until'),
    chargeCents: r.intOrNull('charge_cents'),
    currency: r.string('currency'),
  );

  final String place;
  final DateTime from;
  final DateTime until;

  /// What was charged; null when no charge stands.
  final int? chargeCents;
  final String currency;
}

/// What this business rents from one that holds it as a linked customer.
class LinkedRentals {
  const LinkedRentals({required this.linkId, required this.business, required this.rentals});

  /// One entry of the answer of linked_rentals_v1.
  factory LinkedRentals.fromJson(JsonReader r) {
    r.requiredList('rentals');
    return LinkedRentals(
      linkId: r.string('link_id'),
      business: r.string('business'),
      rentals: r.objects('rentals', LinkedRental.fromJson),
    );
  }

  final String linkId;

  /// The name of the business it rents from.
  final String business;
  final List<LinkedRental> rentals;
}

/// What a link between two businesses gives, whichever of the two tables holds it.
abstract class BusinessLinkRepository {
  /// The details of the business the record of [linkId] is linked with.
  Future<BusinessCard> card(String linkId);

  /// Writes [body] to the person who agreed to [linkId] in the other business; answers the conversation.
  Future<String> write(String linkId, String body);

  /// What [workspaceId] rents as a linked customer, by link.
  Future<List<LinkedRentals>> rentalsOf(String workspaceId);

  /// Makes a customer or a supplier of [workspaceId] with the name of the business that gave [code], and asks for its
  /// link; the same [requestId] again answers the same record.
  Future<NewLinkedRecord> newRecord(String workspaceId, NewLinkedRecordKind kind, String code, String requestId);
}

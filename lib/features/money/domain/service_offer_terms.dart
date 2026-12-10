// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 2 (ADR 0055, decision 2 of 11 November 2026) -- the terms a public price is compared by, stated by the
// owner on the service: the unit it is per, what it offers, for how many, who may take it, and the fees on top. Each is
// optional; one left out keeps the service from being ranked against others, never guessed.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart';

/// What a public price is per: a session (its duration in minutes), a day or a month.
enum ServiceOfferUnit {
  session,
  day,
  month;

  /// The unit stored as [wire]; null for none or one this version does not know.
  static ServiceOfferUnit? fromWire(Object? wire) =>
      values.where((u) => u.name == wire).firstOrNull;
}

/// The resource types the editor offers. The protocol's set is open (a host may name another): these are the ones this
/// app's businesses publish.
const serviceOfferResources = [
  'desk',
  'office',
  'meeting_room',
  'parking',
  'event_space',
  'class',
  'appointment',
];

/// Who may take an offer, as the editor offers it.
const serviceOfferEligibilities = ['anyone', 'members'];

/// The bounds public.services checks (#2833): a party of 1 to 1000 people.
abstract final class ServiceOfferLimits {
  static const int maxPartySize = 1000;
}

@immutable
class ServiceOfferTerms {
  const ServiceOfferTerms({
    this.unit,
    this.resource,
    this.partySize,
    this.eligibility,
    this.feesCents,
  });

  /// Nothing stated.
  static const none = ServiceOfferTerms();

  /// The terms stored on a row of public.services.
  factory ServiceOfferTerms.fromRow(Map<String, Object?> row) {
    final r = JsonReader.of(row, context: 'services');
    return ServiceOfferTerms(
      unit: ServiceOfferUnit.fromWire(r.stringOrNull(_unit)),
      resource: r.stringOrNull(_resource),
      partySize: r.intOrNull(_party),
      eligibility: r.stringOrNull(_eligibility),
      feesCents: r.intOrNull(_fees),
    );
  }

  static const _unit = 'offer_unit';
  static const _resource = 'offer_resource';
  static const _party = 'offer_party_size';
  static const _eligibility = 'offer_eligibility';
  static const _fees = 'offer_fees_cents';

  final ServiceOfferUnit? unit;
  final String? resource;
  final int? partySize;
  final String? eligibility;

  /// Fees on top of the price, in the workspace's currency; 0 when there are none.
  final int? feesCents;

  /// Whether every term is stated: the service can then be compared with another stating the same.
  bool get complete =>
      unit != null &&
      resource != null &&
      partySize != null &&
      eligibility != null &&
      feesCents != null;

  /// The columns of public.services; a term not stated is stored as null.
  Map<String, Object?> toRow() => {
    _unit: unit?.name,
    _resource: resource,
    _party: partySize,
    _eligibility: eligibility,
    _fees: feesCents,
  };

  @override
  bool operator ==(Object other) =>
      other is ServiceOfferTerms &&
      other.unit == unit &&
      other.resource == resource &&
      other.partySize == partySize &&
      other.eligibility == eligibility &&
      other.feesCents == feesCents;

  @override
  int get hashCode =>
      Object.hash(unit, resource, partySize, eligibility, feesCents);
}

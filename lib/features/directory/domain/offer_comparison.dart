// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 (decision of 11 November 2026, point 2) -- two published prices are compared only under one normalised key:
// the currency, the unit and the time it covers, what is offered and for how many, who may take it, and how tax and
// mandatory fees are treated. A dimension the host did not state makes the offer "not comparable", with that reason;
// nothing is inferred from prose, no currency is converted, and a stale or merely indicative price never wins.
//
// Pure Dart: the public document's entries are read elsewhere (PublicService); this file only decides what may stand
// side by side and in which order.
import 'public_workspace.dart';

/// The unit a price is quoted per. A time-based unit carries the minutes it covers ([OfferTerms.coveredMinutes]).
enum OfferUnit { session, day, month }

/// How sure the host is of the price at the requested time.
enum OfferCertainty {
  /// The host answered for the requested interval: this is the price.
  quoted,

  /// A published rate, not checked against the interval: shown, never ranked as cheapest.
  indicative,
}

/// Why an offer stands apart.
enum NotComparableReason {
  unit,
  coveredTime,
  resource,
  partySize,
  eligibility,
  fees,
  expired,
}

/// What a host states about one offer. A null dimension is one the host did not state.
class OfferTerms {
  const OfferTerms({
    required this.currency,
    required this.priceMinor,
    required this.taxTreatment,
    required this.certainty,
    this.unit,
    this.coveredMinutes,
    this.resource,
    this.partySize,
    this.eligibility,
    this.mandatoryFeesMinor,
    this.validUntil,
  });

  /// The terms a published service states (#3553, #2833 slice 2): an unknown unit, or a term its host leaves out,
  /// keeps it apart. A published price is indicative: it was not checked against an interval.
  factory OfferTerms.ofService(PublicService s) {
    final unit = OfferUnit.values.where((u) => u.name == s.unit).firstOrNull;
    return OfferTerms(
      currency: s.currency,
      priceMinor: s.priceMinor,
      taxTreatment: s.taxTreatment,
      certainty: OfferCertainty.indicative,
      unit: unit,
      coveredMinutes: unit == OfferUnit.session ? s.durationMinutes : null,
      resource: s.resource,
      partySize: s.partySize,
      eligibility: s.eligibility,
      mandatoryFeesMinor: s.feesMinor,
    );
  }

  final String currency;
  final int priceMinor;
  final PublicTaxTreatment taxTreatment;
  final OfferCertainty certainty;
  final OfferUnit? unit;

  /// The time the price covers, in minutes; required for a session, ignored for a day or a month.
  final int? coveredMinutes;

  /// What is offered, as the host names its kind (`desk`, `meeting_room`, `class`...): an open set, compared exactly.
  final String? resource;
  final int? partySize;

  /// Who may take it, as the host names it (`anyone`, `members`...): compared exactly.
  final String? eligibility;

  /// Fees the person must pay on top, in the same currency; 0 when the host states there are none.
  final int? mandatoryFeesMinor;

  /// When a quoted price stops holding; null for an indicative rate.
  final DateTime? validUntil;
}

/// One offer, where it came from, and its terms.
class Offer {
  const Offer({required this.source, required this.terms});

  /// The host's own identity (the public-network source), shown with the offer.
  final String source;
  final OfferTerms terms;
}

/// The key two offers must share to stand side by side.
typedef OfferKey = ({
  String currency,
  OfferUnit unit,
  int? coveredMinutes,
  String resource,
  int partySize,
  String eligibility,
  PublicTaxTreatment tax,
});

/// Offers that share a key, cheapest total first; [cheapest] only when the first is a quoted, current price that no
/// other offer of the group ties.
class ComparableGroup {
  const ComparableGroup(this.key, this.offers, {required this.cheapest});

  final OfferKey key;
  final List<Offer> offers;
  final Offer? cheapest;
}

/// The comparison of a search's offers: groups that may be ranked, and offers shown apart with why.
class OfferComparison {
  const OfferComparison({required this.groups, required this.apart});

  final List<ComparableGroup> groups;
  final List<(Offer, NotComparableReason)> apart;
}

/// The first dimension [t] leaves unstated, or why it no longer holds at [now]; null when it can be compared.
NotComparableReason? notComparable(OfferTerms t, DateTime now) {
  final unstated = [
    (
      t.validUntil != null && !now.isBefore(t.validUntil!),
      NotComparableReason.expired,
    ),
    (t.unit == null, NotComparableReason.unit),
    (
      t.unit == OfferUnit.session && (t.coveredMinutes ?? 0) <= 0,
      NotComparableReason.coveredTime,
    ),
    ((t.resource ?? '').isEmpty, NotComparableReason.resource),
    ((t.partySize ?? 0) <= 0, NotComparableReason.partySize),
    ((t.eligibility ?? '').isEmpty, NotComparableReason.eligibility),
    ((t.mandatoryFeesMinor ?? -1) < 0, NotComparableReason.fees),
  ];
  return unstated.where((c) => c.$1).map((c) => c.$2).firstOrNull;
}

OfferKey _keyOf(OfferTerms t) => (
  currency: t.currency,
  unit: t.unit!,
  coveredMinutes: t.unit == OfferUnit.session ? t.coveredMinutes : null,
  resource: t.resource!,
  partySize: t.partySize!,
  eligibility: t.eligibility!,
  tax: t.taxTreatment,
);

int _total(Offer o) => o.terms.priceMinor + o.terms.mandatoryFeesMinor!;

/// Groups [offers] by their key at [now], each group cheapest total first (ties keep the search's order); an offer
/// with an unstated dimension or an expired quote stands apart with its reason.
OfferComparison compareOffers(List<Offer> offers, DateTime now) {
  final byKey = <OfferKey, List<Offer>>{};
  final apart = <(Offer, NotComparableReason)>[];
  for (final o in offers) {
    if (notComparable(o.terms, now) case final reason?) {
      apart.add((o, reason));
    } else {
      byKey.putIfAbsent(_keyOf(o.terms), () => []).add(o);
    }
  }
  return OfferComparison(
    groups: [
      for (final MapEntry(:key, :value) in byKey.entries)
        ComparableGroup(
          key,
          _ranked(value),
          cheapest: _cheapest(_ranked(value)),
        ),
    ],
    apart: apart,
  );
}

List<Offer> _ranked(List<Offer> offers) {
  final indexed = [for (final (i, o) in offers.indexed) (i, o)]
    ..sort(
      (a, b) => _total(a.$2) != _total(b.$2)
          ? _total(a.$2).compareTo(_total(b.$2))
          : a.$1.compareTo(b.$1),
    );
  return [for (final (_, o) in indexed) o];
}

/// The first of [ranked] when it is a quoted price that nothing else in the group matches: an indicative rate never
/// wins, and a quoted one never wins while an offer at its price or below stands beside it (it may be cheaper).
Offer? _cheapest(List<Offer> ranked) {
  final first = ranked.first;
  if (first.terms.certainty != OfferCertainty.quoted) return null;
  if (ranked.length > 1 && _total(ranked[1]) == _total(first)) return null;
  return first;
}

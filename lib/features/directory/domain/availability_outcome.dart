// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 4 (ADR 0055, decision 5) -- what the searcher shows for each host, seven distinct outcomes: available
// with quoted offers, an indicative price, an expired quote, unsupported, unreachable, unavailable, and, for the search
// as a whole, incomplete. "No results" and "incomplete" are never the same. Pure Dart.
import 'availability_answer.dart';
import 'offer_comparison.dart';

/// What one host's answer means to the person searching.
enum HostOutcome {
  /// The host checked and has room, with a quoted, current price.
  available,

  /// The host has room; its price is a published rate, not a quote for this interval.
  indicative,

  /// The host's answer, or its quote, no longer holds: ask again.
  expired,

  /// The host does not answer this question (no read, this resource type, or outside its bounds).
  unsupported,

  /// The host did not answer within the searcher's bound, or asked to be asked later.
  unreachable,

  /// The host checked: nothing of that type fits.
  unavailable,
}

/// The outcome of [answer] at [now]; null [answer] is a host that did not answer.
HostOutcome hostOutcomeOf(AvailabilityAnswer? answer, DateTime now) {
  if (answer == null) return HostOutcome.unreachable;
  switch (answer.status) {
    case AvailabilityStatus.unsupported:
    case AvailabilityStatus.tooWide:
      return HostOutcome.unsupported;
    case AvailabilityStatus.rateLimited:
      return HostOutcome.unreachable;
    case AvailabilityStatus.unavailable:
      return answer.expiredAt(now)
          ? HostOutcome.expired
          : HostOutcome.unavailable;
    case AvailabilityStatus.available:
      if (answer.expiredAt(now)) return HostOutcome.expired;
      final quoted = [
        for (final o in answer.offers)
          if (o.terms.certainty == OfferCertainty.quoted) o.terms,
      ];
      if (quoted.isEmpty) return HostOutcome.indicative;
      final current = quoted.any(
        (t) => t.validUntil == null || now.isBefore(t.validUntil!),
      );
      return current ? HostOutcome.available : HostOutcome.expired;
  }
}

/// One host of a search and what it answered.
class HostResult {
  const HostResult({
    required this.source,
    required this.workspaceId,
    required this.outcome,
    this.answer,
  });

  /// The host's own identity (its origin), shown with its answer.
  final String source;
  final String workspaceId;
  final HostOutcome outcome;

  /// Null when the host did not answer.
  final AvailabilityAnswer? answer;
}

/// A search over several hosts: what each answered, and whether every host was heard from.
class AvailabilitySearchResult {
  const AvailabilitySearchResult({
    required this.hosts,
    required this.incomplete,
  });

  final List<HostResult> hosts;

  /// Some host did not answer (unreachable, or the search was cancelled before it did): never "no results".
  final bool incomplete;

  /// Whether no host that answered has room; with [incomplete] it is not the same as nothing found.
  bool get nothingAvailable => !hosts.any(
    (h) =>
        h.outcome == HostOutcome.available ||
        h.outcome == HostOutcome.indicative,
  );

  /// The offers of the hosts that have room, for [compareOffers].
  List<Offer> get offers => [
    for (final h in hosts)
      if (h.outcome == HostOutcome.available ||
          h.outcome == HostOutcome.indicative)
        ...?h.answer?.offers,
  ];
}

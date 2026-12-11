// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2833 slice 3 (ADR 0055, decisions 3 and 4) -- one availability question to one host and the host's answer: a single
// status, never a mix, the host's own clock and time zone, and its offers under the terms they are compared by. Pure
// Dart; the client that asks is lib/features/directory/data/public_availability_client.dart.
import 'offer_comparison.dart';
import 'public_workspace.dart';

// The terms an answer's offers carry, for a reader of answers (the Demo's fake answers among them).
export 'offer_comparison.dart' show Offer, OfferCertainty, OfferTerms, OfferUnit;
export 'public_workspace.dart' show PublicTaxTreatment, PublicWorkspace;

/// Asks one host one question (the data client's `read`, bound to the host's origin and key).
typedef AvailabilityAsk =
    Future<AvailabilityAnswer> Function(
      PublicWorkspace host,
      AvailabilityQuestion question,
    );

/// What the host answered.
enum AvailabilityStatus {
  /// Offers follow.
  available,

  /// The host checked: nothing of that type fits.
  unavailable,

  /// The host does not answer this type or this question, or does not offer the read at all.
  unsupported,

  /// The interval is outside the host's published bounds.
  tooWide,

  /// Asked too often; ask again after [AvailabilityAnswer.retryAfter].
  rateLimited;

  /// The status sent as [wire]; null for one this version does not know.
  static AvailabilityStatus? fromWire(Object? wire) => switch (wire) {
    'available' => available,
    'unavailable' => unavailable,
    'unsupported' => unsupported,
    'too_wide' => tooWide,
    'rate_limited' => rateLimited,
    _ => null,
  };
}

/// What a search asks every host: an interval, a resource type and a party.
class AvailabilityQuery {
  const AvailabilityQuery({
    required this.from,
    required this.to,
    required this.resource,
    required this.partySize,
  });

  final DateTime from;
  final DateTime to;
  final String resource;
  final int partySize;

  /// The question for the business [workspaceId].
  AvailabilityQuestion of(String workspaceId) => AvailabilityQuestion(
    workspaceId: workspaceId,
    from: from,
    to: to,
    resource: resource,
    partySize: partySize,
  );
}

/// One question: a published business, an interval, a resource type and a party.
class AvailabilityQuestion {
  const AvailabilityQuestion({
    required this.workspaceId,
    required this.from,
    required this.to,
    required this.resource,
    required this.partySize,
  });

  /// The business, by the identifier of its published card.
  final String workspaceId;
  final DateTime from;
  final DateTime to;

  /// The resource type, as hosts name it (`desk`, `meeting_room`, `office`...).
  final String resource;
  final int partySize;
}

/// The host's answer. [offers] is empty unless [status] is [AvailabilityStatus.available].
class AvailabilityAnswer {
  const AvailabilityAnswer({
    required this.status,
    this.checkedAt,
    this.expiresAt,
    this.timeZone,
    this.retryAfter,
    this.notChecked = const [],
    this.offers = const [],
  });

  /// A host that does not offer the read at all: unsupported, never unavailable. Nothing was asked, so it carries no
  /// clock of the host.
  const AvailabilityAnswer.notOffered()
    : this(status: AvailabilityStatus.unsupported);

  final AvailabilityStatus status;

  /// The host's own clock; null only when the host was not asked.
  final DateTime? checkedAt;
  final DateTime? expiresAt;

  /// The host's time zone (IANA), in which it reads the interval.
  final String? timeZone;
  final Duration? retryAfter;

  /// What the host did not check; its booking flow revalidates those when the person acts.
  final List<String> notChecked;
  final List<Offer> offers;

  /// Whether the answer no longer holds at [now] (its host's expires_at has passed).
  bool expiredAt(DateTime now) =>
      expiresAt != null && !now.isBefore(expiresAt!);
}

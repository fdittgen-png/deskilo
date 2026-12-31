// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

/// The answer to a quote: what the issuer recorded, or what a linked customer answered in its own business. Never a
/// customer's signature.
@immutable
class QuoteDecision {
  const QuoteDecision({
    required this.accepted,
    required this.revision,
    required this.decidedOn,
    required this.source,
    required this.evidence,
    this.recordedByIssuer = true,
  });

  factory QuoteDecision.fromJson(JsonReader r) => QuoteDecision(
    accepted: r.string('decision') == 'accepted',
    revision: r.integer('revision'),
    decidedOn: DateTime.parse(r.string('decided_on')),
    source: r.stringOr('source'),
    evidence: r.stringOr('evidence'),
    recordedByIssuer: r.boolOr('recorded_by_issuer', fallback: true),
  );

  final bool accepted;
  final int revision;
  final DateTime decidedOn;

  /// `received_outside_app`, `verbal`, `email` or `other`; `linked_business` when the customer answered itself.
  final String source;
  final String evidence;

  /// Whether a person of the business recorded the answer; false when the linked customer gave it itself.
  final bool recordedByIssuer;
}

/// When and why the business set an accepted quote aside: nothing comes of it any more.
@immutable
class QuoteSetAside {
  const QuoteSetAside({required this.at, required this.reason});

  /// Reads the `set_aside` of a quote as the server answers it.
  factory QuoteSetAside.fromJson(JsonReader r) =>
      QuoteSetAside(at: DateTime.parse(r.string('at')), reason: r.string('reason'));

  final DateTime at;

  /// The words of the business.
  final String reason;
}

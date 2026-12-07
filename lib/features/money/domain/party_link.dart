// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- a teacher or a supplier linked to the DesKilo business it is (1108), with that business's consent:
// the host asks with the link code the business gave it, an admin of the business confirms or refuses, either side
// ends the link. The states, the code and the refusals are those of the billing customers' links (1048, 1059).
import 'billing_party_link.dart';

export 'billing_party_link.dart'
    show BillingPartyLinkRefusal, BillingPartyLinkRefusalKind, BillingPartyLinkState, billingPartyLinkCodeOf;

/// What a link names on the host's side.
enum PartyLinkKind {
  teacher('teacher'),
  supplier('supplier');

  const PartyLinkKind(this.wire);

  final String wire;

  static PartyLinkKind fromWire(Object? word) => word == 'supplier' ? supplier : teacher;
}

/// A link as the host reads it.
class PartyLink {
  const PartyLink({
    required this.id,
    required this.kind,
    required this.subjectId,
    required this.targetWorkspaceId,
    required this.state,
    required this.requestedAt,
    this.decidedAt,
    this.revokedAt,
    this.business = '',
  });

  final String id;
  final PartyLinkKind kind;

  /// The teacher's or the supplier's id.
  final String subjectId;
  final String targetWorkspaceId;
  final BillingPartyLinkState state;
  final DateTime requestedAt;
  final DateTime? decidedAt;
  final DateTime? revokedAt;

  /// The name of the business, once it confirmed; empty before.
  final String business;

  /// Asked or confirmed: the link that stands.
  bool get isLive => state == BillingPartyLinkState.requested || state == BillingPartyLinkState.confirmed;

  PartyLink withState(BillingPartyLinkState next, DateTime at, {String business = ''}) => PartyLink(
    id: id,
    kind: kind,
    subjectId: subjectId,
    targetWorkspaceId: targetWorkspaceId,
    state: next,
    requestedAt: requestedAt,
    decidedAt: next == BillingPartyLinkState.confirmed || next == BillingPartyLinkState.refused ? at : decidedAt,
    revokedAt: next == BillingPartyLinkState.revoked ? at : revokedAt,
    business: next == BillingPartyLinkState.confirmed ? business : this.business,
  );
}

/// A link another business asked of this one, as its admin reads it: who asks, for which teacher or supplier, and
/// nothing else of the host.
class AskedPartyLink {
  const AskedPartyLink({
    required this.id,
    required this.kind,
    required this.host,
    required this.subject,
    required this.state,
    required this.requestedAt,
  });

  final String id;
  final PartyLinkKind kind;
  final String host;
  final String subject;
  final BillingPartyLinkState state;
  final DateTime requestedAt;
}

/// The links of 1108, from both sides.
abstract class PartyLinkRepository {
  /// The host's links of [kind], newest first.
  Future<List<PartyLink>> linksOf(String workspaceId, PartyLinkKind kind);

  /// The links other businesses asked of [workspaceId] (its admin only).
  Future<List<AskedPartyLink>> askedOf(String workspaceId);

  /// The host asks to link [subjectId] to the business whose [code] it was given.
  Future<PartyLink> request(String workspaceId, PartyLinkKind kind, String subjectId, String code, String requestId);

  /// An admin of the business asked confirms or refuses.
  Future<void> decide(String linkId, {required bool accept});

  /// Either side ends a link.
  Future<void> revoke(String linkId);
}

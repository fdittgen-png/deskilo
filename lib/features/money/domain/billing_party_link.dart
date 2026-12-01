// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- a billing customer linked to the business it is (1048). The seller
// asks with the id the business gave it; an admin of that business confirms
// or refuses; either side ends the link. A link grants nothing.
import '../../../core/failure/app_failure.dart';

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

/// One of the seller's links, as the seller reads it.
class BillingPartyLink {
  const BillingPartyLink({
    required this.id,
    required this.subjectId,
    required this.targetWorkspaceId,
    required this.state,
    required this.requestedAt,
    this.decidedAt,
    this.revokedAt,
  });

  factory BillingPartyLink.fromJson(Object? json) {
    final row = json! as Map<String, Object?>;
    return BillingPartyLink(
      id: (row['link_id'] ?? row['id'])! as String,
      subjectId: (row['member_id'] ?? '') as String,
      targetWorkspaceId: (row['target_workspace_id'] ?? '') as String,
      state: BillingPartyLinkState.fromWire(row['state']),
      requestedAt: DateTime.parse(row['requested_at']! as String),
      decidedAt: _date(row['decided_at']),
      revokedAt: _date(row['revoked_at']),
    );
  }

  final String id;

  /// The billing customer's subject in the seller's business.
  final String subjectId;
  final String targetWorkspaceId;
  final BillingPartyLinkState state;
  final DateTime requestedAt;
  final DateTime? decidedAt;
  final DateTime? revokedAt;

  /// A link that is asked or confirmed: the one the customer has now.
  bool get isLive =>
      state == BillingPartyLinkState.requested ||
      state == BillingPartyLinkState.confirmed;

  BillingPartyLink withState(BillingPartyLinkState next, DateTime at) =>
      BillingPartyLink(
        id: id,
        subjectId: subjectId,
        targetWorkspaceId: targetWorkspaceId,
        state: next,
        requestedAt: requestedAt,
        decidedAt: next == BillingPartyLinkState.confirmed ||
                next == BillingPartyLinkState.refused
            ? at
            : decidedAt,
        revokedAt: next == BillingPartyLinkState.revoked ? at : revokedAt,
      );
}

/// A link another business asked of this one, as its admin reads it: the
/// asking business's name and the customer's display name, nothing else.
class AskedBillingPartyLink {
  const AskedBillingPartyLink({
    required this.id,
    required this.seller,
    required this.customer,
    required this.state,
    required this.requestedAt,
    this.decidedAt,
    this.revokedAt,
  });

  factory AskedBillingPartyLink.fromJson(Object? json) {
    final row = json! as Map<String, Object?>;
    return AskedBillingPartyLink(
      id: row['link_id']! as String,
      seller: (row['seller'] ?? '') as String,
      customer: (row['customer'] ?? '') as String,
      state: BillingPartyLinkState.fromWire(row['state']),
      requestedAt: DateTime.parse(row['requested_at']! as String),
      decidedAt: _date(row['decided_at']),
      revokedAt: _date(row['revoked_at']),
    );
  }

  final String id;
  final String seller;
  final String customer;
  final BillingPartyLinkState state;
  final DateTime requestedAt;
  final DateTime? decidedAt;
  final DateTime? revokedAt;
}

DateTime? _date(Object? value) =>
    value is String ? DateTime.parse(value) : null;

/// Why the server refused a link, as a screen can say it.
enum BillingPartyLinkRefusalKind {
  /// No right, or an assistant: nothing was written.
  notAllowed,

  /// The id names no business that can be asked (the seller's own, or none):
  /// one answer for both, so an id never tells whether a business exists.
  unknownBusiness,

  /// The customer or the link is unknown to the caller.
  unknown,

  /// The link was already decided the other way.
  alreadyDecided,

  /// The request id was used for another link.
  conflict,
}

class BillingPartyLinkRefusal implements TypedRefusal {
  const BillingPartyLinkRefusal(this.kind, {this.cause});

  final BillingPartyLinkRefusalKind kind;
  final Object? cause;

  @override
  String toString() => 'BillingPartyLinkRefusal($kind)';
}

/// The links of 1048, from both sides.
abstract class BillingPartyLinkRepository {
  /// The seller's links of its billing customers, newest first.
  Future<List<BillingPartyLink>> linksOf(String workspaceId);

  /// The links other businesses asked of [workspaceId] (its admin only).
  Future<List<AskedBillingPartyLink>> askedOf(String workspaceId);

  /// The seller asks to link [subjectId] to the business [targetWorkspaceId];
  /// the same [requestId] again answers the same link.
  Future<BillingPartyLink> request(
    String workspaceId,
    String subjectId,
    String targetWorkspaceId,
    String requestId,
  );

  /// An admin of the business asked confirms ([accept]) or refuses.
  Future<void> decide(String linkId, {required bool accept});

  /// Either side ends a link.
  Future<void> revoke(String linkId);
}

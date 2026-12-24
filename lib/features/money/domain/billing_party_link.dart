// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4168 -- a billing customer linked to the business it is (1048). The seller
// asks with the link code the business gave it (#4565, 1059); an admin of that
// business confirms or refuses; either side ends the link. A link grants
// nothing.
import '../../../core/codes/dk_code.dart';
import '../../../core/failure/app_failure.dart';
import 'business_link.dart';

export 'business_link.dart';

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
    this.business = '',
  });


  final String id;

  /// #4640 -- the name of the business the customer is linked to, once it
  /// confirmed the link (1101); empty before.
  final String business;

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
    this.match,
  });

  /// The own record that carries the asking business's tax number, for whoever manages those records.
  final LinkMatch? match;


  final String id;
  final String seller;
  final String customer;
  final BillingPartyLinkState state;
  final DateTime requestedAt;
  final DateTime? decidedAt;
  final DateTime? revokedAt;
}

/// #4565 -- where a link code stands.
enum BillingPartyLinkCodeState { open, used, revoked, expired }

/// A link code a business made for a supplier, as its admin reads it. The
/// code itself is never read back: it is shown once, when it is made.
class BillingPartyLinkCode {
  const BillingPartyLinkCode({
    required this.id,
    required this.createdAt,
    required this.expiresAt,
    this.revokedAt,
    this.usedAt,
  });

  final String id;
  final DateTime createdAt;
  final DateTime expiresAt;
  final DateTime? revokedAt;
  final DateTime? usedAt;

  /// Where the code stands at [now]: used or revoked first, then expired.
  BillingPartyLinkCodeState stateAt(DateTime now) => usedAt != null
      ? BillingPartyLinkCodeState.used
      : revokedAt != null
      ? BillingPartyLinkCodeState.revoked
      : !expiresAt.isAfter(now)
      ? BillingPartyLinkCodeState.expired
      : BillingPartyLinkCodeState.open;
}

/// A code just made: the row, and the code to give the supplier ([text] is
/// null when a replay answered a code that was already shown).
typedef MadeBillingPartyLinkCode = ({BillingPartyLinkCode code, String? text});

/// The ten characters of base-32 a typed code stands for, as the server reads
/// it (1059): spaces and dashes left out, either case, I and L as 1, O as 0;
/// null when the text cannot be a code.
String? billingPartyLinkCodeOf(String typed) {
  final code = typed
      .replaceAll(RegExp(r'[\s-]'), '')
      .toUpperCase()
      .replaceAll(RegExp('[IL]'), '1')
      .replaceAll('O', '0');
  return _linkCode.hasMatch(code) ? code : null;
}

final _linkCode = RegExp(r'^[0-9A-HJKMNP-TV-Z]{10}$');

/// Why the server refused a link, as a screen can say it.
enum BillingPartyLinkRefusalKind {
  /// No right, or an assistant: nothing was written.
  notAllowed,

  /// The code names no business that can be asked (unknown, used, expired,
  /// revoked, or the seller's own): one answer for all, so a code never tells
  /// whether it existed.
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

/// The kind of a refusal: a typed one (raised before anything was sent, or by
/// the Demo) by its kind, a server's by its code (1048); null for anything else.
BillingPartyLinkRefusalKind? billingPartyLinkRefusalKindOf(Refusal refusal) =>
    switch (refusal.cause) {
      BillingPartyLinkRefusal(:final kind) => kind,
      _ => switch (refusal.code) {
        DkCode.dkn01 || DkCode.dku02 => BillingPartyLinkRefusalKind.notAllowed,
        DkCode.dku06 => BillingPartyLinkRefusalKind.unknownBusiness,
        DkCode.dku04 => BillingPartyLinkRefusalKind.unknown,
        DkCode.dkd01 => BillingPartyLinkRefusalKind.alreadyDecided,
        DkCode.dku07 => BillingPartyLinkRefusalKind.conflict,
        _ => null,
      },
    };

/// The links of 1048, from both sides.
abstract class BillingPartyLinkRepository {
  /// The seller's links of its billing customers, newest first.
  Future<List<BillingPartyLink>> linksOf(String workspaceId);

  /// The links other businesses asked of [workspaceId] (its admin only).
  Future<List<AskedBillingPartyLink>> askedOf(String workspaceId);

  /// The seller asks to link [subjectId] to the business that gave it [code];
  /// the same [requestId] again answers the same link.
  Future<BillingPartyLink> request(
    String workspaceId,
    String subjectId,
    String code,
    String requestId,
  );

  /// The link codes [workspaceId] made, newest first (who manages its members).
  Future<List<BillingPartyLinkCode>> codesOf(String workspaceId);

  /// An admin of [workspaceId] makes a code; the same [requestId] again
  /// answers the same code, without its text.
  Future<MadeBillingPartyLinkCode> makeCode(String workspaceId, String requestId);

  /// An admin of the business revokes one of its codes.
  Future<void> revokeCode(String codeId);

  /// An admin of the business asked confirms ([accept]) or refuses.
  /// [mirror] is the opposite direction, confirmed with the same decision.
  Future<MirrorOutcome> decide(
    String linkId, {
    required bool accept,
    MirrorChoice mirror = const MirrorChoice.none(),
  });

  /// Either side ends a link.
  Future<void> revoke(String linkId);
}

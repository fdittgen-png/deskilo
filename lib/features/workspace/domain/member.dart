// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../profile/domain/personal_info.dart';
import 'overage_policy.dart';
import 'workspace_permission.dart';

part 'member.freezed.dart';

/// Membership status (spec §7.2). Enum values are persisted by name —
/// never rename.
enum MemberStatus {
  active,
  paused,

  /// Joined but not yet validated by the workspace (0051): the member
  /// waits on the approval screen until owner/admins confirm.
  pending,
  exited,

  /// Only a customer of the business: billed there, and never a member of it. The row stands among the members' for
  /// whoever may read the customers; it is counted, listed and offered nowhere a member is.
  customer,
}

/// Co-ownership flavor (migration 0058). Wire values by name.
enum CoOwnerStatus {
  none,

  /// Owner permissions NOW + automatic succession.
  active,

  /// Successor-in-waiting: becomes owner when activated by the owner or
  /// when the last owner leaves.
  passive;

  static CoOwnerStatus fromWire(String? raw) =>
      CoOwnerStatus.values.asNameMap()[raw] ?? CoOwnerStatus.none;
}

/// #1110 — how a membership began. Written by the path that creates the
/// row (`members.origin`), never derived afterwards: the fact is known
/// exactly once, at the moment of writing, and the inference you could
/// make later is lossy. A founder and an invited admin are identical
/// once both are `is_admin`.
///
/// It is NOT a status and carries no judgement — a delegated member is
/// not a lesser one. The wording that shows it says what happened
/// ("Created by an admin"), never what somebody is.
///
/// Persisted by name. [unknown] is the #1088 rule applied here: a value
/// a newer server sends must not crash an older client, so an
/// unrecognised origin reads as unknown and shows nothing rather than
/// taking the screen down.
enum MemberOrigin {
  /// Created the workspace. `create_workspace` inserts this member
  /// alongside the space itself — on both twins, because one act makes
  /// two rows.
  founder,

  /// Redeemed a code: the workspace's own `invite_code`, or a personal
  /// invitation.
  invited,

  /// An admin created the profile before the person had an account
  /// (#887), and it stays `delegated` after they claim it — `claimedAt`
  /// says when, this says how.
  delegated,

  /// #3308 — a customer record written by a guest pass sold at the desk:
  /// no account, no subscription, no role; the invoice's buyer.
  guest,

  /// Not a value this build knows.
  unknown;

  static MemberOrigin fromDb(String? raw) =>
      MemberOrigin.values.asNameMap()[raw] ?? MemberOrigin.unknown;
}

/// What the VAT number check of a customer said, as the server stored it: the number asked, the answer's stored word, the
/// consultation number that proves it, when it was asked, and what was said when nothing was found out.
typedef MemberVatCheck = ({String vatId, String status, String consultation, DateTime? checkedAt, String detail});

/// A user's participation in one workspace. Roles are additive flags
/// (spec §2): every member is a worker; admin/owner add capabilities.
@freezed
sealed class Member with _$Member implements SystemStamped {
  const Member._();

  const factory Member({
    required String id,
    required String workspaceId,
    required String userId,
    /// Stable person; userId remains the optional local login link.
    String? personId,
    /// Null inherits the profile document language; empty follows workspace.
    String? preferredLocaleOverride,
    required bool isAdmin,
    required bool isOwner,
    required MemberStatus status,

    /// Subscription percentage 1–100 (ADR 0008): the membership level the
    /// fee band and the half-day entitlement derive from.
    @Default(100) int subscriptionPct,

    /// What happens once the member has used their whole monthly
    /// entitlement (migration 0041): blocked (default), pay-as-you-go, or
    /// buy-a-package.
    @Default(OveragePolicy.blocked) OveragePolicy overagePolicy,

    /// Wall-mounted tablet account (migration 0043): the app locks to the
    /// plan view; real members act through it by presenting a badge.
    @Default(false) bool isKiosk,

    /// Cap on simultaneous open reservations (migration 0044): at most
    /// this many bookings with status reserved/checked-in that have not
    /// ended yet. Null = unlimited. Set by owner/admins for OTHERS only —
    /// never self-service.
    int? maxActiveReservations,

    /// Explicit permission to hold OVERLAPPING bookings (#628, migration
    /// 0119): how many active reservations may cover the same moment.
    /// Null = follow `booking_rules.simultaneous_reservations`, itself
    /// defaulting to 1 — the historical one place at a time. Set by
    /// owner/admins for OTHERS only, never self-service.
    int? maxSimultaneousReservations,

    /// #985 — who this member is for VAT (`members.vat_treatment`,
    /// 0182): the wire of `VatTreatment`. 'auto' is today's rule.
    @Default('auto') String vatTreatment,

    /// #985 — the reason printed when the buyer is exempt.
    @Default('') String vatExemptionReason,

    /// #1916 (0349) — whether this customer acts as a `business` or a
    /// `consumer`; null = not stated (the workspace default applies).
    String? customerCapacity,

    /// #2358 (0414) — where this customer receives e-invoices (BT-49),
    /// its EAS scheme, and the county or province of its address
    /// (BT-54). Frozen into each invoice's buyer snapshot.
    @Default('') String einvoiceEndpointId,
    @Default('') String einvoiceEndpointScheme,
    @Default('') String billingSubdivision,

    /// How this customer usually pays: the stored word of the list of payment
    /// methods; null = not stated.
    String? defaultPaymentMethod,

    /// Whether an order made this customer for one sale.
    @Default(false) bool oneTime,

    /// The last check of this customer's VAT number; null = never checked.
    /// Written by the server's check only: no save of a member sends it.
    MemberVatCheck? vatCheck,

    /// Whether this member may reserve/check into a WHOLE level (0050);
    /// granted by the owner or an admin, never self-set.
    @Default(false) bool canReserveLevel,

    /// Co-ownership (0058): active = owner permissions now + automatic
    /// succession; passive = successor-in-waiting.
    @Default(CoOwnerStatus.none) CoOwnerStatus coOwner,

    /// When this member joined the workspace (`members.joined_at`).
    ///
    /// #793 — it is what lets the avatar monograms be first-come,
    /// first-served: the letters a member is given never move again
    /// because someone with an earlier name joined later.
    DateTime? joinedAt,

    /// #887 — the identity of a MANAGED member (no account yet): what
    /// the admin typed, carried until the person claims the profile.
    /// Empty once claimed — the data then lives on their profile.
    /// The PUBLIC half of a managed identity (0161): name, company and
  /// country — what a co-member legitimately sees. The contact and tax
  /// fields live behind [ManagedProfileAccess] and arrive only through
  /// `managed_identity_of`, which logs the read.
  @Default(PersonalInfo.empty) PersonalInfo managedIdentity,

  /// #914 — the addressee line, derived server-side, readable by every
  /// member because the directory needs a name.
  @Default('') String managedName,

  /// #928 — "N° adhérent": drawn from the workspace's `member` series
  /// when the membership is created, never changed, frozen into every
  /// invoice's buyer party. '' only for rows older than 0165's backfill.
  @Default('') String memberNumber,

  /// #945 — the site whose address this member's documents carry; null
  /// is the workspace's default site.
  String? homeSiteId,

  /// #914 — who may administer this profile: roles, named members, or
  /// both. Empty = the rule nobody narrowed (owner and admin).
  @Default(<String, dynamic>{}) Map<String, dynamic> managedAccess,

    /// #887 — when the person took the profile over; null while managed
    /// and for members who joined by themselves.
    DateTime? claimedAt,

    /// The record this one was joined into; null for a record of its own. A joined record keeps its number and its
    /// documents and is offered nowhere.
    String? joinedInto,

    /// #1110 — how this membership began. Defaults to [MemberOrigin.unknown]
    /// rather than a guess: a row from a server that predates 0200 has
    /// no answer, and inventing one would put a wrong chip on a real
    /// person's profile.
    @Default(MemberOrigin.unknown) MemberOrigin origin,

    /// #881 — the member's own payment conditions (keys on top of the
    /// workspace's); null = inherit everything. Changed only through a
    /// validated payment_terms_change request.
    PaymentTerms? paymentTerms,

    /// #4522 -- the member's own payment-term profile; null = the business's default. Changed only through a validated
    /// payment_terms_change request.
    String? paymentTermProfileId,
    /// #992 — the server's stamp on this row.
    @Default(SystemColumns.none) SystemColumns system,
  }) = _Member;

  /// #887 — a member an admin runs on the person's behalf: no account
  /// ([userId] is ''), so nothing addressed to a user reaches anyone.
  bool get isManaged => userId.isEmpty;

  /// Whether this is somebody the business only bills, and no member of it.
  bool get isOnlyCustomer => status == MemberStatus.customer;

  /// Admin capability (owners inherit it, spec §2).
  bool get canAdminister =>
      (isAdmin || isOwner) && status == MemberStatus.active;

  /// Owner-level PERMISSION (0058): literal owners and ACTIVE co-owners.
  /// Use this for permission gates; use [isOwner] only where literal
  /// ownership matters (role chips, last-owner semantics).
  bool get actsAsOwner =>
      (isOwner || coOwner == CoOwnerStatus.active) &&
      status == MemberStatus.active;

  /// #3903 — who may send an e-invoice, exactly as the send function decides
  /// it: an active member who is the owner, or who holds issueInvoices
  /// through the permission matrix ([held]) — an administrator or a
  /// co-owner like anyone given it by a role.
  bool maySendEInvoices(Set<WorkspacePermission> held) =>
      status == MemberStatus.active &&
      (isOwner || held.contains(WorkspacePermission.issueInvoices));
}

/// The user ids that HAVE a profile to fetch (#962): managed members
/// carry the empty string as their user id and are left out, because
/// one malformed uuid fails the whole `in` query.
List<String> accountIdsOf(Iterable<Member> members) =>
    [for (final m in members) if (!m.isManaged) m.userId];

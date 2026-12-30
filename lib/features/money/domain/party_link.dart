// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 step 3 -- a teacher or a supplier linked to the DesKilo business it is (1108), with that business's consent:
// the host asks with the link code the business gave it, an admin of the business confirms or refuses, either side
// ends the link. The states, the code and the refusals are those of the billing customers' links (1048, 1059).
import 'billing_party_link.dart';

export 'billing_party_link.dart'
    show
        BillingPartyLinkRefusal,
        BillingPartyLinkRefusalKind,
        BillingPartyLinkState,
        billingPartyLinkCodeOf,
        billingPartyLinkRefusalKindOf;
export 'link_auto_accept.dart';

/// What a link names on the host's side.
enum PartyLinkKind {
  teacher('teacher'),
  supplier('supplier');

  const PartyLinkKind(this.wire);

  final String wire;

  static PartyLinkKind fromWire(Object? word) => word == 'supplier' ? supplier : teacher;
}

/// What a shared teacher still needs at the host before any hour belongs to the linked business.
enum HoursMissing {
  /// No engagement of the teacher names a supplier.
  engagement,

  /// The supplier in the teacher's engagement is not linked with that business.
  supplierLink,

  /// The open business had a chosen date and the other is a real one, which receives nothing from it.
  chosenDate;

  /// The word of the server; null when nothing is missing, or when it says something this app does not know.
  static HoursMissing? fromWire(String? word) => switch (word) {
    'engagement' => engagement,
    'supplier_link' => supplierLink,
    'chosen_date' => chosenDate,
    _ => null,
  };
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
    this.hoursShared = false,
    this.hoursSharedFrom,
    this.hoursMissing,
    this.autoAccept,
    this.told,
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

  /// #4690 step 4 -- whether the host shares the teacher's classes held with the business.
  final bool hoursShared;

  /// The first day whose hours are shared, in the host's calendar; null while none are, or when the server does not say it.
  final DateTime? hoursSharedFrom;

  /// Why the business reads no hour although they are shared; null when nothing is missing.
  final HoursMissing? hoursMissing;

  /// Whether the open business takes over by itself what the linked supplier sends about orders; null when it is off.
  final LinkAutoAccept? autoAccept;

  /// Whether the linked supplier is told of a refused invoice; null for a teacher, and on a server that tells nothing.
  final SupplierTold? told;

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
    hoursShared: next == BillingPartyLinkState.confirmed && hoursShared,
    hoursSharedFrom: next == BillingPartyLinkState.confirmed ? hoursSharedFrom : null,
    told: told,
  );

  /// The same link with [setting] as what is taken over by itself; null is off.
  PartyLink withAutoAccept(LinkAutoAccept? setting) => PartyLink(
    id: id,
    kind: kind,
    subjectId: subjectId,
    targetWorkspaceId: targetWorkspaceId,
    state: state,
    requestedAt: requestedAt,
    decidedAt: decidedAt,
    revokedAt: revokedAt,
    business: business,
    hoursShared: hoursShared,
    hoursSharedFrom: hoursSharedFrom,
    hoursMissing: hoursMissing,
    autoAccept: setting,
    told: told,
  );

  /// The same link with [setting] as what its supplier is told.
  PartyLink withTold(SupplierTold? setting) => PartyLink(
    id: id,
    kind: kind,
    subjectId: subjectId,
    targetWorkspaceId: targetWorkspaceId,
    state: state,
    requestedAt: requestedAt,
    decidedAt: decidedAt,
    revokedAt: revokedAt,
    business: business,
    hoursShared: hoursShared,
    hoursSharedFrom: hoursSharedFrom,
    hoursMissing: hoursMissing,
    autoAccept: autoAccept,
    told: setting,
  );

  /// The same link with its hours [shared] since [from], and what is [missing] for them.
  PartyLink withHoursShared({required bool shared, DateTime? from, HoursMissing? missing}) => PartyLink(
    id: id,
    kind: kind,
    subjectId: subjectId,
    targetWorkspaceId: targetWorkspaceId,
    state: state,
    requestedAt: requestedAt,
    decidedAt: decidedAt,
    revokedAt: revokedAt,
    business: business,
    hoursShared: shared,
    hoursSharedFrom: shared ? from : null,
    hoursMissing: shared ? missing : null,
    autoAccept: autoAccept,
    told: told,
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
    this.match,
  });

  /// The own record that carries the asking business's tax number, for whoever manages those records.
  final LinkMatch? match;

  final String id;
  final PartyLinkKind kind;
  final String host;
  final String subject;
  final BillingPartyLinkState state;
  final DateTime requestedAt;
}

/// #4690 step 4 -- a class a teacher held for the host: its day in the host's calendar, its times, minutes and service.
typedef HeldClass = ({DateTime day, DateTime startsAt, DateTime endsAt, int minutes, String service});

/// The classes one teacher held for a host that shares them with the teacher's business.
class TeacherHours {
  const TeacherHours({
    required this.linkId,
    required this.teacher,
    required this.classes,
    this.sharedFrom,
    this.engagementMissing = false,
    this.chosenDate = false,
  });

  final String linkId;
  final String teacher;
  final List<HeldClass> classes;

  /// The first day whose hours the host shares; null when the server does not say it.
  final DateTime? sharedFrom;

  /// Whether the host has no engagement of this teacher that runs through the business that reads.
  final bool engagementMissing;

  /// Whether the host is a test business that had a chosen date: a real business receives nothing from it.
  final bool chosenDate;

  int get minutes => classes.fold(0, (sum, c) => sum + c.minutes);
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
  /// [mirror] is the opposite direction, confirmed with the same decision.
  Future<MirrorOutcome> decide(
    String linkId, {
    required bool accept,
    MirrorChoice mirror = const MirrorChoice.none(),
  });

  /// Either side ends a link.
  Future<void> revoke(String linkId);

  /// The host shares (or withdraws) a confirmed teacher link's classes held with the teacher's business, from the day
  /// [from] on; without one a new share starts today and one that stands keeps its day.
  Future<void> shareHours(String linkId, {required bool share, DateTime? from});

  /// The classes held for [hostWorkspaceId] by the teachers it shares with [workspaceId], from [from] to [to] (days).
  Future<List<TeacherHours>> hoursOf(String workspaceId, String hostWorkspaceId, DateTime from, DateTime to);
}

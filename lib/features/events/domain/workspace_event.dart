// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:freezed_annotation/freezed_annotation.dart';

import '../../workspace/domain/member.dart';
import 'event_decision.dart';
import 'validation_policy.dart';

part 'workspace_event.freezed.dart';

/// Event kinds and lifecycle (spec §3/§8). Persisted by [dbName] — never
/// rename a stored value.
enum EventType {
  reservation,
  payment,
  expense,
  adjustment,
  serviceCharge('service_charge'),

  /// A member's request for extra half-days beyond their subscription
  /// entitlement (migration 0031). Always self-initiated; validators
  /// decide per the owner's policy.
  quota,

  /// An owner-initiated admin promotion/demotion (migration 0035),
  /// confirmed through the validation quorum before it applies.
  roleChange('role_change'),

  /// A new member's join awaiting the workspace's welcome (0051):
  /// confirmed → active membership, rejected → exited.
  memberJoin('member_join'),

  /// A whole-SPACE reservation (desk/office/level, 0059) awaiting the
  /// validation quorum: the booking blocks the space immediately, a
  /// reject cancels it.
  spaceReservation('space_reservation'),

  /// An invoice matched to its payment (0067): everyone with invoicing
  /// access sees it; with a configured rule the match awaits the
  /// quorum — a reject REOPENS the invoice.
  invoicePayment('invoice_payment'),

  /// #2380 (0650) — a confirmed match of money in was undone: a record on
  /// the timeline beside the payment it undid. Applied, never pending, with
  /// no validation policy; it moves no money and is not a payment.
  invoicePaymentReversed('invoice_payment_reversed'),

  /// A member's request to delete a PAST or CHECKED-IN booking (0097,
  /// #492): confirm cancels it (unused), reject keeps it on the record
  /// (the check-in was merely forgotten). Always another person decides.
  reservationDelete('reservation_delete'),
  /// #726 — an automatic payment reminder (dunning level N) for the
  /// subject's open invoice; applied, never pending.
  invoiceReminder('invoice_reminder'),
  /// #739 — a negotiated tariff proposed for a member; pending until the
  /// rule's validators confirm, then the member's own prices.
  priceNegotiation('price_negotiation'),

  /// #767 — a member's recurring-expense SCHEDULE awaiting validation:
  /// confirmed → the schedule turns active and the sweep materialises
  /// its occurrences; rejected → it never runs.
  expenseSchedule('expense_schedule'),

  /// #828 — a shared expense distributed over the members (0147).
  expenseRepartition('expense_repartition'),

  /// Cancelling the outstanding remainder of a PARTIALLY PAID invoice
  /// (0100, #504): confirm writes the remainder off and archives the
  /// invoice; reject keeps it open and owed. Another person decides.
  invoiceWriteoff('invoice_writeoff'),

  /// #833 — the member asking for an early departure to stop billing,
  /// and an admin removing a usage record. Both are decided by somebody
  /// other than the person who asked.
  usageCorrection('usage_correction'),
  usageRecordDelete('usage_record_delete'),

  /// #881 — an authorised admin asks to change a member's payment
  /// conditions; confirmed → the override is written by trigger.
  paymentTermsChange('payment_terms_change'),

  // #982 — the six domains that had no policy: money acts of record,
  // memberships, subscriptions and the matrix itself.
  invoiceIssue('invoice_issue'),
  invoiceVoid('invoice_void'),
  refund('refund'),
  memberStatusChange('member_status_change'),
  subscriptionChange('subscription_change'),
  matrixChange('matrix_change'),

  /// #2569 — a premises lease's notice or a rent change above the policy's
  /// minimum, held for a second person; confirmed → applied as asked.
  leaseChange('lease_change'),

  /// #2575 — a supplier bill above the rent a contract expects: the
  /// accepted difference, held for a second person when a policy exists.
  commitmentVariance('commitment_variance'),

  /// A workspace-wide badge sign-in ceiling has paused further attempts.
  badgeSecurityAlert('badge_security_alert'),

  /// #3132 — the workspace's bank account was changed through an assistant,
  /// after the person confirmed it in the app; the owners are told.
  paymentInstructionsChange('payment_instructions_change'),

  /// #3278 — a privacy incident (a data breach, a wrong invoice) recorded by
  /// the personal data admin or an owner; each holder of managePrivacy is told.
  privacyIncident('privacy_incident'),

  /// #3510 — a payment provider's settlement report was refused and kept for
  /// review (changed after it was recorded, or a cost in another currency);
  /// each member who may see the finances is told once.
  settlementReview('settlement_review'),

  /// #3672 — a new invoice told to its customer (the feed entry; its push is
  /// queued from the server). One per invoice, applied, never a request.
  invoiceIssued('invoice_issued'),

  /// #3675 — a device was enrolled as a kiosk of the business, or revoked;
  /// every owner is told who did it and which device.
  kioskDevice('kiosk_device'),

  /// #3914 — a payment provider's or the e-invoicing channel's credentials
  /// were set, replaced or cleared: which provider and the names of the keys,
  /// never a value. Read by those who manage the integrations.
  credentialChange('credential_change'),

  /// #4136 — a payment attempt the reconciliation could not check at its
  /// provider: which payment, whose, and why; told once per attempt to those
  /// who read the finances, ended when the attempt is read, paid or ended.
  paymentAttemptUnreadable('payment_attempt_unreadable'),

  /// #4295 — a cycle count task still open past its due day: told once per task
  /// to those who manage the stock, ended when the task is complete or cancelled.
  /// Nobody decides it.
  stockCountOverdue('stock_count_overdue'),
  /// #4294 — an item at or below its reorder point at a site: told once per point to those who
  /// manage the stock or the purchases, ended (with the time) when the stock rises above it.
  stockLow('stock_low'),
  /// #4325 — an e-invoice attempt that stopped half-way: its outcome is
  /// unknown (a dispatch with no outcome after its time) or it was prepared
  /// and never sent. Told once per transmission to those who may issue
  /// invoices, ended when the transmission changes phase. Nobody decides it.
  einvoiceOutcomeUnknown('einvoice_outcome_unknown'),

  /// #4168 — a business that bills this one asks to confirm that its customer
  /// is this business: told once per request to those who manage the members,
  /// ended when the link is answered or withdrawn. It carries the link only;
  /// who asks is read on the links screen. Nobody decides the event itself.
  billingPartyLinkRequested('billing_party_link_requested'),

  /// Three people or an administrator say that the link of a WhatsApp group does not work: told once for a link to those who manage the
  /// groups, ended by a new link. It names the group and nobody who said so. Nobody decides it.
  whatsappLinkBroken('whatsapp_link_broken'),

  /// The business was put to rest, or it goes on again.
  businessRest('business_rest'),

  /// #3855 — a supplier was linked to a member of the business as the same person, or unlinked: what the link
  /// command did, for those who manage purchases. Nobody decides it.
  supplierPartyLink('supplier_party_link'),

  /// #4690 step 3 -- another business asks to link one of its teachers or suppliers to this one (1108).
  partyLinkRequested('party_link_requested'),

  /// #4690 — a member who left or was erased held roles that stay without them (a teacher, a supplier): told once to
  /// those who manage the members. Nobody decides it.
  memberRolesLeft('member_roles_left'),

  /// #3639 -- what a person who booked a session is told, in their own account only (nobody else reads it): booked, a
  /// reminder before the start, a place held for them from the waiting list, the session called off (with whether what
  /// paid for it comes back). The payload names the session and its times; the entry leads to it. Nobody decides it.
  sessionBooked('session_booked'),
  sessionReminder('session_reminder'),
  sessionPlaceOffered('session_place_offered'),
  sessionCalledOff('session_called_off'),

  /// #3636 -- a session the person booked moved with its people (the planner's move): the payload names it as it now
  /// stands. Nobody decides it.
  sessionMoved('session_moved'),

  /// #3635 -- a check-in that came after the attendance closed, asked for a place left as not come (by the person or by
  /// staff who check people in): validators decide; accepted, the place counts as attended and the use it spent comes
  /// back once (1178).
  sessionLateCheckIn('session_late_check_in'),

  /// #5255 -- a practitioner asks for a substitute for a session of their own, still to come: those who plan sessions
  /// read and decide it; the session keeps its practitioner until a planner changes it (1221).
  sessionSubstitute('session_substitute'),

  /// A member asks to be away, or for more days of an absence that was approved: whoever the rule names decides. The event
  /// holds the time and never the reason.
  memberAbsence('member_absence'),

  /// A member recorded their own time on a project: whoever the rule names accepts it, and until then it counts nowhere.
  /// The event holds project, day, length and words, never a price.
  projectTime('project_time'),

  /// A practitioner's room reservation that waits for a validation: the room is held meanwhile, kept when it is accepted
  /// and free again when it is refused or left unanswered.
  sessionRoomReservation('session_room_reservation'),

  /// What whoever teaches a session is told, in their own account only: somebody took a place after the cancellation
  /// deadline, somebody cancelled their own place after it, or the session was called off because fewer people booked
  /// than its smallest number (that one names no booking). The entry leads to the session's people. Nobody decides it.
  sessionBookedLate('session_booked_late'),
  sessionCancelledLate('session_cancelled_late'),
  sessionBelowMinimum('session_below_minimum'),

  /// What a person who holds a pass (a trial, a membership sold for a time) is told when it ends soon and they have not
  /// renewed it, in their own account only: the payload names the holding, its name and its last day. The entry leads to
  /// what they hold. Nobody decides it.
  sessionPassEnding('session_pass_ending'),

  /// What a person who asked to join a class or a course is told of the business's decision, in their own account only:
  /// accepted (a place, or a waiting entry, the payload's `request.outcome` says which) or declined (with the reason
  /// given, if any). Nobody decides it: it is the decision.
  sessionRequestAccepted('session_request_accepted'),
  sessionRequestDeclined('session_request_declined'),

  /// What a practitioner is told when the business reserves a room for them or moves their reservation, in their own
  /// account only: the payload names the reservation, the room and its time, never a price. The entry leads to their own
  /// rooms, where the reservation is opened. Nobody decides it.
  sessionRoomReserved('session_room_reserved'),
  sessionRoomMoved('session_room_moved'),

  /// What a person is told when a colleague links them to a teacher of the business, or takes the link back, in their own
  /// account only: the payload names the teacher and whether the link stands. Nobody decides it.
  sessionTeacherAccount('session_teacher_account'),

  /// A member ended their own membership: told once to those who manage the members, with the number of bookings still ahead.
  /// Nobody decides it.
  memberLeft('member_left'),

  /// The decision audit of a request to join a class: who accepted or declined it, or that it lapsed unanswered. Written
  /// decided; read by the person it is about, who decided and whoever books for anyone.
  sessionJoinRequest('session_join_request'),

  /// The only person who could decide on a bill or a claim of their own did: what, for how much, on which document.
  /// Written decided, for those who read the finances or decide the expenses.
  soleDecision('sole_decision'),

  /// The tax of an approved supplier's bill was stated afterwards. A notice, never waiting.
  purchaseTaxQualified('purchase_tax_qualified'),

  /// A supplier's credit note made a held bill agree with the accepted goods, which ended its hold.
  purchaseHoldEnded('purchase_hold_ended'),

  /// #1088 — a wire word THIS build does not know. The `events.type`
  /// constraint has been widened six times; a client that has not been
  /// updated yet must still show the rest of the feed, and must still
  /// show that something happened. Never written by the client.
  unknown;

  const EventType([String? dbName]) : _dbName = dbName;

  final String? _dbName;

  /// The value stored in events.type (snake_case where Dart camelCases).
  String get dbName => _dbName ?? name;

  /// An unrecognised wire word degrades to [unknown] — it never throws.
  /// One row the server has learned to write must not cost the reader
  /// the whole feed.
  static EventType fromDb(String value) =>
      values.firstWhere((t) => t.dbName == value, orElse: () => unknown);
}

enum EventAction {
  created,
  modified,
  cancelled,
  submitted,
  approved,
  rejected,

  /// #1088 — see [EventType.unknown].
  unknown;

  static EventAction fromDb(String value) =>
      values.firstWhere((a) => a.name == value, orElse: () => unknown);
}

enum EventStatus {
  applied,
  pending,
  confirmed,
  rejected,
  expired,

  /// #4140 (0800) — the person who declared a payment took it back before
  /// the business decided: ended, nothing confirmed or refused.
  withdrawn,

  /// #1088 — see [EventType.unknown].
  unknown;

  static EventStatus fromDb(String value) =>
      values.firstWhere((s) => s.name == value, orElse: () => unknown);
}

/// The unifying auditable record of the Events space (spec §8). When actor
/// and subject differ the event runs through the confirmation protocol.
@freezed
sealed class WorkspaceEvent with _$WorkspaceEvent implements SystemStamped {
  const WorkspaceEvent._();

  const factory WorkspaceEvent({
    required String id,
    required String workspaceId,
    required EventType type,
    required EventAction action,
    required String actorMemberId,
    required String subjectMemberId,
    String? reservationId,
    required Map<String, dynamic> payload,
    required EventStatus status,
    required DateTime createdAt,
    DateTime? decidedAt,
    /// #992 — the server's stamp on this row.
    @Default(SystemColumns.none) SystemColumns system,
  }) = _WorkspaceEvent;

  bool get isPending => status == EventStatus.pending;

  bool get actorIsSubject => actorMemberId == subjectMemberId;

  /// Expenses, self-recorded payments, self-reported service charges and
  /// quota requests are decided by ANOTHER admin (spec §9
  /// no-self-approval, #129; 0031); everything else by the subject
  /// (§8.2).
  bool get needsAdminDecider =>
      type == EventType.expense ||
      type == EventType.quota ||
      type == EventType.reservationDelete ||
      type == EventType.invoiceWriteoff ||
      // #816 — a match, a refund or a settlement is decided by the
      // validators, never by the billed member (0101 refuses them).
      type == EventType.invoicePayment ||
      type == EventType.roleChange ||
      type == EventType.memberJoin ||
      ((type == EventType.payment || type == EventType.serviceCharge) &&
          actorIsSubject);

  /// #4881 -- the subject's own say decides (as respond_to_event): a reservation someone else made for them, or a
  /// payment, a service charge or a usage deletion someone else raised against them. Never their own request: the
  /// owner's rule is that nobody approves their own request unless a rule of the business says so. The event does not know
  /// whether its subject has a login: without one the server waits for no yes of theirs, and nobody is asked for it here.
  bool get subjectDecides =>
      !actorIsSubject &&
      (type == EventType.reservation ||
          type == EventType.payment ||
          type == EventType.serviceCharge ||
          type == EventType.usageRecordDelete);

  /// Whether the server would accept a decision from [me] right now
  /// (#107, #130 quorum). Mirrors respond_to_event (migration 0086):
  ///  - the subject of an admin-initiated event decides (and must accept);
  ///  - owners always validate; admins per [policy] eligibility;
  ///  - NEVER the actor (#434, owner rule: only another person
  ///    validates — the old #107 solo escape hatch is gone), and never
  ///    the subject of someone else's action outside rule (a);
  ///  - never someone who [alreadyDecided] (one decision per validator).
  ///
  /// [alone] is what the server says of this request: whoever asked is the only person who can decide it. Then the owner
  /// who asked decides it, whatever the rule says of one's own. While somebody else can decide it, an owner's request
  /// about themselves is not theirs under a rule that asks one person after another, also where the owner may validate
  /// their own: the server waits for that other person.
  bool isDecidedBy(
    Member me, {
    required ValidationPolicy policy,
    bool alreadyDecided = false,
    bool alone = false,
  }) {
    if (!isPending || alreadyDecided) return false;
    if (me.status != MemberStatus.active) return false;
    if (alone && me.isOwner && me.id == actorMemberId) return true;
    // (a) the subject of someone else's action, where their say decides (#4881: never their own request).
    if (subjectDecides && subjectMemberId == me.id) return true;
    // (b) owners always, (c) admins per policy.
    // #732 — the rule's SCOPE (mirrors respond_to_event, 0135).
    final inScope = switch (policy.validatorScope) {
      'members' => true,
      'listed' => policy.eligibleAdminIds.contains(me.id),
      _ => me.isAdmin &&
          policy.adminsMayValidate &&
          (policy.eligibleAdminIds.isEmpty ||
              policy.eligibleAdminIds.contains(me.id)),
    };
    if (!me.isOwner && !inScope) return false;
    // The subject never validates what someone else did to them (their
    // say is rule (a) above, when they have one).
    if (me.id == subjectMemberId && me.id != actorMemberId) return false;
    // No self-approval (#434) — one's own event is validated by another
    // person, or expires unvalidated. #840 leaves exactly one door open,
    // and only the owner has the key: a rule that says so explicitly.
    if (me.id != actorMemberId) return true;
    if (!me.isOwner || !policy.ownerMaySelfValidate) return false;
    // A rule in sequence keeps the door shut on what the owner asked about themselves; with nobody else to decide it,
    // [alone] has answered above. What they asked about another person stays theirs.
    return !policy.sequential || subjectMemberId != me.id;
  }

  DateTime? get payloadStart => _payloadTime('starts_at');

  DateTime? get payloadEnd => _payloadTime('ends_at');

  DateTime? _payloadTime(String key) {
    final value = payload[key];
    return value is String ? DateTime.tryParse(value) : null;
  }

  /// #4825 -- the amount the event asks for, in minor units, when it names one.
  int? get payloadAmountMinor => (payload['amount_cents'] as num?)?.toInt();

  String? get payloadTargetId =>
      (payload['seat_id'] ?? payload['office_id']) as String?;
}

/// The events of [all] that [me] may decide now, in feed order: each one
/// judged against its type's rule from [policies] and against the
/// decisions already recorded for it, so a validator who has decided is
/// not asked again. Nobody signed in decides nothing. [alone] holds the ids of
/// the requests only whoever asked can decide.
List<WorkspaceEvent> eventsAwaitingDecisionBy(
  Member? me,
  Iterable<WorkspaceEvent> all, {
  required List<ValidationPolicy> policies,
  required Map<String, List<EventDecision>> decisions,
  Set<String> alone = const {},
}) {
  if (me == null) return const [];
  return [
    for (final e in all)
      if (e.isDecidedBy(
        me,
        policy: policyFor(e.type.dbName, policies),
        alreadyDecided:
            (decisions[e.id] ?? const []).any((d) => d.memberId == me.id),
        alone: alone.contains(e.id),
      ))
        e,
  ];
}

/// Whether [me] is an owner with a waiting request of their own in [all]: only then does the server have to say whether
/// they decide it alone.
bool mayDecideAlone(Member? me, Iterable<WorkspaceEvent> all) =>
    me != null && me.isOwner && all.any((e) => e.isPending && e.actorMemberId == me.id);

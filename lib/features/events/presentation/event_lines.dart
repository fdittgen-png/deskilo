// SPDX-License-Identifier: AGPL-3.0-or-later
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/i18n/rate_format.dart';
import '../../../core/l10n/payment_instructions_labels.dart';
import '../../../l10n/app_localizations.dart';
import '../../money/domain/usage_record.dart';
import '../domain/event_decision.dart';
import '../domain/event_payload_from_json.dart';
import '../domain/later_bill_from_json.dart';
import '../domain/member_left_from_json.dart';
import '../domain/party_roles_from_json.dart';
import '../domain/payment_terms_change_from_json.dart';
import '../domain/session_notice_from_json.dart';
import '../domain/validation_policy.dart';
import '../domain/workspace_event.dart';
import 'event_booking_changed_line.dart';
import 'event_credential_change_line.dart';
import 'event_join_line.dart';
import 'event_pass_ending_line.dart';
import 'event_pause_line.dart';
import 'event_person_name.dart';
import 'event_project_time_line.dart';
import 'event_session_request_line.dart';
import 'event_session_room_line.dart';
import 'event_sole_decision_line.dart';
import 'event_stock_low_line.dart';
import 'event_timetable_request_line.dart';
import 'link_answer_line.dart';
import 'role_rights_line.dart';
import 'void_goods_lines.dart';

// #1306 — the sentences a pending decision is shown with, shared by the
// events face and the calendar, which carries the decisions when the
// bell is switched off. One wording, wherever the question is asked.

/// #2085 — a role's name as an event recorded it ([names] is the
/// `role_names` map of the payload), in [locale], then English, then
/// [fallback] (the key) when the record carries no name at all.
String roleNameIn(Object? names, String locale, String fallback) {
  if (names is Map) {
    final own = names[locale] ?? names['en'];
    if (own is String && own.trim().isNotEmpty) return own;
  }
  return fallback;
}

/// The day of a service and the month of its bill, when the bill of its own month had gone out before; null otherwise.
String? _laterBill(AppLocalizations l10n, WorkspaceEvent event, AppFormat? format) {
  final bill = laterBillFromJson(event.payload);
  if (format == null || bill == null) return null;
  return l10n.eventServiceLaterBill(format.date(bill.day), format.dates(DateShape.monthYear).format(bill.month));
}

/// The sentence [event] is shown with: who did or asks what, and under it what was said of the goods of a cancellation.
String eventLine(
  AppLocalizations l10n,
  WorkspaceEvent event,
  Map<String, String> names,
  Map<String, String> targets,
  MoneyFormat currency, {
  // #5002 -- a day the sentence names is written as the page writes dates
  AppFormat? format,
}) {
  if (orderOpenAgainIn(event) case final order?) return l10n.eventOrderOpenAgain(order.number);
  final actor = event.actorMemberId.isEmpty ? '' : eventPersonName(l10n, names, event.actorMemberId);
  final target = targets[event.payloadTargetId] ?? '';
  final cents = event.payload['amount_cents'] as int?;
  final amount = cents == null ? '' : currency.formatMinor(cents);
  var line = switch ((event.type, event.action)) {
    (EventType.memberStatusChange, _) => memberStatusLine(l10n, event, names, format),
    (EventType.reservation, EventAction.created) =>
      l10n.eventReservationCreated(actor, target),
    (EventType.reservation, EventAction.modified) =>
      bookingChangedLine(l10n, event, actor, targets, format) ?? l10n.eventReservationModified(actor, target),
    (EventType.reservation, EventAction.cancelled) =>
      l10n.eventReservationCancelled(actor, target),
    (EventType.payment, _) =>
      l10n.eventPaymentSubmitted(actor, amount),
    (EventType.expense, _) => (l10n.eventExpenseSubmitted(actor, amount)) +
        // #731 — a supply says what lands on the shelf.
        (event.payload['supply'] is Map
            ? ' · ${(event.payload['supply'] as Map)['quantity']}× '
                '${(event.payload['supply'] as Map)['name']}'
            : '') +
        // #767 — a deviated scheduled occurrence: the validators judge
        // the DIFFERENCE, so the line names the validated amount and
        // the member's explanation.
        (event.payload['deviation_reason'] is String &&
                (event.payload['deviation_reason'] as String).isNotEmpty
            ? ' · ${l10n.eventExpenseDeviation(
                  currency.formatMinor(
                      (event.payload['scheduled_amount_cents'] as num?)
                              ?.toInt() ??
                          0),
                  event.payload['deviation_reason'] as String,
                )}'
            : ''),
    (EventType.serviceCharge, _) => [
          l10n.eventServiceChargeTitle(
            event.payload['name'] as String? ?? '',
            (event.payload['quantity'] as num?)?.toInt() ?? 0,
            amount,
          ),
          ?_laterBill(l10n, event, format),
        ].join(' · '),
    (EventType.quota, _) => l10n.eventQuotaRequested(
          actor,
          (event.payload['half_days'] as num?)?.toInt() ?? 0,
          event.payload['period'] as String? ?? '',
        ),
    // #2085 — a workspace's own role, given or taken back at once: the
    // payload names the role (as it read that day) and the direction.
    (EventType.roleChange, _) when event.payload.containsKey('role_key') =>
      () {
        final role = roleNameIn(
          event.payload['role_names'],
          l10n.localeName,
          '${event.payload['role_key']}',
        );
        final member = eventPersonName(l10n, names, event.subjectMemberId);
        return event.payload['assign'] == true
            ? (l10n.eventRoleGiven(actor, role, member))
            : (l10n.eventRoleTakenBack(actor, role, member));
      }(),
    (EventType.roleChange, _) => (event.payload['make_admin'] == true
            ? l10n.eventRolePromote(actor)
            : l10n.eventRoleDemote(actor)),
    (EventType.reservationDelete, _) => l10n.eventReservationDeleteLine(
          actor,
          _deletedDay(event.payload['starts_at'] as String? ?? '', format),
          event.payload['was_checked_in'] == true
              ? l10n.eventReservationDeleteCheckedIn
              : l10n.eventReservationDeleteUnused,
        ),
    (EventType.invoiceWriteoff, _) => l10n.eventInvoiceWriteoffLine(
          actor,
          event.payload['number'] as String? ?? '',
          amount,
        ),
    (EventType.invoicePayment, _) => l10n.eventInvoicePaid(
          event.payload['number'] as String? ?? '',
          amount,
        ),
    (EventType.invoiceReminder, _) => l10n.eventInvoiceReminderLine(
          event.payload['number'] as String? ?? '',
          (event.payload['level'] as num?)?.toInt() ?? 1,
          amount,
        ),
    // #828 — a shared expense distributed.
    (EventType.expenseRepartition, _) => l10n.eventExpenseRepartitionLine(
          actor,
          event.payload['title'] as String? ?? '',
          amount,
          (event.payload['member_count'] as num?)?.toInt() ?? 0,
        ),
    (EventType.expenseSchedule, _) => l10n.eventExpenseScheduleLine(
          actor,
          event.payload['title'] as String? ?? '',
          amount,
        ),
    (EventType.priceNegotiation, _) => l10n.eventPriceNegotiationLine(
          actor,
          eventPersonName(l10n, names, event.subjectMemberId),
          [
            if (event.payload['subscription_pct'] != null)
              ratePercentText(event.payload['subscription_pct'] as num, locale: currency.locale),
            if (event.payload['fee_cents'] != null)
              currency.formatMinor((event.payload['fee_cents'] as num).toInt()),
            if (event.payload['overage_fee_cents'] != null)
              '${currency.formatMinor((event.payload['overage_fee_cents'] as num).toInt())}/½',
            if (event.payload['discount_percent'] != null)
              '−${ratePercentText(event.payload['discount_percent'] as num, locale: currency.locale)}',
            if (((event.payload['item_count'] as num?)?.toInt() ?? 0) > 0)
              l10n.eventPriceNegotiationItems(
                  (event.payload['item_count'] as num).toInt()),
          ].join(' · '),
        ),
    // #833 — an early departure asked for, and an admin clearing a
    // record. Both name the numbers, because the numbers are the ask.
    (EventType.usageCorrection, _) => l10n.eventUsageCorrectionLine(
          actor,
          usageDuration(
              (event.payload['from_minutes'] as num?)?.toInt() ?? 0),
          usageDuration(
              (event.payload['to_minutes'] as num?)?.toInt() ?? 0),
        ),
    // #881 — validators decide on the conditions themselves.
    (EventType.paymentTermsChange, _) =>
      l10n.eventPaymentTermsChangeLine(actor, _paymentTermsAsked(l10n, event)),
    (EventType.usageRecordDelete ||
            EventType.leaseChange ||
            EventType.commitmentVariance,
        _) =>
      _recordOrLeaseLine(l10n, event, actor, currency),
    (EventType.matrixChange, _) =>
      roleRightsLine(l10n, event, actor) ?? _otherLine(l10n, event, actor, names, currency, target),
    (EventType.projectTime, _) => projectTimeLine(l10n, event, names, format),
    (EventType.sessionPassEnding, _) => passEndingLine(l10n, event, format),
    (EventType.sessionRoomReserved || EventType.sessionRoomMoved, _) => sessionRoomNoticeLine(l10n, event, format),
    (EventType.sessionTeacherAccount, _) => teacherAccountLine(l10n, event),
    (EventType.sessionRequestAccepted || EventType.sessionRequestDeclined || EventType.sessionJoinRequest, _) =>
      sessionRequestLine(l10n, event, actor),
    _ => _otherLine(l10n, event, actor, names, currency, target),
  };
  // Service charges name no actor in the title, so always say whose bill
  // it lands on; other types only when an admin acted for someone else.
  // #2085 — a role given or taken back already names its member.
  if (_appendsSubject(event)) {
    final subject = eventPersonName(l10n, names, event.subjectMemberId);
    line = l10n.eventLineForSubject(line, subject);
  }
  return [line, ...voidGoodsLines(l10n, event)].join('\n');
}

/// The line of the two types that need more than a one-liner: an admin
/// clearing a usage record, and (#2569) a lease's notice or rent change, where
/// validators decide on what the lease would become.
String _recordOrLeaseLine(
  AppLocalizations l10n,
  WorkspaceEvent event,
  String actor,
  MoneyFormat currency,
) {
  final p = event.payload;
  if (event.type == EventType.usageRecordDelete) {
    return l10n.eventUsageRecordDeleteLine(actor, p['space_label'] as String? ?? '');
  }
  // #2575 — validators decide on the difference, the bill and the reason.
  if (event.type == EventType.commitmentVariance) {
    return l10n.eventCommitmentVarianceLine(
      actor,
      currency.formatMinor((p['amount_cents'] as num?)?.toInt() ?? 0),
      p['reference'] as String? ?? '',
      p['due_on'] as String? ?? '',
      p['reason'] as String? ?? '',
    );
  }
  final premises = p['premises'] as String? ?? '';
  if (event.leaseNotice) {
    return l10n.eventLeaseNoticeLine(actor, premises, p['effective_end'] as String? ?? '');
  }
  return l10n.eventLeaseRentLine(
    actor,
    premises,
    currency.formatMinor((p['new_amount_cents'] as num?)?.toInt() ?? 0),
    p['effective_from'] as String? ?? '',
  );
}

/// Quorum progress for pending events whose policy wants more than one
/// accept; null otherwise.
///
/// An open quorum counts what it has: "1/2 validations". A CHAINED rule
/// (#840) is asking for one particular step, so #848 says which one:
/// "Validation 2 of 3 requested". The step is the number the server
/// wrote when the previous accept landed; a rule switched to chained
/// mid-flight has events that never got the marker, and those fall
/// back to the accepts already in hand.
String? eventQuorumProgress(
  AppLocalizations l10n,
  WorkspaceEvent event,
  List<EventDecision> decisions,
  List<ValidationPolicy> policies,
) {
  // Only while pending: the accept that confirms an event leaves the
  // stage one past the end, where it means nothing.
  if (!event.isPending) return null;
  final policy = policyFor(event.type.dbName, policies);
  final required = policy.requiredCount;
  if (required < 2) return null;
  final accepts = decisions.where((d) => d.accept).length;
  if (policy.sequential) {
    final stage = switch (event.payload['validation_stage']) {
      final int value => value,
      final String value => int.tryParse(value) ?? accepts + 1,
      _ => accepts + 1,
    }
        .clamp(1, required);
    return l10n.eventValidationStage(stage, required);
  }
  return l10n.eventValidations(accepts, required);
}

/// #5002 -- the day of a deleted booking as the page writes dates; the stored day as it is when no format is given.
String _deletedDay(String startsAt, AppFormat? format) => switch ((format, DateTime.tryParse(startsAt))) {
  (final f?, final at?) => f.dates(DateShape.date).format(f.wall(at)),
  _ => startsAt.split('T').first,
};

/// Whether the line ends with who the event is about (see [eventLine]).
bool _appendsSubject(WorkspaceEvent event) {
  final namesMember = event.type == EventType.roleChange &&
      event.payload.containsKey('role_key');
  // #3132 — the bank-account notice is about the owner by design: it names
  // who changed it, and would read oddly "for" the owner it tells.
  if (namesMember ||
      event.type == EventType.paymentInstructionsChange ||
      event.type == EventType.settlementReview ||
      (event.type == EventType.memberJoin && event.joinedFrom == null) ||
      event.type == EventType.kioskDevice ||
      event.type == EventType.credentialChange ||
      event.type == EventType.paymentAttemptUnreadable ||
      event.type == EventType.stockCountOverdue ||
      event.type == EventType.stockLow ||
      event.type == EventType.einvoiceOutcomeUnknown ||
      event.type == EventType.billingPartyLinkRequested ||
      event.type == EventType.supplierPartyLink ||
      event.type == EventType.soleDecision ||
      event.type == EventType.memberRolesLeft || event.type == EventType.memberLeft ||
      event.type == EventType.memberAbsence || event.pauseDays != null || event.calledOffPause != null ||
      event.type == EventType.partyLinkRequested) {
    return false;
  }
  return !event.actorIsSubject || event.type == EventType.serviceCharge;
}

/// The line of a type the main switch does not name: #4136's notice that a
/// payment could not be checked, or one of the notices below.
String _otherLine(
  AppLocalizations l10n,
  WorkspaceEvent event,
  String actor,
  Map<String, String> names,
  MoneyFormat currency,
  String target,
) => switch (event.type) {
  // #4825 -- who asked for which whole place, never the bare type.
  EventType.spaceReservation when target.isNotEmpty => l10n.eventSpaceReservationRequested(actor, target),
  EventType.sessionLateCheckIn || EventType.sessionSubstitute || EventType.sessionRoomReservation || EventType.memberAbsence =>
    timetableRequestLine(l10n, event, actor, names),
  EventType.paymentAttemptUnreadable =>
    _paymentAttemptUnreadableLine(l10n, event, names, currency),
  EventType.einvoiceOutcomeUnknown => _einvoiceOutcomeUnknownLine(l10n, event),
  EventType.stockLow => stockLowLine(l10n, event, names),
  EventType.stockCountOverdue => _stockCountOverdueLine(l10n, event),
  EventType.billingPartyLinkRequested || EventType.whatsappLinkBroken || EventType.businessRest => _noticeLine(l10n, event),
  EventType.supplierPartyLink => _supplierPartyLine(l10n, event, actor),
  EventType.memberJoin => memberJoinLine(l10n, event, actor, names),
  EventType.memberRolesLeft => _memberRolesLeftLine(l10n, event, actor),
  EventType.soleDecision => soleDecisionLine(l10n, event, actor, currency),
  EventType.partyLinkRequested => linkAnswerLine(l10n, event) ?? _untilEnded(event, l10n.eventPartyLinkRequested, l10n.eventBillingPartyLinkEnded),
  EventType.sessionBooked => l10n.eventSessionBooked,
  EventType.sessionReminder => l10n.eventSessionReminder,
  EventType.sessionPlaceOffered => l10n.eventSessionPlaceOffered,
  EventType.sessionMoved => l10n.eventSessionMoved,
  EventType.sessionBookedLate => l10n.eventSessionBookedLate,
  EventType.sessionCancelledLate => l10n.eventSessionCancelledLate,
  EventType.sessionBelowMinimum => l10n.eventSessionBelowMinimum,
  EventType.sessionCalledOff => noticePaidBackOf(event)
      ? '${l10n.eventSessionCalledOff} · ${l10n.eventSessionPaidBack}'
      : l10n.eventSessionCalledOff,
  _ => _noticeOrFallbackLine(l10n, event, actor),
};

/// The line of a supplier linked to a member, or no longer linked.
String _supplierPartyLine(AppLocalizations l10n, WorkspaceEvent event, String actor) =>
    supplierPartyLinkedFromJson(event.payload)
    ? l10n.eventSupplierPartyLinked(actor)
    : l10n.eventSupplierPartyUnlinked(actor);

/// The line of a notice that ends: as it is while open, then with [ended]
/// after it once its payload says it ended.
String _untilEnded(WorkspaceEvent event, String line, String ended) =>
    event.payload['ended'] == null ? line : '$line · $ended';

/// #4325 — an e-invoice attempt that stopped half-way: unknown outcome, or
/// prepared and never sent; once the transmission moved on, says so.
String _einvoiceOutcomeUnknownLine(AppLocalizations l10n, WorkspaceEvent event) {
  final line = event.einvoicePreparedOnly
      ? l10n.eventEinvoiceStuckPrepared
      : l10n.eventEinvoiceOutcomeUncertain;
  return _untilEnded(event, line, l10n.eventEinvoiceNoticeEnded);
}

/// The notices that need no name of a person: a link asked of the business, a WhatsApp group whose link does not work, and the
/// business that was put to rest or goes on again.
String _noticeLine(AppLocalizations l10n, WorkspaceEvent event) => switch (event.type) {
      EventType.whatsappLinkBroken =>
        _untilEnded(event, l10n.eventWhatsappLinkBroken(event.whatsappGroupName), l10n.eventWhatsappLinkBrokenEnded),
      EventType.businessRest => event.businessWoken ? l10n.eventBusinessWoken : l10n.eventBusinessRested,
      _ => _billingPartyLinkLine(l10n, event),
    };

/// #4168 — a business that bills this one asks to confirm its customer is this
/// business; once the request is answered or withdrawn, says so. It names
/// nobody: who asks is read on the links screen, by an admin.
String _billingPartyLinkLine(AppLocalizations l10n, WorkspaceEvent event) {
  final line = l10n.eventBillingPartyLinkRequested;
  return linkAnswerLine(l10n, event) ?? _untilEnded(event, line, l10n.eventBillingPartyLinkEnded);
}

/// #4690 — who left, and each role that stays without them: a teacher with their future classes, a supplier.
String _memberRolesLeftLine(AppLocalizations l10n, WorkspaceEvent event, String actor) {
  final left = RolesLeft.fromJson(event.payload);
  final roles = [
    for (final t in left.teachers) l10n.eventRoleTeacher(t.name, t.future),
    if (left.suppliers > 0) l10n.eventRoleSupplier(left.suppliers),
  ];
  return l10n.eventMemberRolesLeft(actor, roles.join('; '));
}

/// #4295 — a cycle count task still open past its due day; once the task is
/// complete or cancelled, says so.
String _stockCountOverdueLine(AppLocalizations l10n, WorkspaceEvent event) {
  final line = l10n.eventStockCountOverdue('${event.payload['plan'] ?? ''}');
  return _untilEnded(event, line, l10n.eventStockCountOverdueEnded);
}

/// The lines of the notices that are not about a booking or money in motion:
/// the badge sign-in alert, and (#3132) the owners' notice that an assistant
/// changed the bank account, which names who and which fields, never the
/// account.
String _noticeOrFallbackLine(
  AppLocalizations l10n,
  WorkspaceEvent event,
  String actor,
) => switch (event.type) {
  EventType.memberLeft => l10n.eventMemberLeft(bookingsAheadOnLeaving(event.payload), actor),
  EventType.badgeSecurityAlert => l10n.eventBadgeSecurityAlert(
    (event.payload['failures'] as num?)?.toInt() ?? 0,
    (event.payload['window_minutes'] as num?)?.toInt() ?? 0,
  ),
  EventType.privacyIncident => l10n.eventPrivacyIncident(
    '${event.payload['kind'] ?? ''}',
    '${event.payload['note'] ?? ''}',
  ),
  EventType.invoiceIssued => l10n.eventInvoiceIssuedLine(
    '${event.payload['number'] ?? ''}',
  ),
  EventType.kioskDevice => event.kioskRevoked
      ? l10n.eventKioskDeviceRevoked(actor, '${event.payload['device_name'] ?? ''}')
      : l10n.eventKioskDeviceEnrolled(actor, '${event.payload['device_name'] ?? ''}'),
  EventType.settlementReview => l10n.eventSettlementReview(
    '${event.payload['settlement_id'] ?? ''}',
    '${event.payload['reason'] ?? ''}',
  ),
  EventType.credentialChange => credentialChangeLine(l10n, event, actor),
  EventType.paymentInstructionsChange => l10n.eventPaymentInstructionsChange(
    actor,
    [
      if (event.payload['fields'] case final List<Object?> fields)
        for (final f in fields)
          paymentInstructionsFieldLabel(l10n, '$f') ?? '$f',
    ].join(', '),
  ),
  _ => billTaxOrFallbackLine(l10n, event, actor),
};

/// The names the payment providers give themselves, in every language.
const _providerNames = {'stripe': 'Stripe', 'mollie': 'Mollie', 'paypal': 'PayPal'};

/// #4136 — which payment of which member (named in its payload, never its
/// subject) could not be checked at its provider, for how much and why; once
/// its attempt was read, paid or ended, says so.
String _paymentAttemptUnreadableLine(
  AppLocalizations l10n,
  WorkspaceEvent event,
  Map<String, String> names,
  MoneyFormat currency,
) {
  final member = eventPersonName(l10n, names, '${event.payload['member_id'] ?? ''}');
  final cents = (event.payload['amount_cents'] as num?)?.toInt();
  final amount = cents == null ? '' : currency.formatMinor(cents);
  final provider = '${event.payload['provider'] ?? ''}';
  final reason = switch (event.paymentAttemptProblem) {
    PaymentAttemptProblem.unreachable => l10n.paymentAttemptReasonUnreachable,
    PaymentAttemptProblem.refused => l10n.paymentAttemptReasonRefused,
    PaymentAttemptProblem.notConfigured => l10n.paymentAttemptReasonNotConfigured,
    PaymentAttemptProblem.unknownOrder => l10n.paymentAttemptReasonUnknownOrder,
    PaymentAttemptProblem.mismatch => l10n.paymentAttemptReasonMismatch,
    PaymentAttemptProblem.unexpectedAnswer => l10n.paymentAttemptReasonUnexpectedAnswer,
    PaymentAttemptProblem.recordFailed => l10n.paymentAttemptReasonRecordFailed,
    PaymentAttemptProblem.approvedNotCaptured => l10n.paymentAttemptReasonApprovedNotCaptured,
    PaymentAttemptProblem.unknown => '${event.payload['reason'] ?? ''}',
  };
  final line = l10n.eventPaymentAttemptUnreadable(
    '${event.payload['reference'] ?? ''}',
    member,
    amount,
    _providerNames[provider] ?? provider,
    reason,
  );
  return switch (event.paymentAttemptEnd) {
    PaymentAttemptEnd.read => '$line · ${l10n.eventPaymentAttemptNoticeRead}',
    PaymentAttemptEnd.settled => '$line · ${l10n.eventPaymentAttemptNoticeSettled}',
    PaymentAttemptEnd.ended => '$line · ${l10n.eventPaymentAttemptNoticeEnded}',
    PaymentAttemptEnd.open => line,
  };
}

/// #881 — what a payment_terms_change asks for: the clause text, or its workspace's default again; #4522 — a request for a
/// profile names the profile, or the business's default profile again.
String _paymentTermsAsked(AppLocalizations l10n, WorkspaceEvent event) {
  final asked = paymentTermsAskedFromJson(event.payload);
  if (asked.inherit) return asked.profile ? l10n.paymentTermProfileFollowDefault : l10n.paymentTermsInherit;
  return asked.profileLabel ?? asked.terms ?? '';
}

// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:meta/meta.dart' show visibleForTesting;

import '../../../l10n/app_localizations.dart';
import '../domain/notification_feed.dart';
import '../domain/workspace_event.dart';

/// The human name of an event type — the feed's, the calendar's, the
/// validation settings': one wording everywhere.
String eventTypeLabel(AppLocalizations l10n, EventType type) {
  final labels = <EventType, String>{
    EventType.badgeSecurityAlert: l10n.eventTypeBadgeSecurityAlert,
    EventType.privacyIncident: l10n.eventTypePrivacyIncident,
    EventType.settlementReview: l10n.eventTypeSettlementReview,
    EventType.kioskDevice: l10n.eventTypeKioskDevice,
    EventType.credentialChange: l10n.eventTypeCredentialChange,
    EventType.paymentAttemptUnreadable: l10n.eventTypePaymentAttemptUnreadable,
    EventType.stockCountOverdue: l10n.eventTypeStockCountOverdue,
    EventType.stockLow: l10n.eventTypeStockLow,
    EventType.einvoiceOutcomeUnknown: l10n.eventTypeEinvoiceOutcomeUnknown,
    EventType.whatsappLinkBroken: l10n.eventTypeWhatsappLinkBroken,
    EventType.businessRest: l10n.eventTypeBusinessRest,
    EventType.billingPartyLinkRequested:
        l10n.eventTypeBillingPartyLinkRequested,
    EventType.supplierPartyLink: l10n.eventTypeSupplierPartyLink,
    EventType.soleDecision: l10n.eventTypeSoleDecision,
    EventType.purchaseTaxQualified: l10n.eventTypePurchaseTaxQualified,
    EventType.purchaseHoldEnded: l10n.eventTypePurchaseHoldEnded,
    EventType.memberRolesLeft: l10n.eventTypeMemberRolesLeft,
    EventType.memberLeft: l10n.eventTypeMemberLeft,
    EventType.sessionBooked: l10n.eventTypeSessionBooked,
    EventType.sessionReminder: l10n.eventTypeSessionReminder,
    EventType.sessionPlaceOffered: l10n.eventTypeSessionPlaceOffered,
    EventType.sessionCalledOff: l10n.eventTypeSessionCalledOff,
    EventType.sessionMoved: l10n.eventTypeSessionMoved,
    EventType.sessionBookedLate: l10n.eventTypeSessionBookedLate,
    EventType.sessionCancelledLate: l10n.eventTypeSessionCancelledLate,
    EventType.sessionBelowMinimum: l10n.eventTypeSessionBelowMinimum,
    EventType.sessionPassEnding: l10n.eventTypeSessionPassEnding,
    EventType.sessionRequestAccepted: l10n.eventTypeSessionRequestAccepted,
    EventType.sessionRequestDeclined: l10n.eventTypeSessionRequestDeclined,
    EventType.sessionRoomReserved: l10n.eventSessionRoomReserved,
    EventType.sessionRoomMoved: l10n.eventSessionRoomMoved,
    EventType.sessionTeacherAccount: l10n.eventTypeSessionTeacherAccount,
    EventType.sessionJoinRequest: l10n.eventTypeSessionJoinRequest,
    EventType.partyLinkRequested: l10n.eventTypePartyLinkRequested,
    EventType.paymentInstructionsChange:
        l10n.eventTypePaymentInstructionsChange,
    EventType.reservation: l10n.eventTypeReservation,
    EventType.payment: l10n.eventTypePayment,
    EventType.expense: l10n.eventTypeExpense,
    EventType.adjustment: l10n.eventTypeAdjustment,
    EventType.serviceCharge: l10n.eventTypeServiceCharge,
    EventType.quota: l10n.eventTypeQuota,
    EventType.roleChange: l10n.eventTypeRoleChange,
    EventType.memberJoin: l10n.eventTypeMemberJoin,
    EventType.spaceReservation: l10n.eventTypeSpaceReservation,
    EventType.invoicePayment: l10n.eventTypeInvoicePayment,
    EventType.invoicePaymentReversed: l10n.eventTypeInvoicePaymentReversed,
    EventType.reservationDelete: l10n.eventTypeReservationDelete,
    EventType.usageCorrection: l10n.eventTypeUsageCorrection,
    EventType.usageRecordDelete: l10n.eventTypeUsageRecordDelete,
    EventType.paymentTermsChange: l10n.eventTypePaymentTermsChange,
    EventType.invoiceIssue: l10n.eventTypeInvoiceIssue,
    EventType.invoiceVoid: l10n.eventTypeInvoiceVoid,
    EventType.refund: l10n.eventTypeRefund,
    EventType.memberStatusChange: l10n.eventTypeMemberStatusChange,
    EventType.subscriptionChange: l10n.eventTypeSubscriptionChange,
    EventType.matrixChange: l10n.eventTypeMatrixChange,
    EventType.invoiceWriteoff: l10n.eventTypeInvoiceWriteoff,
    EventType.invoiceReminder: l10n.eventTypeInvoiceReminder,
    EventType.invoiceIssued: l10n.invoiceCreate,
    EventType.priceNegotiation: l10n.eventTypePriceNegotiation,
    EventType.expenseSchedule: l10n.eventTypeExpenseSchedule,
    EventType.expenseRepartition: l10n.eventTypeExpenseRepartition,
  };
  return labels[type] ?? _specialLabel(l10n, type);
}

/// The types whose name is not a plain table entry: the one this build does
/// not know, the lease change (#2569) and the rent difference (#2575).
String _specialLabel(AppLocalizations l10n, EventType type) => switch (type) {
  EventType.leaseChange => l10n.eventTypeLeaseChange,
  EventType.commitmentVariance => l10n.eventTypeCommitmentVariance,
  EventType.sessionLateCheckIn => l10n.eventTypeSessionLateCheckIn,
  EventType.sessionSubstitute => l10n.eventTypeSessionSubstitute,
  EventType.memberAbsence => l10n.eventTypeMemberAbsence,
  EventType.projectTime => l10n.eventTypeProjectTime,
  EventType.sessionRoomReservation => l10n.eventTypeSessionRoomReservation,
  _ => l10n.eventTypeUnknown,
};

/// The name of one notification category (#581/#598).
///
/// The filter chips and the grouped feed's headers say the same
/// words, so they read it from one place. Moved out of the Alerts
/// screen (#1184) — it is a label, and this is where labels live.
String notificationCategoryLabel(
  AppLocalizations l10n,
  NotificationCategory category,
) {
  return switch (category) {
    NotificationCategory.messages =>
      l10n.messagesTitle,
    NotificationCategory.reservations =>
      l10n.eventTypeReservation,
    NotificationCategory.checkIns =>
      l10n.notifCategoryCheckIns,
    NotificationCategory.money => l10n.notifCategoryMoney,
    NotificationCategory.members =>
      l10n.notifCategoryMembers,
  };
}

/// The line of an event type that has no sentence of its own: the type and
/// the verb, both in words.
String eventFallbackLine(AppLocalizations l10n, WorkspaceEvent event) =>
    '${eventTypeLabel(l10n, event.type)} · '
    '${eventActionLabel(l10n, event.action)}';

/// The verb of an event line in the reader's language (#3067): a row never
/// shows the wire word ("created") inside a translated sentence.
@visibleForTesting
String eventActionLabel(AppLocalizations l10n, EventAction action) =>
    switch (action) {
      EventAction.created => l10n.eventActionCreated,
      EventAction.modified => l10n.eventActionModified,
      EventAction.cancelled => l10n.eventActionCancelled,
      EventAction.submitted => l10n.eventActionSubmitted,
      EventAction.approved => l10n.eventActionApproved,
      EventAction.rejected => l10n.eventActionRejected,
      EventAction.unknown => l10n.eventActionUnknown,
    };

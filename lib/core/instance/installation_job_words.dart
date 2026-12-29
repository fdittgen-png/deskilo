// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The jobs of the installation in words: what each does for a business, the kinds of records one can be stuck at, and why.
// The page Diagnostics and the panel of the installation's check use the same words. A name, a kind or a reason this app
// does not know, from a newer server, stands as the server says it.
import '../../l10n/app_localizations.dart';

/// What the job [name] does, by the name it has in the scheduler without deskilo-.
String installationJobTitle(AppLocalizations l10n, String name) => switch (name) {
  'payment-reminders' => l10n.instanceJobNamePaymentReminders,
  'expense-schedules' => l10n.instanceJobNameExpenseSchedules,
  'billing-invoices' => l10n.instanceJobNameBillingInvoices,
  'field-answer-holds' => l10n.instanceJobNameFieldAnswerHolds,
  'reminder-reconcile' => l10n.instanceJobNameReminderReconcile,
  'identity-status-drain' => l10n.instanceJobNameIdentityStatusDrain,
  'membership-fact-tick' => l10n.instanceJobNameMembershipFactTick,
  'federation-retention' => l10n.instanceJobNameFederationRetention,
  'membership-snapshot-tick' => l10n.instanceJobNameMembershipSnapshotTick,
  'settlement-poll' => l10n.instanceJobNameSettlementPoll,
  'member-terms' => l10n.instanceJobNameMemberTerms,
  'payment-reconcile' => l10n.instanceJobNamePaymentReconcile,
  'invoice-originals-sweep' => l10n.instanceJobNameInvoiceOriginalsSweep,
  'einvoice-sweep' => l10n.instanceJobNameEinvoiceSweep,
  'stock-cycle-counts' => l10n.instanceJobNameStockCycleCounts,
  'identity-status-reissue' => l10n.instanceJobNameIdentityStatusReissue,
  'counter-journal-sign' => l10n.instanceJobNameCounterJournalSign,
  'sessions-ahead' => l10n.instanceJobNameSessionsAhead,
  'session-offers' => l10n.instanceJobNameSessionOffers,
  'session-attendance' => l10n.instanceJobNameSessionAttendance,
  'session-notices' => l10n.instanceJobNameSessionNotices,
  'session-deposit-holds' => l10n.instanceJobNameSessionDepositHolds,
  'class-purchase-holds' => l10n.instanceJobNameClassPurchaseHolds,
  'session-join-requests' => l10n.instanceJobNameSessionJoinRequests,
  'session-room-hire' => l10n.instanceJobNameSessionRoomHire,
  'trace-timings-retention' => l10n.instanceJobNameTraceTimingsRetention,
  'einvoice-receive' => l10n.instanceJobNameEinvoiceReceive,
  'take-on-values' => l10n.instanceJobNameTakeOnValues,
  'whatsapp-group-marks' => l10n.instanceJobNameWhatsappGroupMarks,
  'business-outbox' => l10n.instanceJobNameBusinessOutbox,
  'remote-link-secrets' => l10n.instanceJobNameRemoteLinkSecrets,
  _ => name,
};

/// The kind of a record a job could not do.
String stuckRecordKind(AppLocalizations l10n, String kind) => switch (kind) {
  'business' => l10n.instanceJobKindBusiness,
  'invoice' => l10n.instanceJobKindInvoice,
  'booking' => l10n.instanceJobKindBooking,
  'session' => l10n.instanceJobKindSession,
  'count_plan' => l10n.instanceJobKindCountPlan,
  'deposit' => l10n.instanceJobKindDeposit,
  'identity_status' => l10n.instanceJobKindIdentityStatus,
  'join_request' => l10n.instanceJobKindJoinRequest,
  'membership' => l10n.instanceJobKindMembership,
  'membership_fact' => l10n.instanceJobKindMembershipFact,
  'membership_snapshot' => l10n.instanceJobKindMembershipSnapshot,
  'notice' => l10n.instanceJobKindNotice,
  'notice_delivery' => l10n.instanceJobKindNoticeDelivery,
  'person' => l10n.instanceJobKindPerson,
  'place_purchase' => l10n.instanceJobKindPlacePurchase,
  'reminder_attempt' => l10n.instanceJobKindReminderAttempt,
  'step' => l10n.instanceJobKindStep,
  'transmission' => l10n.instanceJobKindTransmission,
  'file' => l10n.instanceJobKindFile,
  _ => kind,
};

/// Why a record is stuck or a run failed as a whole, as a sentence.
String jobReasonText(AppLocalizations l10n, String reason) => switch (reason) {
  'refused' => l10n.instanceJobReasonRefused,
  'broken_rule' => l10n.instanceJobReasonBrokenRule,
  'bad_value' => l10n.instanceJobReasonBadValue,
  'not_allowed' => l10n.instanceJobReasonNotAllowed,
  'remove_failed' => l10n.instanceJobReasonRemoveFailed,
  'not_removed' => l10n.instanceJobReasonNotRemoved,
  'server_restarted' => l10n.instanceJobReasonServerRestarted,
  'not_started' => l10n.instanceJobReasonNotStarted,
  'cut_off' => l10n.instanceJobReasonCutOff,
  'met_another_run' => l10n.instanceJobReasonMetAnotherRun,
  _ => l10n.instanceJobReasonOther,
};

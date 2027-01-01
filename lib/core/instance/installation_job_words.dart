// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The jobs of the installation in words: what each does for a business, the kinds of records one can be stuck at, and why.
// The page Diagnostics and the panel of the installation's check use the same words. A name, a kind or a reason this app
// does not know, from a newer server, stands as the server says it.
import '../../l10n/app_localizations.dart';

/// What the job [name] does, by the name it has in the scheduler without deskilo-.
String installationJobTitle(AppLocalizations l10n, String name) => _titles[name]?.call(l10n) ?? name;

/// The kind of a record a job could not do.
String stuckRecordKind(AppLocalizations l10n, String kind) => _kinds[kind]?.call(l10n) ?? kind;

/// Why a record is stuck or a run failed as a whole, as a sentence; the log has what no word of these says.
String jobReasonText(AppLocalizations l10n, String reason) => (_reasons[reason] ?? (l10n) => l10n.instanceJobReasonOther)(l10n);

/// What each job does.
final _titles = <String, String Function(AppLocalizations)>{
  'payment-reminders': (l10n) => l10n.instanceJobNamePaymentReminders,
  'expense-schedules': (l10n) => l10n.instanceJobNameExpenseSchedules,
  'billing-invoices': (l10n) => l10n.instanceJobNameBillingInvoices,
  'field-answer-holds': (l10n) => l10n.instanceJobNameFieldAnswerHolds,
  'reminder-reconcile': (l10n) => l10n.instanceJobNameReminderReconcile,
  'identity-status-drain': (l10n) => l10n.instanceJobNameIdentityStatusDrain,
  'membership-fact-tick': (l10n) => l10n.instanceJobNameMembershipFactTick,
  'federation-retention': (l10n) => l10n.instanceJobNameFederationRetention,
  'membership-snapshot-tick': (l10n) => l10n.instanceJobNameMembershipSnapshotTick,
  'settlement-poll': (l10n) => l10n.instanceJobNameSettlementPoll,
  'member-terms': (l10n) => l10n.instanceJobNameMemberTerms,
  'payment-reconcile': (l10n) => l10n.instanceJobNamePaymentReconcile,
  'invoice-originals-sweep': (l10n) => l10n.instanceJobNameInvoiceOriginalsSweep,
  'einvoice-sweep': (l10n) => l10n.instanceJobNameEinvoiceSweep,
  'stock-cycle-counts': (l10n) => l10n.instanceJobNameStockCycleCounts,
  'identity-status-reissue': (l10n) => l10n.instanceJobNameIdentityStatusReissue,
  'counter-journal-sign': (l10n) => l10n.instanceJobNameCounterJournalSign,
  'sessions-ahead': (l10n) => l10n.instanceJobNameSessionsAhead,
  'session-offers': (l10n) => l10n.instanceJobNameSessionOffers,
  'session-attendance': (l10n) => l10n.instanceJobNameSessionAttendance,
  'session-notices': (l10n) => l10n.instanceJobNameSessionNotices,
  'session-deposit-holds': (l10n) => l10n.instanceJobNameSessionDepositHolds,
  'class-purchase-holds': (l10n) => l10n.instanceJobNameClassPurchaseHolds,
  'session-join-requests': (l10n) => l10n.instanceJobNameSessionJoinRequests,
  'session-room-hire': (l10n) => l10n.instanceJobNameSessionRoomHire,
  'trace-timings-retention': (l10n) => l10n.instanceJobNameTraceTimingsRetention,
  'einvoice-receive': (l10n) => l10n.instanceJobNameEinvoiceReceive,
  'move-before': (l10n) => l10n.instanceJobNameMoveBefore,
  'clock-days': (l10n) => l10n.instanceJobNameClockDays,
  'old-records': (l10n) => l10n.instanceJobNameOldRecords,
  'take-on-values': (l10n) => l10n.instanceJobNameTakeOnValues,
  'whatsapp-group-marks': (l10n) => l10n.instanceJobNameWhatsappGroupMarks,
  'business-outbox': (l10n) => l10n.instanceJobNameBusinessOutbox,
  'remote-link-secrets': (l10n) => l10n.instanceJobNameRemoteLinkSecrets,
};

/// The kinds of records, by the word the job keeps with the id.
final _kinds = <String, String Function(AppLocalizations)>{
  'business': (l10n) => l10n.instanceJobKindBusiness,
  'invoice': (l10n) => l10n.instanceJobKindInvoice,
  'booking': (l10n) => l10n.instanceJobKindBooking,
  'session': (l10n) => l10n.instanceJobKindSession,
  'count_plan': (l10n) => l10n.instanceJobKindCountPlan,
  'deposit': (l10n) => l10n.instanceJobKindDeposit,
  'identity_status': (l10n) => l10n.instanceJobKindIdentityStatus,
  'join_request': (l10n) => l10n.instanceJobKindJoinRequest,
  'membership': (l10n) => l10n.instanceJobKindMembership,
  'membership_fact': (l10n) => l10n.instanceJobKindMembershipFact,
  'membership_snapshot': (l10n) => l10n.instanceJobKindMembershipSnapshot,
  'notice': (l10n) => l10n.instanceJobKindNotice,
  'notice_delivery': (l10n) => l10n.instanceJobKindNoticeDelivery,
  'pass': (l10n) => l10n.instanceJobKindPass,
  'person': (l10n) => l10n.instanceJobKindPerson,
  'place_purchase': (l10n) => l10n.instanceJobKindPlacePurchase,
  'reminder_attempt': (l10n) => l10n.instanceJobKindReminderAttempt,
  'step': (l10n) => l10n.instanceJobKindStep,
  'transmission': (l10n) => l10n.instanceJobKindTransmission,
  'file': (l10n) => l10n.instanceJobKindFile,
  'stripe_messages': (l10n) => l10n.instanceJobKindPaymentMessages('Stripe'),
  'mollie_messages': (l10n) => l10n.instanceJobKindPaymentMessages('Mollie'),
  'wero_messages': (l10n) => l10n.instanceJobKindPaymentMessages('Wero'),
  'paypal_messages': (l10n) => l10n.instanceJobKindPaymentMessages('PayPal'),
};

/// The reasons, by the word of the server.
final _reasons = <String, String Function(AppLocalizations)>{
  'refused': (l10n) => l10n.instanceJobReasonRefused,
  'broken_rule': (l10n) => l10n.instanceJobReasonBrokenRule,
  'bad_value': (l10n) => l10n.instanceJobReasonBadValue,
  'not_allowed': (l10n) => l10n.instanceJobReasonNotAllowed,
  'remove_failed': (l10n) => l10n.instanceJobReasonRemoveFailed,
  'not_removed': (l10n) => l10n.instanceJobReasonNotRemoved,
  'server_restarted': (l10n) => l10n.instanceJobReasonServerRestarted,
  'not_started': (l10n) => l10n.instanceJobReasonNotStarted,
  'cut_off': (l10n) => l10n.instanceJobReasonCutOff,
  'met_another_run': (l10n) => l10n.instanceJobReasonMetAnotherRun,
  'payment_access_missing': (l10n) => l10n.instanceJobReasonPaymentAccessMissing,
};

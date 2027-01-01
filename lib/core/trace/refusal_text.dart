// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:convert';

import 'package:meta/meta.dart';

import '../../l10n/app_localizations.dart';
import '../codes/dk_code.dart';
import '../codes/pg_code.dart';
import '../data/app_failure_from.dart';
import '../data/server_error.dart';
import '../failure/app_failure.dart';
import '../looking_around/look_refusals.dart';
import 'business_rest_refusals.dart';
import 'chosen_date_refusals.dart';
import 'feature_refusals.dart';
import 'named_component.dart';
import 'other_server_refusals.dart';
import 'refusal_action.dart';
import 'role_refusals.dart';
import 'sample_data_refusals.dart';
import 'settled_status_refusals.dart';
import 'shown_business_refusals.dart';

/// #1305 S2 — the refusals every surface can meet, whatever it was doing.
///
/// `runGuarded` used to show its caller's `errorText` for any failure —
/// 180 call sites passing "Something went wrong. Please try again." A
/// member refused for lack of a permission read that as a fault to retry,
/// and retried. These four families are not faults and not domain
/// specific: the server said *who may*, *who you are*, *it already
/// happened*, or *the thing moved*. Each gets its own sentence, once, at
/// the single point every guarded action passes through.
///
/// Booking refusals keep their own mapper (`bookingErrorText`), which
/// knows the booking vocabulary; this one knows only what any screen can
/// hit. Substrings are pinned against the migrations by
/// `test/core/trace/refusal_text_test.dart` — a server message that stops
/// being raised fails there, not silently in front of a member.
enum KnownRefusal {
  permission,
  session,
  alreadyDecided,
  changedMeanwhile,

  /// #2332 (0399, DK423) — the currency or country of a space that has
  /// already issued a document or recorded money.
  moneyLocaleLocked,

  /// #2356 (DKV01) — a new percent on a VAT rate already on issued
  /// invoices: the change is a new version from a date.
  vatRateVersioned,

  /// #2571 (DKE01) — a destructive step over records still under retention:
  /// the server deleted nothing.
  retentionKept,

  /// Two records of a person or company are not joined, or not separated again: the code and its details say why.
  recordsJoin,

  /// #3278 (0666) — the workspace handles data requests itself: the member's
  /// own export and erasure are off and a rights request is filed instead.
  privacySelfServiceOff,

  /// #3811 — DKR01: this installation is a personal home and hosts no
  /// workspace.
  personalHomeHostsNoWorkspace,

  /// DKI11: nothing is to be paid back on this credit note; it only lowers what its invoice still owes, or was paid back.
  creditNoteNothingToRefund,

  /// DKI12: the credit was left by a payment that still waits for its approval; it pays nothing until then.
  creditAwaitsApproval,

  /// DKI13: a payment is not rejected while the credit it left already pays an invoice; the details name that invoice.
  creditAlreadyUsed,

  /// DKI15: another business on this installation is connected with the same e-invoicing account; the server does not say
  /// which one.
  einvoiceAccountTaken,

  /// DKQ18: no deposit invoice on a quote is known for the country of the business.
  quoteDepositCountry,

  /// DKQ23: a deposit asked on the order is unpaid, so its money is recorded on that invoice; the details name it.
  orderDepositUnpaid,

  /// #5287 (1218) -- DKR04: a new workspace in a currency already withdrawn on its own day; nothing was created.
  currencyWithdrawn,

  /// DKR05: the server takes no new business, because it holds as many as it takes or its operator closed it; the details say
  /// which. Nothing was created.
  serverTakesNoBusiness,

  /// DKR06 to DKR23: a connection or an order with a business on another server is refused, here or there; the code says why.
  otherServer,

  /// #3636 — DKO12: the calendar was asked for more days than it shows at once.
  calendarRange,

  /// #4184 (0893) -- DKL01: an operation of the counter that the country, under the case the owner declared,
  /// does not support (nothing was numbered, nothing handed over).
  counterUnsupported,

  /// #4185 (0894) -- DKL02: something a receipt needs is missing or not acceptable; DKL04: not an open draft, or
  /// already issued for its source; DKL05: the business names a customer on every sale; DKL06: the tenders do not
  /// settle the sale, or one is not taken here; DKL08: a correction beyond what the original has left; DKL10: the
  /// receipt changed meanwhile.
  counterEssentials,
  counterNotOpen,
  counterCustomerNeeded,
  counterTenders,
  counterCorrectionBeyond,
  counterChanged,

  /// #4931 -- DKL03: what was recorded is kept as it is (a German sale the TSE signed or is finishing).
  counterKept,

  /// #4185 (0894, 0895) -- DKL07: goods cannot be sold or taken back here (the goods ledger is off, or there is no place to
  /// take them from or put them back); DKL11: a card authorization is open, unknown or already settled.
  counterGoods,
  counterTenderState,

  /// #4367 (0907, 0909) -- DKL12: the till or its session is not in the state the act needs; DKL13: a cash entry or a count
  /// that is not accepted; DKL14: the day cannot be closed; DKL15: a till is not opened on a day already closed.
  counterTill,
  counterCashEntry,
  counterDayClose,
  counterDayOpen,

  /// #4373 (0937) -- DKL16: a request id or a sequence number of an offline sale already holds another sale.
  counterOfflineConflict,

  /// #4970 (1169) -- DKL18..DKL22: an invoice paid at the till has nothing due, less due than the amount, is of another
  /// business, is cancelled or settled by another, or is in another currency.
  counterInvoiceNothingDue,
  counterInvoiceAboveDue,
  counterInvoiceOther,
  counterInvoiceClosed,
  counterInvoiceCurrency,

  /// #5031 (1174) -- DKL23: a payment of an invoice taken at the till cannot be reversed there (not a payment, already
  /// reversed, awaiting its validation, later payments first, or inside a closed period of the books).
  counterPaymentNotReversible,

  /// a refund, a payment taken back or a cash difference at the till waits for a second person and their PIN
  counterSecondPerson,

  /// #4008 (0782) — DKM01: a member who left comes back as a new member,
  /// never by changing their old row (for instance to paused).
  memberReturnsAsNew,

  /// DKM02: whoever waits to be let in is let in by the join decision, not by a change of their status.
  memberWaitsForJoinDecision,

  /// #4498 (0986) -- DKW01: a choice an answer holds is retired, never removed or renamed.
  choiceInUse,

  /// #4456 -- DKG31: a request id sent again by someone other than the person who sent it first; nothing happened.
  requestOfAnother,

  /// DKU25: a further VAT number of a customer that names no country, or the country of the first number.
  vatNumberCountry,

  /// The business is at rest: nobody writes to it until the operator of the server lets it go on.
  businessAtRest,
}

/// Substrings of server refusals that mean "you may not".
@visibleForTesting
const List<String> permissionRefusalSubstrings = [
  // #3821 — every business permission refusal carries DKN01 since 0745 and
  // is read by its code; what is left is Postgres's own words.
  'violates row-level security policy',
];

/// Substrings that mean the session is gone.
@visibleForTesting
const List<String> sessionRefusalSubstrings = [
  'not authenticated',
  'jwt expired',
];

/// #3278 — the refusal of a member's own export or erasure when the workspace
/// turned direct access off (it carries errcode 42501, so it is read first).
@visibleForTesting
const List<String> privacySelfServiceOffSubstrings = [
  'privacy_self_service_off',
];



/// #3811 — the invoicing codes of 0740 and the installation's DKR01 (0559):
/// read by their code, never their sentence.
const Map<String, KnownRefusal> _codedRefusals = {
  DkCode.dki03: KnownRefusal.changedMeanwhile,
  DkCode.dki04: KnownRefusal.changedMeanwhile,
  DkCode.dki05: KnownRefusal.changedMeanwhile,
  DkCode.dki06: KnownRefusal.changedMeanwhile,
  DkCode.dki11: KnownRefusal.creditNoteNothingToRefund,
  DkCode.dki12: KnownRefusal.creditAwaitsApproval,
  DkCode.dki13: KnownRefusal.creditAlreadyUsed,
  DkCode.dki15: KnownRefusal.einvoiceAccountTaken,
  DkCode.dkq18: KnownRefusal.quoteDepositCountry,
  DkCode.dkq23: KnownRefusal.orderDepositUnpaid,
  // #4674 (1087) — a request id that holds another request: the action changed since it was first sent.
  DkCode.dkg30: KnownRefusal.changedMeanwhile,
  // #4674 (1087) — what was read changed since (0241's conflict, raised now by the billing rules too).
  DkCode.dk409: KnownRefusal.changedMeanwhile,
  // #3704 -- DKS02: a setup choice the server does not know (a preset or level of another catalogue): the
  // assistant's setup levels and the number of businesses of a server raise it; an app that met it reads that the choices changed meanwhile
  DkCode.dks02: KnownRefusal.changedMeanwhile,
  DkCode.dkd01: KnownRefusal.alreadyDecided,
  DkCode.dkr01: KnownRefusal.personalHomeHostsNoWorkspace,
  // #5287 -- a new workspace in a withdrawn currency (1218).
  DkCode.dkr04: KnownRefusal.currencyWithdrawn,
  DkCode.dkr05: KnownRefusal.serverTakesNoBusiness,
  DkCode.dkr06: KnownRefusal.otherServer,
  DkCode.dkr07: KnownRefusal.otherServer,
  DkCode.dkr08: KnownRefusal.otherServer,
  DkCode.dkr09: KnownRefusal.otherServer,
  DkCode.dkr10: KnownRefusal.otherServer,
  DkCode.dkr11: KnownRefusal.otherServer,
  DkCode.dkr12: KnownRefusal.otherServer,
  DkCode.dkr13: KnownRefusal.otherServer,
  DkCode.dkr14: KnownRefusal.otherServer,
  DkCode.dkr15: KnownRefusal.otherServer,
  DkCode.dkr16: KnownRefusal.otherServer,
  DkCode.dkr17: KnownRefusal.otherServer,
  DkCode.dkr18: KnownRefusal.otherServer,
  DkCode.dkr19: KnownRefusal.otherServer,
  DkCode.dkr20: KnownRefusal.otherServer,
  DkCode.dkr21: KnownRefusal.otherServer,
  DkCode.dkr22: KnownRefusal.otherServer,
  DkCode.dkr23: KnownRefusal.otherServer,
  // a write to a business at rest, and one of a view older than its rest or its waking
  DkCode.dkr24: KnownRefusal.businessAtRest,
  DkCode.dkr25: KnownRefusal.changedMeanwhile,
  // #3636 — the calendar's range (DKO12), and a member of another business (DKO13): this person may not read it.
  DkCode.dko12: KnownRefusal.calendarRange,
  DkCode.dko13: KnownRefusal.permission,
  // #3821 — a business refusal: this person may not do this (0745).
  DkCode.dkn01: KnownRefusal.permission,
  DkCode.dkl01: KnownRefusal.counterUnsupported,
  DkCode.dkl02: KnownRefusal.counterEssentials,
  DkCode.dkl04: KnownRefusal.counterNotOpen,
  DkCode.dkl05: KnownRefusal.counterCustomerNeeded,
  DkCode.dkl06: KnownRefusal.counterTenders,
  DkCode.dkl08: KnownRefusal.counterCorrectionBeyond,
  DkCode.dkl07: KnownRefusal.counterGoods,
  DkCode.dkl10: KnownRefusal.counterChanged,
  // #4931 -- kept as recorded: a sale the TSE signed or is finishing, a finalized receipt (0893, 0977)
  DkCode.dkl03: KnownRefusal.counterKept,
  DkCode.dkl11: KnownRefusal.counterTenderState,
  DkCode.dkl12: KnownRefusal.counterTill,
  DkCode.dkl13: KnownRefusal.counterCashEntry,
  DkCode.dkl14: KnownRefusal.counterDayClose,
  DkCode.dkl15: KnownRefusal.counterDayOpen,
  DkCode.dkl16: KnownRefusal.counterOfflineConflict,
  DkCode.dkl18: KnownRefusal.counterInvoiceNothingDue,
  DkCode.dkl19: KnownRefusal.counterInvoiceAboveDue,
  DkCode.dkl20: KnownRefusal.counterInvoiceOther,
  DkCode.dkl21: KnownRefusal.counterInvoiceClosed,
  DkCode.dkl22: KnownRefusal.counterInvoiceCurrency,
  DkCode.dkl23: KnownRefusal.counterPaymentNotReversible,
  DkCode.dkl24: KnownRefusal.counterSecondPerson,
  // #4008 — a member who left (0782).
  DkCode.dkm01: KnownRefusal.memberReturnsAsNew,
  DkCode.dkm02: KnownRefusal.memberWaitsForJoinDecision,
  // #4498 — a choice that has been made (0986).
  DkCode.dkw01: KnownRefusal.choiceInUse,
  // #4456 — a request id answers only the person who sent it.
  DkCode.dkg31: KnownRefusal.requestOfAnother,
  DkCode.dku25: KnownRefusal.vatNumberCountry,
};

/// #3811 — the server's refusal code and its DETAIL, for a screen that reads
/// a code of its own (presentation never imports `data/`).
({String? code, String? details}) refusalCodeOf(Object error) =>
    (code: serverErrorCode(error), details: serverErrorDetails(error));

/// Whether the server ANSWERED with [error] (a refusal, even one with no sentence of its own), as against no answer
/// at all (a timeout, a lost connection, a database that went away): what an act that may have been made needs to know.
/// A server that stopped and undid everything did answer: the act was not made.
bool serverAnswered(Object error) => switch (error) {
  // told already: only what was undone is an answer
  TransportFailure(:final nothingDone) => nothingDone,
  _ => !PgCode.connectionBroke(serverErrorCode(error)) &&
      (serverErrorCode(error) != null || serverErrorMessage(error) != null),
};

/// #4456 -- whether [error] says the request id already holds a request this call cannot see the answer of: sent first
/// by someone else (DKG31), or with other values (DKG30). The first request may have acted, so an act that may have been
/// made stays unconfirmed rather than taken as refused.
bool requestHeldElsewhere(Object error) {
  final code = serverErrorCode(error);
  return code == DkCode.dkg31 || code == DkCode.dkg30;
}

/// Which family [error] belongs to, or null when it is none of them.
KnownRefusal? knownRefusalOf(Object error) {
  // #3278 — a 42501 that carries its own words: read before the generic one.
  final said = serverErrorMessage(error)?.toLowerCase();
  if (said != null &&
      privacySelfServiceOffSubstrings.any(said.contains)) {
    return KnownRefusal.privacySelfServiceOff;
  }
  // 42501 is Postgres's own insufficient_privilege — an RLS refusal or a
  // revoked grant, which never carries one of our sentences.
  if (serverErrorCode(error) == PgCode.insufficientPrivilege) return KnownRefusal.permission;
  if (serverErrorCode(error) == DkCode.dk423) return KnownRefusal.moneyLocaleLocked;
  if (serverErrorCode(error) == DkCode.dkv01) return KnownRefusal.vatRateVersioned;
  if (serverErrorCode(error) == DkCode.dke01) return KnownRefusal.retentionKept;
  if (const {DkCode.dku22, DkCode.dku23, DkCode.dku24}.contains(serverErrorCode(error))) return KnownRefusal.recordsJoin;
  final coded = _codedRefusals[serverErrorCode(error)];
  if (coded != null) return coded;
  final message = serverErrorMessage(error)?.toLowerCase();
  if (message == null) return null;
  if (isAuthError(error) &&
      (message.contains('expired') || message.contains('refresh token'))) {
    return KnownRefusal.session;
  }
  bool any(List<String> needles) => needles.any(message.contains);
  if (any(sessionRefusalSubstrings)) return KnownRefusal.session;
  if (any(permissionRefusalSubstrings)) return KnownRefusal.permission;
  return null;
}

/// The sentence of the topic whose own file knows [error]: each topic has codes that no other one has.
String? _topicText(AppLocalizations l10n, Object error) =>
    componentRefusalText(l10n, error) ??
    otherServerRefusalText(l10n, error) ??
    businessRestRefusalText(l10n, error) ??
    lookRefusalText(l10n, error) ??
    shownBusinessRefusalText(l10n, error) ??
    settledStatusRefusalText(l10n, error) ??
    chosenDateRefusalText(l10n, error) ??
    sampleDataRefusalText(l10n, error) ??
    roleRefusalText(l10n, error);

/// The sentence for [error] when it is a known refusal, or a server that was
/// too slow and undid everything, else null — the caller keeps its own text
/// for everything else.
///
/// While the app is filmed ([filming]) a refusal that names people names them as the pages do.
String? knownRefusalText(AppLocalizations l10n, Object error, {bool filming = false}) =>
    _tooSlowText(l10n, error) ??
    _topicText(l10n, error) ??
    _featureText(l10n, error, filming: filming) ??
    switch (knownRefusalOf(error)) {
      KnownRefusal.permission => l10n.refusalPermission,
      KnownRefusal.session => l10n.refusalSession,
      KnownRefusal.alreadyDecided => l10n.refusalAlreadyDecided,
      KnownRefusal.changedMeanwhile => l10n.refusalChangedMeanwhile,
      KnownRefusal.moneyLocaleLocked =>
        l10n.refusalMoneyLocaleLocked,
      KnownRefusal.vatRateVersioned =>
        l10n.refusalVatRateVersioned,
      KnownRefusal.retentionKept =>
        l10n.retentionResetRefused(l10n.retentionKeptReview),
      KnownRefusal.privacySelfServiceOff => l10n.privacySelfServiceOff,
      KnownRefusal.creditNoteNothingToRefund => l10n.refusalNothingToRefund,
      KnownRefusal.creditAwaitsApproval => l10n.refusalCreditAwaitsApproval,
      KnownRefusal.einvoiceAccountTaken => l10n.refusalEinvoiceAccountTaken,
      KnownRefusal.businessAtRest => l10n.refusalBusinessAtRest,
      final KnownRefusal other =>
        _detailedRefusalText(l10n, other, error) ??
            _newBusinessRefusalText(l10n, other) ??
            _depositRefusalText(l10n, other) ??
            _counterRefusalText(l10n, other),
      null => null,
    };

/// The sentence of a refusal whose words depend on the detail the server gives with it in [error], or null for any other.
String? _detailedRefusalText(AppLocalizations l10n, KnownRefusal refusal, Object error) => switch (refusal) {
      KnownRefusal.recordsJoin => _recordsJoinText(l10n, error),
      KnownRefusal.vatNumberCountry => _vatNumberText(l10n, error),
      // Without the number there is nothing to undo by name: the caller keeps its own words.
      KnownRefusal.creditAlreadyUsed => switch (_invoiceNumberIn(error)) {
        final number? => l10n.refusalCreditAlreadyUsed(number),
        null => null,
      },
      _ => null,
    };

/// Why a business is not created, or null for any other refusal.
String? _newBusinessRefusalText(AppLocalizations l10n, KnownRefusal refusal) => switch (refusal) {
      KnownRefusal.personalHomeHostsNoWorkspace => l10n.refusalPersonalHomeHostsNoWorkspace,
      KnownRefusal.currencyWithdrawn => l10n.refusalCurrencyWithdrawn,
      KnownRefusal.serverTakesNoBusiness => l10n.refusalServerTakesNoBusiness,
      _ => null,
    };

/// The sentence of a refused deposit invoice on a quote or an order, or null for any other refusal.
String? _depositRefusalText(AppLocalizations l10n, KnownRefusal refusal) => switch (refusal) {
      KnownRefusal.quoteDepositCountry => l10n.refusalQuoteDepositCountry,
      KnownRefusal.orderDepositUnpaid => l10n.refusalOrderDepositUnpaid,
      _ => null,
    };

/// The sentence of a server that was too slow, or null. Failed reads are worded
/// by [knownRefusalText] too, so a database that went away is not said here:
/// nothing was being saved whose outcome could be unknown, except where the
/// failure itself says that a write was repeated.
String? _tooSlowText(AppLocalizations l10n, Object error) => switch (appFailureFrom(error)) {
      TransportFailure(nothingDone: true) => l10n.failureServerTooSlow,
      TransportFailure(repeated: true) => l10n.failureServerNoAnswer,
      _ => null,
    };

/// #4184, #4185 -- the counter's refusals, and a member who left (#4008).
String? _counterRefusalText(AppLocalizations l10n, KnownRefusal refusal) => switch (refusal) {
      KnownRefusal.counterUnsupported => l10n.refusalCounterUnsupported,
      KnownRefusal.counterEssentials => l10n.refusalCounterEssentials,
      KnownRefusal.counterNotOpen => l10n.refusalCounterNotOpen,
      KnownRefusal.counterCustomerNeeded => l10n.refusalCounterCustomerNeeded,
      KnownRefusal.counterTenders => l10n.refusalCounterTenders,
      KnownRefusal.counterCorrectionBeyond => l10n.refusalCounterCorrectionBeyond,
      KnownRefusal.counterChanged => l10n.refusalCounterChanged,
      KnownRefusal.counterKept => l10n.refusalCounterKept,
      KnownRefusal.counterGoods => l10n.refusalCounterGoods,
      KnownRefusal.counterTenderState => l10n.refusalCounterTenderState,
      KnownRefusal.counterTill => l10n.refusalCounterTill,
      KnownRefusal.counterCashEntry => l10n.refusalCounterCashEntry,
      KnownRefusal.counterDayClose => l10n.refusalCounterDayClose,
      KnownRefusal.counterDayOpen => l10n.refusalCounterDayOpen,
      KnownRefusal.counterOfflineConflict => l10n.refusalCounterOfflineConflict,
      KnownRefusal.memberReturnsAsNew => l10n.refusalMemberReturnsAsNew,
      KnownRefusal.memberWaitsForJoinDecision => l10n.refusalMemberWaitsForJoinDecision,
      KnownRefusal.choiceInUse => l10n.refusalChoiceInUse,
      KnownRefusal.calendarRange => l10n.refusalCalendarRange,
      KnownRefusal.requestOfAnother => l10n.refusalRequestOfAnother,
      _ => _tillInvoiceRefusalText(l10n, refusal),
    };

/// Why a further VAT number of a customer is not kept: it names no country, or the country of the first number.
String _vatNumberText(AppLocalizations l10n, Object error) =>
    serverErrorDetails(error) == 'first' ? l10n.refusalVatNumberFirst : l10n.refusalVatNumberCountry;

/// Why two records are not joined or separated. Where somebody else can do it, it says who: for the person's own record, and
/// for details they are not shown.
String _recordsJoinText(AppLocalizations l10n, Object error) => switch (serverErrorDetails(error) ?? '') {
      _ when serverErrorCode(error) == DkCode.dku23 => l10n.recordsJoinChanged,
      _ when serverErrorCode(error) == DkCode.dku24 => l10n.recordsJoinUsed,
      final d when d.contains('"own_record"') => l10n.recordsJoinOwnRecord,
      final d when d.contains('"details_not_seen"') => l10n.recordsJoinDetailsNotSeen,
      _ => l10n.recordsJoinRefused,
    };

/// The invoice number the details of [error] name, as {"number": "INV-7"}; null when they name none.
String? _invoiceNumberIn(Object error) {
  try {
    return switch (jsonDecode(serverErrorDetails(error) ?? '')) {
      {'number': final String number} when number.isNotEmpty => number,
      _ => null,
    };
  } on FormatException {
    return null;
  }
}

/// #4970, #5031 -- the refusals of an invoice paid at the till, and of its reversal.
String? _tillInvoiceRefusalText(AppLocalizations l10n, KnownRefusal refusal) => switch (refusal) {
      KnownRefusal.counterInvoiceNothingDue => l10n.refusalCounterInvoiceNothingDue,
      KnownRefusal.counterInvoiceAboveDue => l10n.refusalCounterInvoiceAboveDue,
      KnownRefusal.counterInvoiceOther => l10n.refusalCounterInvoiceOther,
      KnownRefusal.counterInvoiceClosed => l10n.refusalCounterInvoiceClosed,
      KnownRefusal.counterInvoiceCurrency => l10n.refusalCounterInvoiceCurrency,
      KnownRefusal.counterPaymentNotReversible => l10n.refusalCounterPaymentNotReversible,
      KnownRefusal.counterSecondPerson => l10n.refusalCounterSecondPerson,
      _ => null,
    };

/// #4413 -- a refusal code a feature owns, in that feature's words
/// (lib/core/trace/feature_refusals.dart), as a filmed page says it when [filming].
String? _featureText(AppLocalizations l10n, Object error, {required bool filming}) {
  final code = serverErrorCode(error);
  return code == null
      ? null
      : FeatureRefusals.wordsFor(l10n, code, serverErrorDetails(error), filming: filming);
}

/// The sentence for [error] when it was refused because a function is switched off, else null: for a page that words its
/// other refusals itself.
String? functionOffText(AppLocalizations l10n, Object error) =>
    serverErrorCode(error) == DkCode.dkg01 ? knownRefusalText(l10n, error) : null;

/// The way out of a refusal, worded by the feature that owns its code, or null.
RefusalAction? refusalLinkOf(AppLocalizations l10n, Object error) {
  final code = serverErrorCode(error);
  return code == null
      ? null
      : FeatureRefusals.linkFor(l10n, code, serverErrorDetails(error));
}

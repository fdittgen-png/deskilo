// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4968 (1152) -- the detail of a purchase control's refusal, read once from its JSON: which problem a release of a
// held payable met (DKX11, which also refuses a decision on one's own and names who can take it) and which receipt line was refused for what (DKX12). The words are chosen from these
// typed values (money_refusal_words.dart), never from the server's keys.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/trace/trace_logger.dart';
import 'own_decision.dart';
import 'purchase_match.dart';

/// Why a release of a held payable, or a decision on one's own, was refused (DKX11's `problem`).
enum PayableReleaseProblem {
  /// The decision is on the person's own, and somebody else can take it.
  self,

  /// The release has no reason, no request id, or names no payable.
  other,
}

/// Which limit the amount of a payment, or of a supplier's credit used for a bill, went over (DKG11's `reason`).
enum PurchaseAmountRefusal {
  /// More than the supplier still owes.
  aboveCredit,

  /// More than what is left to pay.
  aboveRemaining,
}

/// What keeps an applied credit note from being taken back.
enum CreditTakeBackRefusal {
  /// A part of what the supplier owes from it paid another bill, or was paid back (DKG11's `reason`).
  used,

  /// Its day lies in a closed period of the books (DKB08's `what`).
  closedPeriod,
}

/// [details] (the refusal's JSON detail) read as a [PurchaseAmountRefusal]; null when it says neither.
PurchaseAmountRefusal? purchaseAmountRefusalFromJson(String? details) => switch (_wordOf(details, 'reason')) {
  'above_credit' => PurchaseAmountRefusal.aboveCredit,
  'above_remaining' => PurchaseAmountRefusal.aboveRemaining,
  _ => null,
};

/// [details] read as a [CreditTakeBackRefusal]; null when it is about something else.
CreditTakeBackRefusal? creditTakeBackRefusalFromJson(String? details) => switch ((_wordOf(details, 'reason'), _wordOf(details, 'what'))) {
  ('used', _) when _wordOf(details, 'field') == 'credit' => CreditTakeBackRefusal.used,
  (_, 'credit_note') => CreditTakeBackRefusal.closedPeriod,
  _ => null,
};

/// The word under [key] of [details]; null when it has none.
String? _wordOf(String? details, String key) {
  if (details == null) return null;
  try {
    return JsonReader.of(jsonDecode(details), context: 'purchase refusal').stringOrNull(key);
  } on Object catch (e, st) {
    // a detail that is not our JSON is no hint: the general words stand
    TraceLogger.instance.log(TraceLevel.debug, 'money', 'the detail of a purchase refusal was not read', error: e, stackTrace: st);
    return null;
  }
}

/// A purchase control's refusal detail: the release problem, who can take the decision instead, the receipt line and its
/// problem; each empty or null when the detail does not say.
typedef PurchaseRefusalDetail = ({
  PayableReleaseProblem release,
  DecisionWaits waits,
  String lineNo,
  ReceiptLineProblem? receiptLine,
});

const PurchaseRefusalDetail _none = (
  release: PayableReleaseProblem.other,
  waits: noDecisionWaits,
  lineNo: '',
  receiptLine: null,
);

/// [details] (the refusal's JSON detail) read as a [PurchaseRefusalDetail]; a missing or unreadable detail reads as
/// none.
PurchaseRefusalDetail purchaseRefusalDetailFromJson(String? details) {
  if (details == null) return _none;
  try {
    final r = JsonReader.of(jsonDecode(details), context: 'purchase refusal');
    final problem = r.stringOrNull('problem');
    final line = r.raw('line_no');
    return (
      release: problem == 'self' ? PayableReleaseProblem.self : PayableReleaseProblem.other,
      waits: r.raw('who') == null ? noDecisionWaits : decisionWaitsOf(r),
      lineNo: line == null ? '' : '$line',
      receiptLine: ReceiptLineProblem.fromWire(problem),
    );
  } on Object catch (e, st) {
    // a detail that is not our JSON is no hint: the general words stand
    TraceLogger.instance.log(
      TraceLevel.debug,
      'money',
      'a purchase refusal detail was not read',
      error: e,
      stackTrace: st,
    );
    return _none;
  }
}

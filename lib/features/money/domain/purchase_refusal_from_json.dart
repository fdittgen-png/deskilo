// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4968 (1152) -- the detail of a purchase control's refusal, read once from its JSON: which problem a release of a
// held payable met (DKX11) and which receipt line was refused for what (DKX12). The words are chosen from these
// typed values (money_refusal_words.dart), never from the server's keys.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import '../../../core/trace/trace_logger.dart';
import 'purchase_match.dart';

/// Why a release of a held payable was refused (DKX11's `problem`).
enum PayableReleaseProblem {
  /// The person who captured or sent the bill releases it above the single-approval amount.
  self,

  /// The release has no reason, no request id, or names no payable.
  other,
}

/// A purchase control's refusal detail: the release problem, the receipt line and its problem; each null when the
/// detail does not say.
typedef PurchaseRefusalDetail = ({PayableReleaseProblem release, String lineNo, ReceiptLineProblem? receiptLine});

const PurchaseRefusalDetail _none = (release: PayableReleaseProblem.other, lineNo: '', receiptLine: null);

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

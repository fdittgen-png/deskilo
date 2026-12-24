// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The tax of an approved supplier's bill, stated afterwards, and the bills the return leaves out until it is.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/codes/dk_code.dart';
import '../../../core/failure/app_failure.dart';
import 'own_decision.dart';
import 'purchase_refusal_from_json.dart';
import 'purchase_tax_points.dart';

export 'purchase.dart';
export 'purchase_tax_points.dart';
export 'vat_input_amounts.dart';

/// The rate, the tax and the deductible part of one line, and whether it is a bought service; [isService] null leaves
/// that as it is.
typedef PurchaseTaxStatement = ({
  int lineNo,
  double ratePercent,
  int taxCents,
  int deductibleCents,
  bool? isService,
});

/// What stating the tax of a purchase left on it: the entry of the history, the date and every line named.
typedef PurchaseTaxStated = ({
  String purchaseId,
  String eventId,
  DateTime? originalDate,
  List<PurchaseTaxStatement> lines,
});

/// An approved bill or credit note with tax that the return leaves out, or counts without a date, and why.
/// [taxCents] is its whole tax in [currency], negative on a credit note.
typedef VatLeftOut = ({
  String purchaseId,
  VatLeftOutReason reason,
  bool creditNote,
  String number,
  String supplier,
  DateTime day,
  int taxCents,
  String currency,
});

/// Reads and states the tax of the approved bills of a business.
abstract interface class PurchaseTaxRepository {
  /// States [lines] of the approved bill or credit note [purchaseId]; lines not named stay as they are. [originalDate]
  /// fills the date the document never had. What is paid and owed never changes. The same [requestId] is answered once.
  /// Throws a [PurchaseTaxRefused] when the server refuses it.
  Future<PurchaseTaxStated> stateTax(
    String workspaceId,
    String purchaseId, {
    required List<PurchaseTaxStatement> lines,
    required String requestId,
    DateTime? originalDate,
  });

  /// The bills the return of [start] to [end] leaves out, and those it counts without a date. Throws a
  /// [PurchaseTaxRefused] when the person may not read them.
  Future<List<VatLeftOut>> leftOut(String workspaceId, DateTime start, DateTime end);
}

/// Why the tax of a bill was not stated or the list not read.
enum PurchaseTaxRefusal {
  noRight(DkCode.dkn01),
  badPeriod(DkCode.dkn02),
  notApproved(DkCode.dkd01),
  field(DkCode.dkg11),
  requestReused(DkCode.dkg30),
  ownBill(DkCode.dkx11);

  const PurchaseTaxRefusal(this.code);

  /// The server's code.
  final String code;
}

/// A refusal of a [PurchaseTaxRepository]. [field] and [reason] name what is wrong, in the server's words, and [waits]
/// who can do it instead when the bill is one's own.
class PurchaseTaxRefused implements TypedRefusal {
  const PurchaseTaxRefused(this.why, {this.field = '', this.reason = '', this.waits = noDecisionWaits});

  final PurchaseTaxRefusal why;
  final String field;
  final String reason;
  final DecisionWaits waits;

  /// Whether the date of the document is what was refused.
  bool get isAboutDate => field == 'original_date';

  /// The refusal [failure] is; null for one with a code that is none of these, or that is no refusal.
  static PurchaseTaxRefused? of(AppFailure failure) {
    if (failure is! Refusal) return null;
    final details = failure.details;
    final why = PurchaseTaxRefusal.values.where((w) => w.code == failure.code).firstOrNull;
    if (why == null) return null;
    if (why != PurchaseTaxRefusal.field) {
      return PurchaseTaxRefused(why, waits: purchaseRefusalDetailFromJson(details).waits);
    }
    final r = details == null || !details.startsWith('{')
        ? null
        : JsonReader.of(jsonDecode(details), context: 'purchase tax refusal');
    return PurchaseTaxRefused(why, field: r?.stringOr('field') ?? '', reason: r?.stringOr('reason') ?? '');
  }

  @override
  String toString() => 'PurchaseTaxRefused(${why.code} $field $reason)';
}

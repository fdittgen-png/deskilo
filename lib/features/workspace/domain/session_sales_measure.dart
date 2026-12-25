// SPDX-License-Identifier: AGPL-3.0-or-later
//
// One of the three amounts of the classes in one currency, read out of the answer that holds all three. Pure Dart.
library;

import 'bi_result.dart';
import 'kpi_contract.dart';
import 'kpi_session_sales.dart';

/// What stands behind an amount: the whole answer and the currency it is in.
class SessionSalesMeasure {
  const SessionSalesMeasure(this.answer, this.whole);

  final SessionSalesKpi answer;

  /// The amounts of the whole in the currency of the row; null when the answer has none in it.
  final SessionSalesInCurrency? whole;
}

/// The amount [moduleId] asks for.
int _amountOf(SessionSalesAmounts a, String moduleId) => switch (moduleId) {
  salesInvoicedKpiId => a.invoiced,
  salesReceivedKpiId => a.received,
  _ => a.value,
};

/// The amount [moduleId] of [amounts], the whole of [whole] or one of its parts. Without amounts there is none, which is
/// not 0. A place whose worth is still open leaves only the worth unfinished.
BiMeasure sessionSalesMeasure(
  SessionSalesKpi k,
  SessionSalesInCurrency? whole,
  SessionSalesAmounts? amounts,
  String moduleId,
) {
  final minor = amounts == null ? null : _amountOf(amounts, moduleId);
  final partial =
      k.reasons.contains('period_not_over') || (moduleId == sessionsValueKpiId && k.reasons.contains('worth_open'));
  return BiMeasure(
    numerator: minor ?? 0,
    quality: {
      for (final q in k.quality)
        if (q != KpiQuality.partial || partial) q,
      if (minor == null && !k.quality.contains(KpiQuality.unavailable)) KpiQuality.notApplicable,
      if (minor == 0) KpiQuality.knownZero,
    },
    reasons: k.reasons,
    detail: SessionSalesMeasure(k, whole),
  );
}

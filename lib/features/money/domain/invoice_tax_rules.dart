// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sentences that name the tax rules an issued document froze, one wording
// for its page and its reprint. Only what the snapshot holds is said.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show isoDay;

/// The sentences naming the rules [invoice] froze, in the language of
/// [strings] and with its days written by [day]; none when it froze none.
List<String> taxRuleLinesOf(
  ReportStrings strings,
  Invoice invoice, {
  required String Function(DateTime day) day,
}) => [
  for (final rule in frozenTaxRulesOf(invoice.legalSnapshot))
    strings.taxRuleRead(
      switch (rule) {
        FrozenIssuingRule() => strings.taxRuleIssuing(strings.countryName(rule.country)),
        FrozenRateRule(:final percent) =>
          strings.taxRuleRate(strings.percentText(percent), strings.countryName(rule.country)),
      },
      // The reference dates a rule nobody has versioned yet from its opening
      // day. Printed, that day would read as the day the law began.
      isoDay(rule.validFrom) == _referenceOpening ? '' : day(rule.validFrom),
      day(rule.readOn),
      // A credit note reads its rates on the day of the invoice it corrects,
      // which is not a day the credit note itself shows.
      ofCorrected: invoice.creditOfInvoiceId != null && rule is FrozenRateRule,
    ),
];

/// The day the tax reference opens on: the first version of every rule.
const _referenceOpening = '1900-01-01';

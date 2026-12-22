// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dated tax rules as a reprint states them.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:intl/intl.dart';

import 'invoice_tax_rules.dart';

/// The sentences naming the tax rules on [invoice]'s reprint, in the
/// document's conventions ([strings]).
///
/// None for the original, which stays as it was issued, for a proforma, which
/// was issued under no rule, and for a document that froze none: each then
/// prints exactly what it printed before.
List<String> reprintTaxRuleLines(
  ReportStrings strings,
  Invoice invoice, {
  required bool copy,
  required bool proforma,
}) => !copy || proforma
    ? const []
    : taxRuleLinesOf(strings, invoice, day: DateFormat.yMMMd(strings.documentDateLocale).format);

/// The `tax_rules` placeholder: a row per sentence of [lines] under `line`,
/// and no key at all when there is none.
Map<String, Object?> invoiceTaxRuleData(List<String> lines) => {
  if (lines.isNotEmpty)
    'tax_rules': [
      for (final line in lines) {'line': line},
    ],
};

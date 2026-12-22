// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dated tax rules as a design of the invoice reads them.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:intl/intl.dart';

import 'invoice_tax_rules.dart';

/// The `tax_rules` placeholder of [invoice]: a row per rule with its sentence
/// under `line`, in the document's language and conventions ([strings]).
///
/// No key at all when the document froze none; a design then reads the empty
/// list every placeholder of this kind starts from.
Map<String, Object?> invoiceTaxRuleData(ReportStrings strings, Invoice invoice) {
  final lines = taxRuleLinesOf(strings, invoice, day: DateFormat.yMMMd(strings.documentDateLocale).format);
  return {
    if (lines.isNotEmpty)
      'tax_rules': [
        for (final line in lines) {'line': line},
      ],
  };
}

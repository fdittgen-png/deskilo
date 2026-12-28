// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dated tax rules as a design of the invoice reads them, and the flat-rate regime its notes name.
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

/// The flat-rate regime a document names: the one it froze, none for an issued invoice that froze nothing ([legacy]), and
/// what the business answers [today] while nothing is issued, because the invoice will freeze that.
String documentFlatRateOf(LegalClauseSnapshot? frozen, InvoiceLegal today, {required bool legacy}) =>
    frozen?.flatRateRegime ?? (legacy ? '' : today.flatRateRegime);

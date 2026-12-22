// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The dated tax rules as a reprint states them.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:intl/intl.dart';

import 'invoice_tax_rules.dart';

/// The `tax_rules` placeholder of [invoice]'s reprint, one row per rule with
/// its sentence under `line`, in the document's conventions ([strings]).
///
/// Nothing for the original, which stays as it was issued, for a proforma,
/// which was issued under no rule, and for a document that froze none: the
/// designs then print exactly what they printed before.
Map<String, Object?> invoiceTaxRuleData(
  ReportStrings strings,
  Invoice invoice, {
  required bool copy,
  required bool proforma,
}) {
  if (!copy || proforma) return const {};
  final day = DateFormat.yMMMd(strings.documentDateLocale).format;
  final lines = taxRuleLinesOf(strings, invoice, day: day);
  return {
    if (lines.isNotEmpty)
      'tax_rules': [
        for (final line in lines) {'line': line},
      ],
  };
}

/// The sentences [data] holds under `tax_rules`, for the sheet that prints
/// without a design.
List<String> taxRuleLinesIn(Map<String, Object?> data) => switch (data['tax_rules']) {
  final List<Map<String, String>> rows => [for (final row in rows) ?row['line']],
  _ => const [],
};

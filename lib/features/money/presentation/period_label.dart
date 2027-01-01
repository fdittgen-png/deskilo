// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart';

import '../../../core/l10n/context_l10n.dart';
import '../domain/invoice_line_text.dart';
import '../domain/period_label.dart';
import 'report_strings_l10n.dart';

export '../domain/period_label.dart';

/// 'yyyy-MM' → the localized month name ('July 2026', 'juillet 2026').
/// Was copy-pasted in the archive and the hub; one home now — and since
/// #1061 the pure half lives in domain/period_label.dart.
String monthLabel(BuildContext context, String period) =>
    monthLabelOf(Localizations.maybeLocaleOf(context)?.toString(), period);

/// What an invoice COVERS, in words — see [invoicePeriodLabelOf]. A sale without a title is called by the text of its first
/// line, else by what it is, and never by its day: the number and the date stand beside it.
String invoicePeriodLabel(BuildContext context, Invoice invoice) {
  if (!isTitledByDay(invoice)) return invoicePeriodLabelOf(Localizations.maybeLocaleOf(context)?.toString(), invoice);
  final strings = reportStringsFor(context);
  final sold = invoice.lines.map((line) => invoiceLineText(strings, line).trim()).where((text) => text.isNotEmpty);
  return sold.firstOrNull ?? context.l10n.invoicePdfTitle;
}

/// The month an invoice covers, or null — see [invoiceMonthOf].
String? invoiceMonth(BuildContext context, Invoice invoice) =>
    invoiceMonthOf(Localizations.maybeLocaleOf(context)?.toString(), invoice);

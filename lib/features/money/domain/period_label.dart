// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:intl/intl.dart';

import '../../../core/i18n/capitalize.dart';
import '../../../core/i18n/period_words.dart';

// #1061 — the period words with the locale as DATA, so the document
// builders (and the CLI) call them without a BuildContext. The context
// wrappers live in presentation/period_label.dart.

/// 'yyyy-MM' → the localized month name ('July 2026', 'juillet 2026').
String monthLabelOf(String? locale, String period) =>
    monthInWords(locale, period) ?? period;

/// #1000 — the month's NAME alone ('Septembre', 'September'), for the
/// recurring position that must say which month it covers. '' for
/// anything that is not 'yyyy-MM'.
String monthNameOf(String? locale, String? period) {
  if (period == null) return '';
  final parts = period.split('-');
  if (parts.length < 2) return '';
  final year = int.tryParse(parts[0]);
  final month = int.tryParse(parts[1]);
  if (year == null || month == null) return '';
  final name = DateFormat.MMMM(locale).format(DateTime(year, month));
  return capitalizeFirst(name, locale: locale);
}

/// What an invoice COVERS, in words. The server stores the raw period as
/// the title ('2026-07'), which no user should ever read — so the period
/// wins and [Invoice.title] only serves legacy free-form invoices (0060).
String invoicePeriodLabelOf(String? locale, Invoice invoice) =>
    invoiceMonthOf(locale, invoice) ?? invoice.period ?? invoice.title;

/// Whether [invoice] is a sale without a title of its own: its title is then the day of the sale as the server writes it
/// ('2026-05-13'), which says nothing beside the date of the invoice.
bool isTitledByDay(Invoice invoice) => invoice.period == null && isoDayText.hasMatch(invoice.title);

/// #4858 — the month an invoice covers ('April 2026'), or null when it
/// covers none: a sale with a free title, or a period that is not
/// 'yyyy-MM'. A column named "Period" holds only this, never the title.
String? invoiceMonthOf(String? locale, Invoice invoice) =>
    monthInWords(locale, invoice.period ?? '');

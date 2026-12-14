// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4481 -- what the till's receipt and its day report print as a document: the same [ReceiptPrint] the receipt printer
// encodes (escpos_receipt.dart), its words already in the reader's language and its amounts in the business's
// currency, laid out as a report's data. Pure: nothing is computed or translated on the way, so the PDF says what the
// printed roll says.
library;

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show lineTrackFields;

import 'escpos_receipt.dart';
import 'report_placeholder.dart';

/// The two kinds the till prints: a sale's receipt and the day report.
const tillReportKindIds = {'till_receipt', 'till_day_report'};

/// The data fields only the till's documents fill; `workspace`, `issued`, `lines` and `total` are the shared ones.
/// `receipt_tenders` and `receipt_tax_split` (#4373) iterate `{label, amount}`.
final tillReportPlaceholders = [
  for (final p in ReportPlaceholder.values)
    if (p.till) p.key,
];

/// The data of a `till_receipt` or `till_day_report` from [receipt]: each line keeps its words, its amount (empty for
/// a line that says something without one, as a day report's do), its detail and (#4436) the track IDs it took.
Map<String, Object?> tillReportData(ReceiptPrint receipt) => {
  'workspace': receipt.business,
  'receipt_title': receipt.title,
  'issued': receipt.issuedAt,
  'lines': [
    for (final l in receipt.lines)
      {
        'label': l.label,
        'amount': l.amount,
        'detail': l.detail,
        'negative': false,
        // #4436 -- `track_ids` and `tracks`, only on a line that took something traced
        ...lineTrackFields(l.tracks),
      },
  ],
  'receipt_tax_label': receipt.taxLabel,
  'receipt_tax': receipt.tax,
  'receipt_tax_split': [
    for (final t in receipt.taxSplit) {'label': t.label, 'amount': t.amount},
  ],
  'receipt_total_label': receipt.totalLabel,
  'total': receipt.total,
  'receipt_tenders': [
    for (final t in receipt.tenders) {'label': t.label, 'amount': t.amount},
  ],
  'receipt_change_label': receipt.changeLabel,
  'receipt_change': receipt.change,
  'receipt_copy': receipt.copyMark,
  'receipt_footer': receipt.footer,
  'receipt_note': receipt.note,
  'receipt_customer': receipt.customer,
  'receipt_seller': receipt.seller,
};

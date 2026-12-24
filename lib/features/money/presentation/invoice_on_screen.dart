// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An invoice or a proforma, prepared for the screen by the answer its file is
// printed by.
import 'package:deskilo_document_model/paper.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/invoice_pdf_template.dart';
import '../domain/invoice_report.dart';
import '../providers/money_workspace_seam.dart' show enabledFeaturesSyncProvider;
import 'design_fallbacks.dart' show designFallbacks;
import 'invoice_document_locale.dart';
import 'invoice_documents.dart' show l10nForLanguage;
import 'invoice_pdf_file_options.dart';
import 'prepared_letter.dart';
import 'report_layout_actions.dart';

/// [invoice] as the file of [options] prints it: its design, on the paper it
/// froze at issue, filled with [data] in the words of [locale]. The texts the
/// business wrote for its documents are added here.
PreparedLetter invoiceLetter(
  WidgetRef ref,
  Invoice invoice,
  InvoicePdfFileOptions options, {
  required DocumentLocale locale,
  required Map<String, Object?> data,
}) {
  final words = l10nForLanguage(locale.language);
  final design = invoiceDesignOf(invoice, options,
      language: locale.language, features: ref.read(enabledFeaturesSyncProvider), l10n: words);
  final texted = withOwnerTexts(data, options.template.forLocale(locale.language).texts);
  final bands = design.onBands;
  var report = renderReportBands(bands: bands.bands, data: texted);
  if (report == null) {
    designFallbacks.add();
    report = renderReportBands(bands: bands.shipped, data: texted)!;
  }
  return PreparedLetter(
    kind: options.proforma ? 'proforma' : 'invoice',
    title: invoice.number,
    data: texted,
    design: design,
    report: report,
    pageLabel: words.invoicePdfPage,
    paper: Paper.fromWire(invoice.paper) ?? Paper.a4,
  );
}

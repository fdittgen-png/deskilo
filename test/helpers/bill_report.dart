// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The month's bill as the app prints it without an own design: the statement's data in the shipped design.
import 'dart:io';
import 'dart:typed_data';

import 'package:deskilo/core/vat/tax_reference_active.dart';
import 'package:deskilo/features/money/domain/bill_sections.dart';
import 'package:deskilo/features/money/domain/invoice_balance.dart';
import 'package:deskilo/features/money/domain/invoice_pdf.dart';
import 'package:deskilo/features/money/domain/invoice_report.dart';
import 'package:deskilo/features/money/domain/report_data_bill.dart';
import 'package:deskilo/features/money/domain/report_data_letters.dart';
import 'package:deskilo/features/money/domain/report_facts.dart';
import 'package:deskilo/features/money/domain/statement.dart';
import 'package:deskilo/features/money/presentation/bill_words.dart';
import 'package:deskilo/features/money/presentation/report_defaults.dart';
import 'package:deskilo/features/money/presentation/report_strings_l10n.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:pdf/widgets.dart' as pw;

/// A month in which nothing was consumed, paid or announced.
const noBillEntries = BillSections(serviceEntries: [], packageEntries: [], openPositions: [], creditEntries: []);

/// What a design of the statement reads for the bill of [statement], in the language of [l10n] (English without one).
Map<String, Object?> billDataOf(
  Statement statement, {
  BillSections sections = noBillEntries,
  PeriodSettlement? settlement,
  String? timezone,
  AppLocalizations? l10n,
}) {
  final words = l10n ?? AppLocalizationsEn();
  return statementReportData(
    reportStringsOf(words, formatLocale: words.localeName),
    StatementFacts(
      statement: statement,
      workspaceName: 'Space',
      memberName: 'Member',
      periodLabel: 'July 2026',
      currencyCode: 'EUR',
      settlement: settlement,
      printedAt: DateTime.utc(2026, 8),
    ),
    reference: ActiveTaxReference.current,
    bill: BillFacts(sections: sections, words: billWordsOf(words, statement), timezone: timezone),
  );
}

/// The bill of [data] in the shipped design.
InvoiceReport billReportOf(Map<String, Object?> data, {AppLocalizations? l10n}) =>
    renderReportBands(bands: defaultBandsForDoc('statement', l10n ?? AppLocalizationsEn()), data: data)!;

/// The rows of [report]'s body as one line each: headings, notes and table rows alike.
List<String> billRowsOf(InvoiceReport report) => [
      for (final block in report.body)
        ...switch (block) {
          ReportSubheading(:final text) => ['## $text'],
          ReportMuted(:final text) => ['> $text'],
          ReportText(:final text) when text.isNotEmpty => [text],
          ReportTableRow(:final cells) => [cells.join(' | ')],
          ReportDivider() => ['---'],
          _ => <String>[],
        },
    ];

/// The PDF of [report], in the app's own fonts.
Future<Uint8List> billPdfOf(InvoiceReport report) async {
  pw.Font font(String name) => pw.Font.ttf(ByteData.sublistView(File('assets/fonts/Roboto-$name.ttf').readAsBytesSync()));
  return Uint8List.fromList(await buildBandedLetterPdf(
    report: report,
    pageLabel: '{page} / {pages}',
    documentTitle: 'Bill',
    baseFont: font('Regular'),
    boldFont: font('Bold'),
  ));
}

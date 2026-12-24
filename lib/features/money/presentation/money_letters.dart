// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4766 -- money's door for the documents other features print: a letter's facts, its words, its layout and the PDF
// it renders. A feature that prints a money letter (the member terms, the reports settings, the BI export) imports this
// one file, so what it reaches of money is one place money keeps.
export '../domain/invoice_pdf_template.dart';
export '../domain/report_data_letters.dart';
export 'design_fallbacks.dart' show reportRefusedDesign;
export 'invoice_documents.dart';
export 'prepared_letter.dart';
export 'report_facts_of.dart';
export 'report_layout_actions.dart';
export 'report_strings_l10n.dart';

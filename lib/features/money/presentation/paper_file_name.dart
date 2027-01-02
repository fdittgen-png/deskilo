// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The name of the file of a paper that is written in the customer's language:
// the business keeps the file, so its name is in the language of the business.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_names.dart';
import '../../../l10n/app_localizations.dart';
import 'invoice_documents.dart';

/// The file name of what [paper] calls the document in the words of the business, of [customer] and [day].
Future<String> businessPaperFileName(
  WidgetRef ref,
  String Function(AppLocalizations words) paper, {
  required String customer,
  required DateTime day,
}) async => paperFileName(paper(await l10nForLanguage(businessDocumentLocale(ref).language)), customer: customer, day: day);

/// The file name of [invoice], a credit note or a [proforma]: with its number, its customer and the day it was issued.
Future<String> invoiceFileName(WidgetRef ref, Invoice invoice, {bool proforma = false}) => businessPaperFileName(
  ref,
  (words) {
    final paper = proforma
        ? words.invoicePdfProforma
        : invoice.isCreditNote
        ? words.invoicePdfCreditNote
        : words.invoicePdfTitle;
    return '$paper ${invoice.number}';
  },
  customer: invoice.clientName,
  day: invoice.issuedAt,
);

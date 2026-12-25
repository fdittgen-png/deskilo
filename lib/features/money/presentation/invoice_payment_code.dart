// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The payment code of an invoice with its words: what the printed invoice, the
// reminder and the invoice in Me show, from one decision.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../core/i18n/money_format.dart';
import '../../../core/state/settled_value.dart';
import '../../../l10n/app_localizations.dart';
import '../../workspace/domain/payment_instructions.dart';
import '../domain/credit_transfer_code.dart';
import '../domain/credit_transfer_code_pdf.dart';
import '../domain/invoice_balance.dart';
import '../providers/money_providers.dart';
import '../providers/money_workspace_seam.dart';
import 'invoice_document_locale.dart';
import 'invoice_pdf_file_options.dart';

export '../domain/credit_transfer_code_pdf.dart' show paymentCodeName, pdfPageCount;

/// What [invoice] still owes, or null while the invoices ([all]) or their payments ([matches]) are not known: read as
/// nothing paid, an invoice paid already would ask for its money a second time.
InvoiceBalance? knownBalanceOf(
  Invoice invoice,
  AsyncValue<List<Invoice>> all,
  AsyncValue<Map<String, InvoiceMatch>> matches,
) => switch ((all.settled, matches.settled)) {
  (final all?, final matches?) => invoiceBalanceOf(invoice, matches[invoice.id], all: all, matches: matches),
  _ => null,
};

/// [knownBalanceOf] at this moment, for a document drawn now.
InvoiceBalance? owedNow(WidgetRef ref, Invoice invoice) =>
    knownBalanceOf(invoice, ref.read(invoicesProvider), ref.read(invoiceMatchesProvider));

/// The code [invoice] of [workspace] is paid with for what [owed] leaves to pay, or null where it has none or where
/// [owed] is not known.
CreditTransferCode? paymentCodeOf(
  Invoice invoice,
  InvoiceBalance? owed,
  Workspace? workspace, {
  bool proforma = false,
}) => owed == null ? null : creditTransferCodeOf(
  invoice,
  owed: owed,
  pay: PaymentInstructions.fromDb(workspace?.paymentInstructions ?? const {}),
  workspaceCountry: workspace?.countryCode ?? '',
  proforma: proforma,
);

/// [code] as a document prints it, its amount in [currency], in the document's words and number format.
pw.Widget? printedPaymentCode(
  CreditTransferCode? code,
  String currency,
  AppLocalizations l10n,
  String formatLocale,
) => code == null
    ? null
    : creditTransferCodeBlock(
        code,
        caption: l10n.payCodeScan,
        amount: documentMoneyFormat(currency, locale: formatLocale).formatMinor(code.amountCents),
      );

/// The code the PDF of [invoice] prints, in the invoice's own language; null where it has none.
Future<pw.Widget?> invoicePaymentCode(Invoice invoice, InvoicePdfFileOptions options) async {
  final workspace = options.workspace;
  final locale = invoiceDocumentLocaleOf(invoice, country: workspace?.countryCode ?? '',
      locale: workspace?.defaultLocale ?? '', reference: options.reference);
  return printedPaymentCode(
    paymentCodeOf(invoice, options.owed, workspace, proforma: options.proforma),
    invoice.currency,
    await loadAppLocalizations(Locale(locale.language)),
    locale.formatLocale,
  );
}

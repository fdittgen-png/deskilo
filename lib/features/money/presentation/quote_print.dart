// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4166 — a quote printed through the workspace's report system: the `quote`
// kind, its letter layout (the customer in the window) when the letter
// standard is on, else its bands; quick view, save or share like every
// document. It is the offer the customer was sent — the latest sent revision,
// its amounts as the issuer froze them — and it carries the quote's reference,
// never an invoice number.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart' show TaxReferenceSet;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/jurisdiction/installed_postal_layouts.dart';
import '../../../core/ui/print_or_retry.dart';
import '../domain/billing_customer.dart';
import '../domain/customer_quote.dart';
import '../domain/quote_report.dart';
import '../domain/report_data.dart' show legalMentionData;
import '../providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import '../providers/billing_customer_providers.dart';
import 'invoice_actions.dart' show workspaceTaxReference;
import 'invoice_documents.dart';
import 'quotes/quote_text.dart' show composerUnitQuantity;
import 'report_actions.dart';
import 'report_facts_of.dart';
import 'report_layout_actions.dart';
import 'report_strings_l10n.dart' show reportStringsOf;

/// The revision a quote document prints: the offer the customer holds.
QuoteRevision? quoteDocumentRevision(CustomerQuote quote) =>
    quote.current ?? quote.revisions.where((r) => r.sent).lastOrNull;

/// The customer's name and postal block, in the order of their country (a quote's, an order's, #4623).
QuoteCustomer documentCustomerBlock(BillingParty? customer) {
  if (customer == null) return (name: '', address: '');
  final d = customer.draft;
  return (
    name: customer.displayName,
    address: [
      d.street,
      ...postalLayoutOf(d.countryCode).render(
        postalCode: d.postalCode,
        city: d.city,
        region: d.subdivision,
        capitals: false,
      ),
      d.countryCode,
    ].where((p) => p.trim().isNotEmpty).join('\n'),
  );
}

/// Prints a quote of the business.
class QuotePrint {
  const QuotePrint(this.context, this.ref);

  final BuildContext context;
  final WidgetRef ref;

  /// Opens [quote]'s document: quick view, save or share. A quote with no sent
  /// revision has no document.
  Future<void> show({
    required String workspaceId,
    required CustomerQuote quote,
  }) => printOrRetry(context, 'quote', () async {
    final revision = quoteDocumentRevision(quote);
    if (revision == null) return;
    await readDocumentPolicies(ref); // #3742 — the template and rules, read
    final customers = await ref.read(
      billingCustomersAsSentProvider((workspaceId: workspaceId, oneTime: false)).future,
    );
    if (!context.mounted) return;
    // A customer has no language here: the quote is written in the business's
    // document language and its country's conventions.
    final locale = businessDocumentLocale(ref);
    final l10n = l10nForLanguage(locale.language);
    final letterhead = quoteLetterheadOf(ref);
    final customer = documentCustomerBlock(
      customers.where((c) => c.subjectId == quote.subjectId).firstOrNull,
    );
    // #4715 -- the clauses of the terms the revision names, else the customer's, as an invoice words them (the statute in the
    // seller country's words, from the business's tax reference; a session without its context prints the terms without it)
    final workspace = ref.read(currentWorkspaceProvider).value;
    final reference = workspaceTaxReference(ref) ?? const TaxReferenceSet([]);
    final mentions = legalMentionData(
      reportStringsOf(l10n, formatLocale: locale.formatLocale),
      workspace,
      reference: reference,
      memberTerms: memberTermsFor(ref, quote.subjectId, profileId: revision.paymentTermProfileId),
    );
    final data = {
      ...quoteReportData(
      quote,
      revision,
      customer: customer,
      format: quoteFormatsFor(
        language: locale.language,
        formatLocale: locale.formatLocale,
        currency: revision.totals?.currency ?? letterhead.currency,
        unitQuantity: (code, count) => composerUnitQuantity(l10n, code, count),
      ),
      issuedBy: letterhead.name,
      letterhead: letterhead.letterhead,
      ),
      for (final key in quotePaymentClauseKeys) key: mentions[key],
      // #4855 -- a reverse-charged offer says why it charges no tax, as its invoice will
      'exemption_reason': quoteExemptionReason(
        revision,
        sellerCountry: workspace?.countryCode ?? '',
        reference: reference,
      ),
    };
    final rendered = renderLetterDoc(
      context,
      ref,
      docId: 'quote',
      data: data,
      language: locale.language,
    );
    final title = l10n.reportDocQuoteTitle(quote.reference ?? '');
    await runReportActions(
      context,
      ref,
      keyPrefix: 'quote-print',
      logMessage: 'quote pdf failed',
      render: () => rendered,
      buildPdf: () async {
        final pdf = await letterPdfOf(
          ref,
          (
            report: rendered,
            title: title,
            layoutXml: letterLayoutXml(ref, docId: 'quote', language: locale.language, l10n: l10n),
            data: data,
            images: const {},
          ),
          kind: 'quote',
          pageLabel: l10n.invoicePdfPage,
          watermark: developmentMark(context, ref),
        );
        return (
          bytes: pdf.bytes,
          fileName: 'quote-${quote.reference ?? quote.id}.pdf',
        );
      },
    );
  });
}

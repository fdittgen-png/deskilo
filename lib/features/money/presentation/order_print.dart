// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4623 — an order confirmation printed through the workspace's report system:
// the `order` kind, its letter layout (the customer in the window) when the
// letter standard is on, else its bands; quick view, save or share like every
// document, its share proposed to the order's contact first. It is the order
// as it stands — the revision in force, its amounts as the issuer froze them at
// the confirmation — and it carries the order's reference, never an invoice
// number.
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart'
    show TaxReferenceSet;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/privacy/recording_providers.dart';
import '../../../core/ui/print_or_retry.dart';
import '../domain/billing_customer.dart';
import '../domain/customer_order.dart';
import '../domain/order_report.dart';
import '../domain/quote_report.dart';
import '../domain/report_data.dart' show legalMentionData;
import '../providers/bank_statement_providers.dart'
    show currentWorkspaceProvider;
import '../providers/billing_customer_providers.dart';
import '../providers/recorded_billing_customers.dart';
import 'invoice_actions.dart' show workspaceTaxReference;
import 'invoice_documents.dart';
import 'orders/order_text.dart' show orderDocumentKind, orderDocumentTitle;
import 'payment_method_labels.dart';
import 'quote_print.dart' show documentCustomerBlock;
import 'quotes/quote_text.dart' show composerUnitQuantity;
import 'report_actions.dart';
import 'report_facts_of.dart';
import 'report_layout_actions.dart';
import 'report_strings_l10n.dart' show reportStringsOf;
import 'widgets/document_handover_lines.dart' show handoverPrintWords;

/// The revision an order confirmation prints: the one in force, once the order was confirmed.
OrderRevision? orderDocumentRevision(CustomerOrder order) =>
    order.current ?? order.revisions.where((r) => r.confirmed).lastOrNull;

/// The address the share of an order says it is meant for: the one of the contact [header] names, else of the customer
/// [party]; invented while the app is filmed. It is only shown, the person sharing chooses whom to write to.
@visibleForTesting
String? shownOrderShareAddress(WidgetRef ref, CustomerOrderHeader header, BillingParty? party) {
  final filming = ref.read(recordingPrivacyProvider);
  final shown = switch (header.contact) {
    final contact? when filming => header.withContact(recordingOrderContact(contact)),
    _ => header,
  };
  final customer = party != null && filming ? recordingBillingParty(party) : party;
  return orderShareAddress(shown, customerEmail: customer?.draft.email ?? '');
}

/// Prints an order of the business.
class OrderPrint {
  const OrderPrint(this.context, this.ref);

  final BuildContext context;
  final WidgetRef ref;

  /// Opens [order]'s confirmation: quick view, save or share. An order never confirmed has no document.
  Future<void> show({
    required String workspaceId,
    required CustomerOrder order,
  }) => printOrRetry(context, 'order', () async {
    final revision = orderDocumentRevision(order);
    if (revision == null) return;
    await readDocumentPolicies(ref); // #3742 — the template and rules, read
    final customers = await ref.read(
      // the order may be of a customer met once, whom the customer list leaves out
      billingCustomersAsSentProvider((workspaceId: workspaceId, oneTime: true)).future,
    );
    if (!context.mounted) return;
    // A customer has no language here: the order is written in the business's document language and its country's
    // conventions, as a quote is.
    final locale = businessDocumentLocale(ref);
    final l10n = l10nForLanguage(locale.language);
    final letterhead = quoteLetterheadOf(ref);
    final party = customers.where((c) => c.subjectId == order.subjectId).firstOrNull;
    final customer = documentCustomerBlock(party);
    // the clauses of the terms the revision names, else the customer's, as an invoice words them
    final mentions = legalMentionData(
      reportStringsOf(l10n, formatLocale: locale.formatLocale),
      ref.read(currentWorkspaceProvider).value,
      reference: workspaceTaxReference(ref) ?? const TaxReferenceSet([]),
      memberTerms: memberTermsFor(
        ref,
        order.subjectId,
        profileId: revision.paymentTermProfileId,
      ),
    );
    final data = {
      ...orderReportData(
        order,
        revision,
        customer: customer,
        format: quoteFormatsFor(
          language: locale.language,
          formatLocale: locale.formatLocale,
          // the currency the revision is in, as the server states it: every amount prints in it
          currency: revision.currency ?? letterhead.currency,
          unitQuantity: (code, count) => composerUnitQuantity(l10n, code, count),
        ),
        head: (kind: orderDocumentKind(l10n, order.type), issuedBy: letterhead.name),
        letterhead: letterhead.letterhead,
      ),
      ...orderHandoverData(revision, handoverPrintWords(l10n, revision.header.handover, revision.lines)),
      // the clauses of its terms, how the order will be paid said beside them
      ...orderClausesWithMethod(mentions, switch (revision.header.paymentMethod) {
        final method? => l10n.orderPaymentMethodLine(paymentMethodLabel(l10n, method)),
        null => null,
      }),
    };
    final rendered = renderLetterDoc(
      context,
      ref,
      docId: 'order',
      data: data,
      language: locale.language,
    );
    // a sales order prints as an order confirmation; another kind is titled by its kind
    final title = orderDocumentTitle(l10n, order);
    await runReportActions(
      context,
      ref,
      keyPrefix: 'order-print',
      logMessage: 'order pdf failed',
      // the order's contact first: the person the order says to talk to, else the customer's own address
      shareTo: shownOrderShareAddress(ref, revision.header, party),
      render: () => rendered,
      buildPdf: () async {
        final pdf = await letterPdfOf(
          ref,
          (
            report: rendered,
            title: title,
            layoutXml: letterLayoutXml(ref, docId: 'order', language: locale.language, l10n: l10n),
            data: data,
            images: const {},
          ),
          kind: 'order',
          pageLabel: l10n.invoicePdfPage,
          watermark: developmentMark(context, ref),
        );
        return (
          bytes: pdf.bytes,
          fileName: 'order-${order.reference ?? order.id}.pdf',
        );
      },
    );
  });
}

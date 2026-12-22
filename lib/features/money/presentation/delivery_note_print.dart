// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 — a delivery's note printed through the workspace's report system: the `delivery_note` kind, its letter layout
// (the customer in the window) when the letter standard is on, else its bands; quick view, save or share like every
// document. It names the day the goods left and the document they were sold on, each line with what this delivery
// took and what is left; no price.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/ui/print_or_retry.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/delivery_note_report.dart';
import '../domain/goods_delivery.dart';
import '../domain/quote_report.dart' show quoteFormatsFor;
import 'invoice_documents.dart';
import 'report_actions.dart';
import 'report_facts_of.dart';
import 'report_layout_actions.dart';
import 'widgets/document_handover_lines.dart' show handoverPrintWords;

/// The way of the goods of [delivery] as its note says it, in the language of [l10n].
@visibleForTesting
DeliveryNoteCarriage deliveryNoteWords(AppLocalizations l10n, GoodsDelivery delivery) => (
  shipTo: handoverPrintWords(l10n, delivery.handover).address,
  carrier: delivery.carriage.carrier.isEmpty ? '' : l10n.deliveryCarrierLine(delivery.carriage.carrier),
  trackingCode: delivery.carriage.trackingCode.isEmpty ? '' : l10n.deliveryTrackingLine(delivery.carriage.trackingCode),
);

/// Prints the note of one delivery of a document.
class DeliveryNotePrint {
  const DeliveryNotePrint(this.context, this.ref);

  final BuildContext context;
  final WidgetRef ref;

  /// Opens [delivery]'s note: quick view, save or share. [source] is the document's number or reference, [customer]
  /// whom the goods went to.
  Future<void> show({
    required GoodsDelivery delivery,
    required List<GoodsLine> goods,
    required List<GoodsDelivery> deliveries,
    required String source,
    required ({String name, String address}) customer,
  }) => printOrRetry(context, 'delivery_note', () async {
    await readDocumentPolicies(ref); // #3742 — the template and rules, read
    if (!context.mounted) return;
    // the note is written in the business's document language and its country's conventions
    final locale = businessDocumentLocale(ref);
    final l10n = l10nForLanguage(locale.language);
    final letterhead = quoteLetterheadOf(ref);
    // the quote's formats: a day and an exact quantity in the business's document language and conventions
    final formats = quoteFormatsFor(
      language: locale.language,
      formatLocale: locale.formatLocale,
      currency: letterhead.currency,
    );
    final data = deliveryNoteReportData(
      delivery,
      goods: goods,
      deliveries: deliveries,
      heading: (
        source: source,
        customer: customer,
        issuedBy: letterhead.name,
        purchaseOrder: '',
        letterhead: {
          'workspace': letterhead.name,
          'workspace_address': letterhead.address,
        },
      ),
      format: (date: formats.date, quantity: formats.quantity),
      carriage: deliveryNoteWords(l10n, delivery),
    );
    final rendered = renderLetterDoc(
      context,
      ref,
      docId: 'delivery_note',
      data: data,
      language: locale.language,
    );
    final title = l10n.reportDocDeliveryNoteTitle(source);
    await runReportActions(
      context,
      ref,
      keyPrefix: 'delivery-note-print',
      logMessage: 'delivery note pdf failed',
      render: () => rendered,
      buildPdf: () async {
        final pdf = await letterPdfOf(
          ref,
          (
            report: rendered,
            title: title,
            layoutXml: letterLayoutXml(ref, docId: 'delivery_note'),
            data: data,
            images: const {},
          ),
          kind: 'delivery_note',
          pageLabel: l10n.invoicePdfPage,
          watermark: developmentMark(context, ref),
        );
        return (
          bytes: pdf.bytes,
          fileName: 'delivery-note-$source-${delivery.id.split('-').first}.pdf',
        );
      },
    );
  });
}

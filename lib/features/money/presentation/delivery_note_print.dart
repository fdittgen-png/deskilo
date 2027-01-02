// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 — a delivery's note printed through the workspace's report system: the `delivery_note` kind, its letter layout
// (the customer in the window) when the letter standard is on, else its bands; quick view, save or share like every
// document. It names the day the goods left and the document they were sold on, each line with what this delivery
// took and what is left; no price.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/files/file_names.dart';
import '../../../core/ui/print_or_retry.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/delivery_facts.dart';
import '../domain/delivery_note_report.dart';
import '../domain/goods_delivery.dart';
import '../domain/quote_report.dart' show quoteFormatsFor;
import '../providers/money_workspace_seam.dart' show currentWorkspaceProvider;
import 'delivered_goods_words.dart';
import 'invoice_documents.dart';
import 'report_actions.dart';
import 'report_facts_of.dart';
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

  /// The answer for goods of which nothing is tracked.
  static Future<DeliveryFacts> _noFacts() async => const DeliveryFacts();

  /// Opens [delivery]'s note: quick view, save or share. [goods] are the document's lines, [source] is its number or reference, [customer]
  /// whom the goods went to, [facts] reads which lots and pieces left: a note is not printed without them when they cannot
  /// be read.
  Future<void> show({
    required GoodsDelivery delivery,
    required DeliveryNoteLines goods,
    required List<GoodsDelivery> deliveries,
    required String source,
    required ({String name, String address}) customer,
    Future<DeliveryFacts> Function() facts = _noFacts,
  }) => printOrRetry(context, 'delivery_note', () async {
    // a delivery does not say whose it is: it was tapped on this business's page
    final business = ref.read(currentWorkspaceProvider).value?.id;
    await readDocumentPolicies(ref); // #3742 — the template and rules, read
    final left = await facts();
    if (!context.mounted) return;
    // the note is written in the business's document language and its country's conventions
    final locale = businessDocumentLocale(ref);
    final l10n = await wordsForThisBusiness(ref, locale.language, of: business);
    if (l10n == null || !context.mounted) return;
    final letterhead = quoteLetterheadOf(ref);
    // the quote's formats: a day and an exact quantity in the business's document language and conventions
    final formats = quoteFormatsFor(
      language: locale.language,
      formatLocale: locale.formatLocale,
      currency: letterhead.currency,
    );
    final format = (date: formats.date, quantity: formats.quantity);
    final wordFormats = (date: formats.date, quantity: (ExactQuantity left) => formats.quantity(left.text));
    final data = deliveryNoteReportData(
      delivery,
      goods: (document: goods, tracked: deliveredGoodsWords(l10n, wordFormats, left, delivery.id), credited: left.credited),
      deliveries: deliveries,
      heading: (
        source: source,
        customer: customer,
        issuedBy: letterhead.name,
        purchaseOrder: '',
        letterhead: letterhead.letterhead,
      ),
      format: format,
      carriage: deliveryNoteWords(l10n, delivery),
    );
    final letter = prepareLetter(
      context,
      ref,
      letter: PrintedLetter(kind: 'delivery_note', title: l10n.reportDocDeliveryNoteTitle(source)),
      data: data,
      language: locale.language,
      pageLabel: l10n.invoicePdfPage,
    );
    await runReportActions(
      context,
      ref,
      keyPrefix: 'delivery-note-print',
      logMessage: 'delivery note pdf failed',
      document: SheetDocument.letter(ref, letter, fileName: paperFileName(l10n.reportDocDeliveryNoteTitle(source), customer: customer.name, day: delivery.deliveredAt)),
    );
  });
}

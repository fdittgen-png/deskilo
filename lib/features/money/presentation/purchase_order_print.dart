// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — a purchase order printed through the workspace's report system:
// the `purchase_order` kind, its letter layout (the supplier in the
// window) when the letter standard is on, else its bands; quick view, save
// or share like every document.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/i18n/money_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/print_or_retry.dart';
import '../domain/invoice_report.dart';
import '../domain/purchase_order.dart';
import '../domain/purchase_order_report.dart';
import '../domain/supplier_contact.dart';
import '../providers/supplier_providers.dart';
import 'invoice_document_locale.dart';
import 'invoice_documents.dart';
import 'report_actions.dart';
import 'report_layout_actions.dart';
import 'screens/money_view_data.dart';
import 'sent_purchase_order.dart';
import 'widgets/purchase_labels.dart';

/// Prints a purchase order of the space.
class PurchaseOrderPrint {
  const PurchaseOrderPrint(this.context, this.ref);

  final BuildContext context;
  final WidgetRef ref;

  DocumentLocale get _locale => businessDocumentLocale(ref);

  /// #4518 -- the supplier's preferred purchasing contact, when the contacts are on and one has an address; a failed read names none.
  Future<SupplierContact?> _contact(String workspaceId, String? supplierId) async {
    if (supplierId == null || !MoneyViewData.gates(ref).supplierContactsOn) return null;
    try {
      final all = await ref.read(supplierContactsAsSentProvider((workspaceId: workspaceId, supplierId: supplierId)).future);
      return all.where((c) => c.preferred && !c.retired).firstOrNull;
    } on Object catch (e, st) {
      TraceLogger.instance.warn('money', 'the preferred contact was not read', error: e, stackTrace: st);
      return null; // the order is written without a contact, as before
    }
  }

  /// The data and the rendered bands of [order] under [letterhead]; null
  /// once the screen is gone.
  Future<({Map<String, Object?> data, InvoiceReport rendered, String title, String contact})?>
  _document(
    String workspaceId,
    PurchaseOrder order,
    ({String name, Map<String, Object?> data}) letterhead,
  ) async {
    await readDocumentPolicies(ref); // #3742 — the template and rules, read
    final suppliers = await ref.read(suppliersAsSentProvider(workspaceId).future);
    if (!context.mounted) return null;
    // #3850 — a supplier has no language: the order is written in the
    // business's document language and its country's conventions, whoever
    // prints it.
    final locale = _locale;
    final contact = await _contact(workspaceId, order.supplierId);
    if (!context.mounted) return null;
    final l10n = l10nForLanguage(locale.language);
    final money = moneyFormat(order.currency, locale: locale.formatLocale);
    final day = DateFormat.yMMMd(locale.language);
    final quantity = NumberFormat.decimalPattern(locale.formatLocale);
    final data = purchaseOrderReportData(
      order,
      supplier: suppliers.where((s) => s.id == order.supplierId).firstOrNull,
      format: (
        money: money.formatMinor,
        date: day.format,
        quantity: quantity.format,
      ),
      issued: (on: ref.read(clockProvider).now(), by: letterhead.name),
      contactName: contact?.name ?? '',
      letterhead: letterhead.data,
    );
    return (
      data: data,
      rendered: renderLetterDoc(
        context,
        ref,
        docId: 'purchase_order',
        data: data,
        language: locale.language,
      ),
      title: l10n.reportDocPurchaseOrderTitle(purchaseOrderNumberText(l10n, order)),
      contact: contact?.name ?? '',
    );
  }

  Future<({Uint8List bytes, String fileName})> _pdf(
    PurchaseOrder order,
    ({Map<String, Object?> data, InvoiceReport rendered, String title, String contact}) doc,
  ) async {
    final pdf = await letterPdfOf(
      ref,
      (
        report: doc.rendered,
        title: doc.title,
        layoutXml: letterLayoutXml(ref, docId: 'purchase_order',
            language: _locale.language, l10n: l10nForLanguage(_locale.language)),
        data: doc.data,
        images: const {},
      ),
      kind: 'purchase_order',
      pageLabel: l10nForLanguage(_locale.language).invoicePdfPage,
      watermark: developmentMark(context, ref),
    );
    return (
      bytes: pdf.bytes,
      fileName: 'purchase-order-${order.reference}.pdf',
    );
  }

  /// Opens [order]'s document under [letterhead] (the space's name and
  /// address): quick view, save or share. [order] is the one a page shows;
  /// the document names the true supplier.
  Future<void> show({
    required String workspaceId,
    required PurchaseOrder order,
    required ({String name, Map<String, Object?> data}) letterhead,
  }) => printOrRetry(context, 'purchase order', () async {
    final sent = await sentPurchaseOrder(ref, workspaceId, order);
    if (!context.mounted) return;
    final doc = await _document(workspaceId, sent, letterhead);
    if (doc == null || !context.mounted) return;
    await runReportActions(
      context,
      ref,
      keyPrefix: 'purchase-order-print',
      logMessage: 'purchase order pdf failed',
      render: () => doc.rendered,
      buildPdf: () => _pdf(sent, doc),
    );
  });

  /// #3307 — what the e-mail carries: the same document, its subject and
  /// a short text in the reader's language; null once the screen is gone.
  /// [order] is the true one ([sentPurchaseOrder]), never a page's.
  Future<PurchaseOrderMail?> mail({
    required String workspaceId,
    required PurchaseOrder order,
    required ({String name, Map<String, Object?> data}) letterhead,
  }) async {
    final l10n = context.l10n;
    final doc = await _document(workspaceId, order, letterhead);
    if (doc == null || !context.mounted) return null;
    final pdf = await _pdf(order, doc);
    final who = doc.contact;
    return (
      subject: doc.title,
      text: who.isEmpty ? l10n.purchaseOrderMailText(purchaseOrderNumberText(l10n, order), letterhead.name) : l10n.purchaseOrderMailTextTo(purchaseOrderNumberText(l10n, order), letterhead.name, who),
      pdfBase64: base64Encode(pdf.bytes),
      fileName: pdf.fileName,
    );
  }
}

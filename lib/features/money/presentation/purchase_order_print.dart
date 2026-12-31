// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3307 — a purchase order printed through the workspace's report system:
// the `purchase_order` kind, its letter layout (the supplier in the
// window) when the letter standard is on, else its bands; quick view, save
// or share like every document.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/i18n/money_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/print_or_retry.dart';
import '../domain/purchase_order.dart';
import '../domain/purchase_order_report.dart';
import '../domain/supplier_contact.dart';
import '../providers/credit_providers.dart' show businessChargesVatProvider;
import '../providers/supplier_providers.dart';
import 'invoice_document_locale.dart';
import 'invoice_documents.dart';
import 'report_actions.dart';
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

  /// The letter of [order] under [letterhead], and whom it is written to; null
  /// once the screen is gone or shows another business.
  Future<({PreparedLetter letter, String contact})?>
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
    final l10n = await wordsForThisBusiness(ref, locale.language, of: workspaceId);
    if (l10n == null || !context.mounted) return null;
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
        priced: (amount, {required gross}) => gross ? l10n.rosterPriceVat(amount) : l10n.purchaseOrderPriceNet(amount),
      ),
      issued: (on: ref.read(clockProvider).now(), by: letterhead.name, chargesVat: ref.read(businessChargesVatProvider)),
      contactName: contact?.name ?? '',
      letterhead: letterhead.data,
    );
    return (
      letter: prepareLetter(
        context,
        ref,
        letter: PrintedLetter(kind: 'purchase_order', title: l10n.reportDocPurchaseOrderTitle(purchaseOrderNumberText(l10n, order))),
        data: data,
        language: locale.language,
        pageLabel: l10n.invoicePdfPage,
      ),
      contact: contact?.name ?? '',
    );
  }

  /// What the file of [order] is called.
  String _fileName(PurchaseOrder order) => 'purchase-order-${order.reference}.pdf';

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
      document: SheetDocument.letter(ref, doc.letter, fileName: _fileName(sent)),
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
    final pdf = await preparedLetterPdf(ref, doc.letter, fileName: _fileName(order));
    final who = doc.contact;
    return (
      subject: doc.letter.title,
      text: who.isEmpty ? l10n.purchaseOrderMailText(purchaseOrderNumberText(l10n, order), letterhead.name) : l10n.purchaseOrderMailTextTo(purchaseOrderNumberText(l10n, order), letterhead.name, who),
      pdfBase64: base64Encode(pdf.bytes),
      fileName: pdf.fileName,
    );
  }
}

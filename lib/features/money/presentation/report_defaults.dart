// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Shipped localized report templates. Legal facts come from the qualified
// data projection; a layout alone is not evidence of country compliance.
//
// #4718 -- each document's shipped bands live in their own file beside this one (the invoice, the reminders, the
// per-member letters, the trading, books, batch and statement documents); this file picks one per kind, offers the
// presets, and keeps the names the tests read.
import 'package:meta/meta.dart';

import '../../../l10n/app_localizations.dart';
import '../domain/analytics_report_bands.dart';
import '../domain/configuration_report_bands.dart';
import '../domain/invoice_pdf_template.dart';
import '../domain/report_kind.dart';
import 'professional_report_bands.dart';
// The three #671 documents (CoA preview, badge sheet, space codes) live
// in their own file; they are re-exported so every caller keeps
// resolving document defaults from one import.
import 'report_defaults_batch.dart';
import 'report_defaults_books.dart';
import 'report_defaults_customer_statement.dart';
import 'report_defaults_invoice.dart';
import 'report_defaults_letters.dart';
import 'report_defaults_reminder.dart';
import 'report_defaults_trading.dart';
import 'report_preset_style.dart';
import 'vat_declaration_report_defaults.dart';

export 'report_defaults_batch.dart';
// The preview fixture is a different concern from the shipped templates
// — sample text, never live data — and lives on its own.
export 'report_sample_data.dart';

/// The built-in invoice layout as editable bands — the CLASSIC preset,
/// legally complete (#480).
@visibleForTesting
InvoicePdfTemplate defaultInvoiceTemplate(AppLocalizations l10n) {
  final classic = invoicePresetBands(l10n, ReportPresetStyle.classic);
  return InvoicePdfTemplate(
    header: classic.header,
    body: classic.body,
    footer: classic.footer,
  );
}

/// The shipped letter for reminder [level] (1-based) — the CLASSIC
/// preset: level 1 is the friendly Zahlungserinnerung, higher levels
/// read firmer and carry the level number. All content is template
/// language over the reminder data — the owner edits any level
/// independently in the report editor.
@visibleForTesting
ReportBands defaultReminderBands(int level, AppLocalizations l10n) =>
    reminderPresetBands(level, l10n, ReportPresetStyle.classic);

/// The CONSUMPTION REPORT (#873): what the month's participation paid
/// for, what was actually consumed, what is left or exceeded — and the
/// records behind the numbers. Sent to the member at month end.
@visibleForTesting
ReportBands defaultUsageBands(AppLocalizations l10n) => usageReportBands(l10n);

/// The VAT REPORT (#878): every position of the period by rate, the
/// subtotals per rate and category, the period totals — what the
/// accountant reconciles against the declaration boxes.
@visibleForTesting
ReportBands defaultVatBands(AppLocalizations l10n) => vatReportBands(l10n);

/// One ready-made report the owner can pick and then extend (#474).
class ReportPreset {
  const ReportPreset({
    required this.id,
    required this.name,
    required this.bands,
  });

  final String id;
  final String name;
  final ReportBands bands;
}

/// Presets for a STRING document id (#476/#480): 'invoice', 'proforma',
/// 'statement', or 'rN' for reminder level N. Proforma shares the
/// invoice presets (its `{% if proforma %}` branches flip the title).
/// Every document offers the same four: Classic · Simple · Verbose ·
/// Formal.
List<ReportPreset> presetsForDoc(String docId, AppLocalizations l10n) {
  // #1154 — the kind registry decides what [docId] is; the old ladder
  // read anything it did not know as a reminder level (#864's finding,
  // surviving here). An unknown id now gets EMPTY bands, which the
  // designer shows as such, instead of silently editing reminder 1.
  final kind = reportKindById(docId, reminderLevels: kMaxReminderLevels);
  ReportBands bands(ReportPresetStyle style) => switch (kind?.slot) {
        ReportRootSlot() || ReportProformaSlot() =>
          invoicePresetBands(l10n, style),
        ReportStatementSlot() => statementPresetBands(l10n, style),
        // #494 — the further documents share the letter shape.
        ReportDocSlot(key: 'agreement') => simpleDocPresetBands(
            l10n, style, agreementTitle,
            subtitle: '{{ member }}', content: agreementRows(l10n)),
        ReportDocSlot(key: 'payments') => defaultPaymentsBands(l10n),
        ReportDocSlot(key: 'usage') => defaultUsageBands(l10n),
        ReportDocSlot(key: 'workspace') => defaultWorkspaceBands(l10n),
        // One shipped layout each. These documents are structural — a
        // chart, a grid of cards, a table — so the presets that make
        // sense for an invoice (Classic / Formal letter) would only
        // offer ways to break them.
        ReportDocSlot() => defaultBandsForDoc(docId, l10n),
        ReportReminderSlot(:final level) =>
          reminderPresetBands(level, l10n, style),
        null => ReportBands.empty,
      };

  return [
    if (kind != null)
      ReportPreset(
        id: 'professional',
        name: l10n.reportPresetProfessional,
        bands: defaultBandsForDoc(docId, l10n),
      ),
    for (final style in ReportPresetStyle.values)
      ReportPreset(id: style.name, name: reportPresetName(style, l10n), bands: bands(style)),
  ];
}

/// The default bands for a STRING document id (#476) — what Reset
/// inserts and what an uncustomized document renders with.
ReportBands defaultBandsForDoc(String docId, AppLocalizations l10n) {
  final kind = reportKindById(docId, reminderLevels: kMaxReminderLevels);
  if (kind == null) return ReportBands.empty;
  return professionalReportBands(kind: kind, content: _completeBandsForDoc(docId, l10n), l10n: l10n);
}

ReportBands _completeBandsForDoc(String docId, AppLocalizations l10n) =>
    switch (reportKindById(docId, reminderLevels: kMaxReminderLevels)?.slot) {
      ReportRootSlot() || ReportProformaSlot() => defaultInvoiceTemplate(l10n).invoiceBands,
      ReportStatementSlot() => defaultStatementBands(l10n),
      ReportDocSlot(key: 'agreement') => defaultAgreementBands(l10n),
      ReportDocSlot(key: 'payments') => defaultPaymentsBands(l10n),
      ReportDocSlot(key: 'usage') => defaultUsageBands(l10n),
      ReportDocSlot(key: 'workspace') => defaultWorkspaceBands(l10n),
      ReportDocSlot(key: 'status') => defaultStatusBands(l10n),
      ReportDocSlot(key: 'purchase_order' || 'quote' || 'order' || 'delivery_note' || 'stock_expiry' || 'till_receipt' || 'till_day_report') => tradingDocumentBands(docId, l10n),
      ReportDocSlot(key: 'customer_statement' || 'customer_statement_period') => customerStatementBandsFor(l10n, docId),
      ReportDocSlot(key: 'bi_analytics') => analyticsReportBands(l10n.biPdfTitle),
      ReportDocSlot(key: 'workspace_configuration') => configurationReportBands(l10n.workspaceConfigPdfTitle),
      ReportDocSlot(key: 'vat_declaration') => vatDeclarationBandsOf(l10n),
      ReportDocSlot(key: 'vat') => defaultVatBands(l10n),
      ReportDocSlot(key: 'coa') => defaultCoaBands(l10n),
      ReportDocSlot(key: 'bank_reconciliation') => bankReconciliationBands(l10n),
      ReportDocSlot(key: 'general_ledger' || 'trial_balance' || 'journals') => bookReportBands(l10n, docId),
      ReportDocSlot(key: 'badges') => defaultBadgeSheetBands(l10n),
      ReportDocSlot(key: 'space_codes') => defaultSpaceCodesBands(l10n),
      // A doc the registry knows but this ladder does not is a bug to
      // hear about, not a reminder to render.
      ReportDocSlot(:final key) => throw StateError('no default bands for report kind $key'),
      ReportReminderSlot(:final level) => defaultReminderBands(level, l10n),
      // #1154 — an unknown id used to fall through to reminder level 1.
      null => ReportBands.empty,
    };

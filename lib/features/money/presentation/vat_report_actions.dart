// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #878 — the VAT report as user actions: the period's positions as the
// letter (quick view / save / share, through the workspace template
// like every document) and as the accountant's CSV.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:deskilo_tax_reference/deskilo_tax_reference.dart';
import 'package:deskilo_vat_declaration/deskilo_vat_declaration.dart' show vatAbroadCategory;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_snack.dart';
import '../../../core/ui/print_or_retry.dart';
import '../../workspace/providers/workspace_providers.dart';
import '../domain/report_data.dart';
import '../domain/seller_address.dart';
import '../domain/vat_report.dart';
import '../providers/money_providers.dart';
import 'invoice_actions.dart';
import 'invoice_documents.dart';
import 'report_actions.dart';
import 'report_strings_l10n.dart';
import 'vat_tax_point_labels.dart';

/// #2355 — the basis a space declares on: its [country]'s tax point, or
/// the option its owner chose in [invoiceLegal].
VatTaxPointBasis workspaceTaxPointBasis(
  Map<dynamic, dynamic> invoiceLegal,
  String country, {
  required TaxReferenceSet reference,
}) => taxPointBasisOf(
  InvoiceLegal.fromJson(invoiceLegal),
  country,
  reference: reference,
);

/// The period's report from the invoices already loaded for the hub.
Future<VatReport> _loadVatReport(
  WidgetRef ref, {
  required DateTime start,
  required DateTime end,
  required TaxReferenceSet reference,
  required DateTime Function(DateTime instant) dayOf,
}) async {
  final workspace = ref.read(currentWorkspaceProvider).value;
  // #1076 — awaited, not read synchronously: `.value` is null until
  // the provider resolves, and a cash-basis report built on a cold
  // screen would then carry no payments at all.
  final matches = await ref.read(invoiceMatchesProvider.future);
  final invoices = await ref.read(invoicesProvider.future);
  // #2355 — the period holds the tax points that fall inside it, on the
  // basis the declaration uses: the same engine, the same payments.
  return ref.read(vatDeclarationCommandProvider).report(
        reference: reference,
        dayOf: dayOf,
        workspaceId: workspace?.id ?? '',
        invoices: invoices,
        start: start,
        end: end,
        zeroCategory: vatRegimeFromWire(workspace?.vatRegime ?? 'not_subject')
            .taxCategoryCode,
        // #1076 — the report ALLOCATES a settlement's payments to the
        // sources that carry the VAT.
        matches: matches,
        basis: workspaceTaxPointBasis(
          workspace?.invoiceLegal ?? const {},
          workspace?.countryCode ?? '',
          reference: reference,
        ),
      );
}

/// The [category] of a VAT report as it is printed: the code of the norm. The word of the return for work on buildings abroad is no
/// code; the sentence under the basis of the report says it in the reader's language.
String _printedCategory(String category) => category == vatAbroadCategory ? '' : category;

/// The Liquid data of the VAT report — the same legal mentions and
/// workspace identity every letter carries, plus the positions.
Map<String, Object?> _vatReportData(
  BuildContext context,
  WidgetRef ref,
  VatReport report,
  TaxReferenceSet reference,
) {
  final l10n = context.l10n;
  final workspace = ref.read(currentWorkspaceProvider).value;
  final currency = moneyFormat(requireCurrency(workspace?.currencyCode, where: 'VAT report'), locale: appFormatOf(context).locale);
  final locale = Localizations.maybeLocaleOf(context)?.toString();
  final dateFormat = DateFormat.yMMMd(locale);
  final rate = appFormatOf(context).ratePercent;
  final periodLabel = '${dateFormat.format(report.periodStart)} – '
      '${dateFormat.format(report.periodEnd)}';
  return <String, Object?>{
    'workspace': workspace?.name ?? '',
    'workspace_address': sellerAddressOf(workspace: workspace),
    'member': '',
    'number': '',
    'period': periodLabel,
    'issued': dateFormat.format(ref.read(clockProvider).now()),
    'issued_by': workspace?.name ?? '',
    'replaces': '',
    'total': currency.formatMinor(report.grossCents),
    'charges': '',
    'payments': '',
    'net_total': currency.formatMinor(report.netCents),
    'vat_total': currency.formatMinor(report.vatCents),
    'voided': false,
    'proforma': false,
    'copy': false,
    'has_vat': report.vatCents > 0,
    'lines': const <Map<String, Object?>>[],
    'vat': const <Map<String, Object?>>[],
    'vat_period': periodLabel,
    // #896/#2355 — the reader must know WHICH dates this period holds:
    // what was paid inside it, issued inside it, or performed inside it.
    'vat_basis_note':
        vatTaxPointBasisNote(
            l10n,
            workspaceTaxPointBasis(
              workspace?.invoiceLegal ?? const {},
              workspace?.countryCode ?? '',
              reference: reference,
            ),
            goodsApart: vatGoodsTaxPoint(workspace?.countryCode ?? '',
                asOf: isoDay(report.periodEnd), reference: reference) != null) +
        (report.abroadNetCents == 0
            ? ''
            : ' ${vatWords(l10n).vatDeclAbroad(currency.formatMinor(report.abroadNetCents))}'),
    'vat_period_net': currency.formatMinor(report.netCents),
    'vat_period_vat': currency.formatMinor(report.vatCents),
    'vat_period_gross': currency.formatMinor(report.grossCents),
    'vat_positions': [
      for (final p in report.positions)
        {
          'number': p.number,
          'date': dateFormat.format(p.issuedAt),
          'customer': p.customer,
          'rate': rate(p.percent),
          'category': _printedCategory(p.category),
          'net': currency.formatMinor(p.netCents),
          'vat': currency.formatMinor(p.vatCents),
          'gross': currency.formatMinor(p.grossCents),
          'reverses': p.reversesNumber,
        },
    ],
    'vat_rate_totals': [
      for (final t in report.rateTotals)
        {
          'rate': rate(t.percent),
          'category': _printedCategory(t.category),
          'count': '${t.documentCount}',
          'net': currency.formatMinor(t.netCents),
          'vat': currency.formatMinor(t.vatCents),
          'gross': currency.formatMinor(t.grossCents),
        },
    ],
    ...legalMentionData(reportStringsOf(l10n, formatLocale: appFormatOf(context).locale), workspace,
        reference: reference, asOf: isoDay(ref.read(clockProvider).now())),
  };
}

String _stem(VatReport report) {
  return 'vat-report-${ymd(report.periodStart)}-${ymd(report.periodEnd)}';
}

/// The letter: quick view / save / share.
Future<void> showVatReport(
  BuildContext context,
  WidgetRef ref, {
  required DateTime start,
  required DateTime end,
}) =>
    // #3742 — a source that did not answer ends in the message with Retry.
    printOrRetry(context, 'vat report', () async {
    final l10n = context.l10n;
    // Read once, here: everything below states this reference, even if the
    // context goes away while the report loads.
    final reference = workspaceTaxReference(ref);
    final dayOf = readyWorkspaceDayOf(ref);
    if (reference == null || dayOf == null) {
      AppSnack.error(context, l10n.workspaceTaxContextNotReady);
      return;
    }
    final report = await _loadVatReport(
      ref,
      start: start,
      end: end,
      reference: reference,
      dayOf: dayOf,
    );
    // #3742 — the owner's template, read: never an empty one.
    await readDocumentPolicies(ref);
    if (!context.mounted) return;
    final data = _vatReportData(context, ref, report, reference);
    final letter = prepareLetter(context, ref,
        letter: PrintedLetter(kind: 'vat', title: l10n.reportDocVat), data: data);
    await runReportActions(
      context,
      ref,
      keyPrefix: 'vat-report',
      logMessage: 'vat report pdf failed',
      document: SheetDocument.letter(ref, letter, fileName: '${_stem(report)}.pdf'),
    );
    });

/// The accountant's CSV, saved like every export.
Future<void> saveVatReportCsv(
  BuildContext context,
  WidgetRef ref, {
  required DateTime start,
  required DateTime end,
}) async {
  final reference = workspaceTaxReference(ref);
  final dayOf = readyWorkspaceDayOf(ref);
  if (reference == null || dayOf == null) {
    AppSnack.error(context, context.l10n.workspaceTaxContextNotReady);
    return;
  }
  // An export is never in a currency nobody chose (#2488): no workspace, no file.
  final currency = ref.read(currentWorkspaceProvider).value?.currencyCode;
  if (currency == null) return;
  final report = await _loadVatReport(
    ref,
    start: start,
    end: end,
    reference: reference,
    dayOf: dayOf,
  );
  if (!context.mounted) return;
  final csv = vatReportCsv(report, currency: currency);
  await savePdfToDownloads(context, ref,
      bytes: Uint8List.fromList(utf8.encode(csv)),
      fileName: '${_stem(report)}.csv');
}

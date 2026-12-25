// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The cell of the country coverage (`countryCoverage`) where the owner decides and where the operation
// runs: its status, why, and what to do next. One sentence per operation, the same on the VAT returns, in setup, in
// Add house, in the connector settings, at the till and beside e-invoice sending. It informs; it never disables
// anything (a missing writer leaves reservations alone) and an unknown obligation never reads as optional.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show EInvoiceFormat;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/country_names.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../l10n/app_localizations.dart';
import '../../application/jurisdiction/installed_coverage.dart';
import '../../domain/einvoice_providers.dart';
import '../../providers/money_workspace_seam.dart';
import 'einvoice_provider_section.dart' show eInvoiceProviderName;

/// The cells a country choice shows (setup's country step, Add house): the operations whose reason decides whether
/// the country can be run from here. The till is left out: its cell needs the server's registry answer, which a
/// country not yet chosen has none of, and showing "unknown" there would only repeat the till's own panel.
const setupCoverageOperations = [
  CoverageOperation.vatFiling,
  CoverageOperation.einvoiceGeneration,
  CoverageOperation.einvoiceTransmission,
];

/// The sentence for [coverage]'s VAT filing: its status, the reason, the next action.
String vatFilingCoverageText(AppLocalizations l10n, CountryCoverage coverage) {
  final cell = coverage[CoverageOperation.vatFiling];
  final country = localizedCountryName(l10n, coverage.country);
  return switch (cell.status) {
    CoverageStatus.notApplicable => l10n.coverageVatFilingNotApplicable(
      country,
    ),
    CoverageStatus.unknown => l10n.coverageVatFilingUnknown(country),
    CoverageStatus.unavailable => l10n.coverageVatFilingUnavailable(country),
    CoverageStatus.needsSetup => l10n.coverageVatFilingNeedsSetup(country),
    CoverageStatus.testOnly => l10n.coverageVatFilingTestOnly,
    CoverageStatus.qualified => l10n.coverageVatFilingQualified,
    CoverageStatus.stale => l10n.coverageVatFilingStale,
    CoverageStatus.catalogueOnly => l10n.coverageVatFilingCatalogueOnly(
      country,
    ),
  };
}

/// The operation's name as the generic sentences start with it. VAT filing has none: its own sentences, which say
/// where the return goes, are read through [vatFilingCoverageText] instead.
String _operationName(AppLocalizations l10n, CoverageOperation op) =>
    switch (op) {
      CoverageOperation.vatFiling => '',
      CoverageOperation.einvoiceGeneration => l10n.coverageOpEinvoiceGeneration,
      CoverageOperation.einvoiceTransmission =>
        l10n.coverageOpEinvoiceTransmission,
      CoverageOperation.counterSale => l10n.coverageOpCounterSale,
      CoverageOperation.fiscalCounterSale => l10n.coverageOpFiscalCounterSale,
      CoverageOperation.banking => l10n.coverageOpBanking,
      CoverageOperation.documentFormat => l10n.coverageOpDocumentFormat,
      CoverageOperation.accountingExport => l10n.coverageOpAccountingExport,
      CoverageOperation.archive => l10n.coverageOpArchive,
      CoverageOperation.holidays => l10n.coverageOpHolidays,
      CoverageOperation.payments => l10n.coverageOpPayments,
    };

/// The formats of an e-invoice as the trade names them: proper names, the same in every language.
const Map<EInvoiceFormat, String> _formatNames = {
  EInvoiceFormat.facturX: 'Factur-X',
  EInvoiceFormat.en16931Ubl: 'EN 16931, UBL',
  EInvoiceFormat.en16931Cii: 'EN 16931, CII',
  EInvoiceFormat.peppolBis: 'Peppol BIS',
  EInvoiceFormat.xrechnung: 'XRechnung',
  EInvoiceFormat.ciusRo: 'CIUS-RO',
  EInvoiceFormat.fatturaPa: 'FatturaPA',
  EInvoiceFormat.ksefFa3: 'KSeF FA(3)',
  EInvoiceFormat.verifactu: 'Verifactu',
};

/// What a cell rests on, in words: the connector by its name (the cell's detail starts with its stored name), the
/// format of an e-invoice by the name the trade gives it, the till rules, or the detail as the model gives it.
String _subject(AppLocalizations l10n, CoverageOperation op, String detail) =>
    switch (op) {
      // The model's detail for a connector is its stored name, followed for Peppol by the mandate's first day in plain
      // English; only the name is shown, translated, so no untranslated fragment reaches the sentence.
      CoverageOperation.einvoiceTransmission => eInvoiceProviderName(
        l10n,
        EInvoiceProvider.fromWire(detail.split(',').first.trim()),
      ),
      // A record of its acceptance may follow the format in the detail; the name alone is shown, as for a connector.
      CoverageOperation.einvoiceGeneration =>
        _formatNames[EInvoiceFormat.values.asNameMap()[detail.split(',').first.trim()]] ?? detail,
      CoverageOperation.counterSale || CoverageOperation.fiscalCounterSale =>
        l10n.coverageSubjectCounterRegistry,
      _ => detail,
    };

/// The sentence for [op] of [coverage]: its status, the reason, the next action. Every screen that shows a cell
/// reads it here, so the same cell never reads two ways.
@visibleForTesting
String coverageText(
  AppLocalizations l10n,
  CountryCoverage coverage,
  CoverageOperation op,
) {
  if (op == CoverageOperation.vatFiling) {
    return vatFilingCoverageText(l10n, coverage);
  }
  final cell = coverage[op];
  final operation = _operationName(l10n, op);
  final country = localizedCountryName(l10n, coverage.country);
  final subject = _subject(l10n, op, cell.detail);
  return switch (cell.status) {
    CoverageStatus.notApplicable => l10n.coverageNotApplicable(
      operation,
      country,
    ),
    CoverageStatus.unknown => l10n.coverageUnknown(operation, country),
    CoverageStatus.unavailable => l10n.coverageUnavailable(operation, country),
    CoverageStatus.needsSetup => l10n.coverageNeedsSetup(operation, subject),
    CoverageStatus.testOnly => l10n.coverageTestOnly(operation, subject),
    CoverageStatus.qualified => l10n.coverageQualified(operation, subject),
    CoverageStatus.stale => l10n.coverageStale(operation, subject),
    CoverageStatus.catalogueOnly => l10n.coverageCatalogueOnly(
      operation,
      country,
    ),
  };
}

/// Whether [status] leaves nothing for the owner to do, so its notice informs rather than warns. Unknown is not
/// settled: an obligation nobody can confirm is shown as a warning, never as optional.
bool coverageSettled(CoverageStatus status) =>
    status == CoverageStatus.testOnly ||
    status == CoverageStatus.qualified ||
    status == CoverageStatus.notApplicable;

/// One operation's cell of [coverage] as a banner, keyed `coverage-<operation>-<status>`. Used directly where the
/// caller already holds the coverage (the till, the e-invoice sheet), through [CountryCoverageNotices] elsewhere.
class CoverageNotice extends StatelessWidget {
  const CoverageNotice({
    super.key,
    required this.coverage,
    required this.operation,
    this.beforeTheChoice = false,
  });

  final CountryCoverage coverage;
  final CoverageOperation operation;

  /// The country is still being chosen: nothing has gone wrong, so the notice informs whatever the status is.
  final bool beforeTheChoice;

  @override
  Widget build(BuildContext context) {
    final status = coverage[operation].status;
    final informs = beforeTheChoice || coverageSettled(status);
    return InlineBanner(
      key: ValueKey('coverage-${operation.name}-${status.name}'),
      icon: informs ? Icons.info_outline : Icons.report_outlined,
      severity: informs
          ? InlineBannerSeverity.info
          : InlineBannerSeverity.error,
      text: coverageText(context.l10n, coverage, operation),
    );
  }
}

/// [country]'s coverage in this build, over the workspace's own tax reference resolved to today; null for no country, or
/// while that reference is not ready, so that nobody shows a cell computed on a guessed one. Watched, so the caller
/// draws again once the reference is there.
CountryCoverage? watchCountryCoverage(
  WidgetRef ref,
  String country, {
  CoverageEvidence evidence = const CoverageEvidence(),
}) {
  final reference = ref.watch(readyWorkspaceContextProvider)?.taxReference.set;
  if (reference == null || country.trim().isEmpty) return null;
  final day = ref.watch(clockProvider).now().toIso8601String().substring(0, 10);
  return installedCountryCoverage(country, reference.on(day), evidence: evidence);
}

/// The cells of [operations] for [country] in this build, over the workspace's own tax reference resolved to today:
/// what setup, Add house and the connector settings show beside the choice they ask for. Draws nothing while that
/// reference is not ready, or for no country, rather than a cell computed on a guessed reference.
class CountryCoverageNotices extends ConsumerWidget {
  const CountryCoverageNotices({
    super.key,
    required this.country,
    required this.operations,
    this.evidence = const CoverageEvidence(),
    this.beforeTheChoice = false,
  });

  final String country;
  final List<CoverageOperation> operations;
  final CoverageEvidence evidence;

  /// See [CoverageNotice.beforeTheChoice].
  final bool beforeTheChoice;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final coverage = watchCountryCoverage(ref, country, evidence: evidence);
    if (coverage == null || operations.isEmpty) return const SizedBox.shrink();
    return Column(
      key: ValueKey('coverage-notices-${coverage.country}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, op) in operations.indexed) ...[
          if (i > 0) const FormGap.small(),
          CoverageNotice(coverage: coverage, operation: op, beforeTheChoice: beforeTheChoice),
        ],
      ],
    );
  }
}

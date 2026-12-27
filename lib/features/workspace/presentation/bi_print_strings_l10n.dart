// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The one place a report printout's words and formats are read out of the
// catalogue: the preview, the PDF and the data files' titles all take them
// from here, so no builder reaches into the ARB itself.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/files/file_names.dart';
import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/l10n/project_time_labels.dart';
import '../../../core/text/collation.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/bi_query.dart';
import '../domain/bi_report_definition.dart';
import '../domain/bi_report_print.dart';
import '../domain/bi_report_snapshot.dart';
import '../domain/kpi_contract.dart';
import '../domain/kpi_sessions.dart';
import '../domain/kpi_unit.dart';
import '../providers/bi_providers.dart' show biLevelNames;
import '../providers/operation_context_providers.dart';
import 'session_sales_words.dart';
import 'widgets/bi_module_section.dart' show biModuleViews;
import 'widgets/bi_session_views.dart' show sessionNoneText, sessionPartName;
import 'widgets/bi_toolbar.dart' show biDimensionName, biPeriodLabel;

/// The words and formats of a printout for the reader of [context], times
/// on the clock of the workspace's captured calendar (UTC while none is
/// captured, never the device's).
BiPrintStrings biPrintStringsFor(BuildContext context, WidgetRef ref) {
  final calendar = ref.read(workspaceContextProvider).value?.calendar;
  return biPrintStringsOf(
    context.l10n,
    Localizations.localeOf(context).toString(),
    wall: calendar?.wall ?? (at) => at.toUtc(),
    format: appFormatOf(context),
    levels: biLevelNames(ref),
  );
}

/// The words and formats of a printout in [locale]; [wall] gives an instant
/// as the workspace's clock reads it, and [format] carries the reader's own
/// clock preference (12-hour in a 24-hour locale reads 12-hour here too).
/// [levels] names the levels a filter may stand on, by id.
@visibleForTesting
BiPrintStrings biPrintStringsOf(
  AppLocalizations l10n,
  String locale, {
  required DateTime Function(DateTime instant) wall,
  required AppFormat format,
  Map<String, String> levels = const {},
}) =>
    BiPrintStrings(
      workspace: l10n.biPrintWorkspace,
      report: l10n.biPrintReport,
      revision: (r) => l10n.biPrintRevision('$r'),
      unsaved: l10n.biPrintUnsaved,
      period: l10n.biPrintPeriod,
      dateBasis: l10n.biPrintDateBasis,
      figures: l10n.biPrintFigures,
      currency: l10n.biPrintCurrency,
      filters: l10n.refFilterMore,
      noFilters: l10n.biPrintNoFilters,
      computed: l10n.biPrintComputed,
      snapshot: l10n.biPrintSnapshot,
      complete: l10n.biPrintComplete,
      partial: l10n.biPrintPartial,
      management: l10n.biPrintManagement,
      leftOut: (reason) => switch (reason) {
        BiLeftOutReason.notInWeeks => l10n.biPrintLeftOutWeek,
        BiLeftOutReason.grouped => l10n.biPrintLeftOutGrouped,
        BiLeftOutReason.notExportable || BiLeftOutReason.unsupportedScope => l10n.biPrintLeftOut,
      },
      notGrouped: (dimension) => l10n.biExportNotGrouped(biDimensionName(l10n, dimension)),
      unknown: l10n.biPrintUnknown,
      qualifiedMark: l10n.biPrintQualified,
      failedMark: l10n.biPrintFailed,
      columns: [
        l10n.biPrintColPeriod,
        l10n.biPrintColValue,
        l10n.biPrintColBasis,
        l10n.biPrintColStatus,
      ],
      formats: BiPrintFormats(
        value: (f) => biSnapshotValueText(f, locale),
        number: (n) => NumberFormat.decimalPattern(locale).format(n),
        periodName: (p) => biPeriodLabel(p, l10n, locale),
        metricTitle: (id) => biMetricTitle(l10n, id),
        dateTime: (at) {
          final w = wall(at);
          return '${DateFormat.yMMMd(locale).format(w)}, ${format.wallTime(w)}';
        },
        dateBasis: (b) => _basis(l10n, b),
        coverage: (c) => _coverage(l10n, c),
        filter: (f, {name}) =>
            '${biDimensionName(l10n, f.dimension)} '
            '${f.positive ? '=' : '≠'} ${_filterValue(l10n, locale, f, name, levels)}',
        none: (f) => _noneText(l10n, f),
        beside: (f) => _besideText(l10n, locale, f),
      ),
    );

/// What a filter admits, in words: [name] when the answer told it, else the level's name in [levels] or the app's own word
/// for a day, an hour or a rest. An id of a level, a service, a room or a teacher is never written.
String _filterValue(AppLocalizations l10n, String locale, BiReportFilter f, String? name, Map<String, String> levels) {
  final dimension = SessionKpiDimension.values.asNameMap()[f.dimension];
  final known = [for (final v in f.values) ?(dimension == null ? levels[v] : sessionPartName(dimension, v, l10n, locale))];
  return name ?? (known.length == f.values.length ? known.join(', ') : l10n.biExportScopeUnnamed);
}

/// Why a figure of the classes has no number, as far as a reader may know it.
String _noneText(AppLocalizations l10n, BiSnapshotFigure f) =>
    f.withheld ? l10n.biSessionsFewCustomers : sessionNoneText(l10n, f.metric.id, f.measure);

/// What of an invoiced amount no class has used, as the card of the page says it: each only where there is some.
List<String> _besideText(AppLocalizations l10n, String locale, BiSnapshotFigure f) {
  final beside = f.beside;
  if (beside == null) return const [];
  String amount(int minor) => MoneyFormat(f.currency, locale: locale).formatMinor(minor);
  return [
    if (beside.notUsed != 0) l10n.sessionSalesNotUsed(amount(beside.notUsed)),
    if (beside.notAllocated != 0) l10n.sessionSalesMembership(amount(beside.notAllocated)),
  ];
}

/// The period as a file name writes it: a week with its first and last day in the reader's words, everything else in its
/// address form.
String biPeriodFileName(BiPeriod p, AppLocalizations l10n, String locale) =>
    p.grain == BiGrain.week ? safeFileSlug(foldForSearch(biPeriodLabel(p, l10n, locale))) : p.wire;

/// A metric's title in the reader's language; its id when the app has no
/// words for it.
String biMetricTitle(AppLocalizations l10n, String id) =>
    biModuleViews[id]?.title(l10n) ??
    sessionSalesWords(l10n, id)?.title ??
    id;

/// A figure's value in its unit: a share as a percentage, an amount in its
/// own currency (never a default one).
@visibleForTesting
String biSnapshotValueText(BiSnapshotFigure f, String locale) {
  final v = f.value;
  if (v == null) return '—';
  return switch (KpiUnit.fromWire(f.metric.unit)) {
    KpiUnit.percent => NumberFormat.decimalPercentPattern(
      locale: locale,
      decimalDigits: 1,
    ).format(v),
    KpiUnit.currencyMinor when f.currency.isNotEmpty => MoneyFormat(
      f.currency,
      locale: locale,
    ).formatMinor(v.toInt()),
    KpiUnit.minutes => projectTimeCell(v, locale),
    _ => NumberFormat.decimalPattern(locale).format(v),
  };
}

String _basis(AppLocalizations l10n, KpiDateBasis b) => switch (b) {
  KpiDateBasis.reservationTime => l10n.biBasisReservationTime,
  KpiDateBasis.sessionTime => l10n.biBasisSessionTime,
  KpiDateBasis.invoiceMonth => l10n.biBasisInvoiceMonth,
  KpiDateBasis.paymentMatchedAt => l10n.biBasisPaymentMatchedAt,
  KpiDateBasis.paymentReportedPaid => l10n.biBasisPaymentReportedPaid,
  KpiDateBasis.documentDate => l10n.biBasisDocumentDate,
  KpiDateBasis.occurrenceDue => l10n.biBasisOccurrenceDue,
  KpiDateBasis.invoiceDue => l10n.biBasisInvoiceDue,
  KpiDateBasis.payableDue => l10n.biBasisPayableDue,
  KpiDateBasis.bookValuePeriod => l10n.biBasisBookValuePeriod,
  KpiDateBasis.periodEnd => l10n.biBasisPeriodEnd,
  KpiDateBasis.currentState => l10n.biBasisCurrentState,
  KpiDateBasis.bankBookingDate => l10n.biBasisBankBookingDate,
  KpiDateBasis.workDay => l10n.biBasisWorkDay,
  KpiDateBasis.invoiceMonthAndWorkDay => l10n.biBasisInvoiceAndWorkDay,
};

String _coverage(AppLocalizations l10n, KpiCoverage c) => switch (c) {
  KpiCoverage.recordedHistory => l10n.biCoverageRecordedHistory,
  KpiCoverage.currentRecords => l10n.biCoverageCurrentRecords,
  KpiCoverage.confirmedValues => l10n.biCoverageConfirmedValues,
  KpiCoverage.currentStateOnly => l10n.biCoverageCurrentStateOnly,
  KpiCoverage.statementPeriods => l10n.biCoverageStatementPeriods,
};

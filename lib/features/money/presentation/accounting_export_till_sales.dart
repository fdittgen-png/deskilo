// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sales at the till an accounting export leaves out: which periods its files cover, and the same words in the folder
// for the accountant.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/i18n/app_format.dart' show DateShape;
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/workspace_time.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../l10n/app_localizations.dart';
import '../application/generic_journal_export.dart' show localBookOf;
import '../domain/accounting_format.dart';
import '../providers/book_profile_providers.dart';
import '../providers/fr_report_providers.dart';
import '../providers/money_workspace_seam.dart';
import '../providers/till_sales_left_out_providers.dart';
import 'export_without_invoices.dart';
import 'widgets/accounting_export_sheet.dart' show accountingFormatName;
import 'widgets/till_in_return_section.dart';
import 'widgets/till_sales_left_out_section.dart';

/// The file in the accountant's folder that says which sales at the till are not in it.
const String tillSalesFileName = 'till-sales.txt';

/// The line for the calendar [year], which every file covers. Where the business keeps a book, the files written from it
/// hold the closed days of the till and those written from the documents hold none of its sales, so each of the two has
/// its line; a third one is for the book's own year or issuer, where that is another period or not the whole business.
class ExportTillSales extends ConsumerWidget {
  const ExportTillSales({
    required this.workspaceId,
    required this.year,
    required this.invoices,
    required this.formats,
    this.lastTillSale,
    super.key,
  });

  final String workspaceId;
  final int year;

  /// The files offered: each is written from the books or from the documents.
  final List<AccountingFormat> formats;

  /// The documents exported: the book's year is the one that holds the latest of them.
  final List<Invoice> invoices;

  /// The last day the till sold on, where that is known.
  final DateTime? lastTillSale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sites = ref.watch(sitesProvider).settled ?? const []; // empty-ok: only names the issuer of the second line
    final book = featureOn(ref.watch(enabledFeatureKeysProvider), accountingBookKey, byDefault: false);
    final profiles = book ? ref.watch(bookProfilesProvider).settled : null;
    final local = localBookOf(profiles ?? const [], year); // empty-ok: a book not read yet adds its line when it is
    final own = local == null ? null : bookYearOf(local, exportLastDay(invoices, lastTillSale) ?? DateTime(year, 12, 31));
    final whole = (workspaceId: workspaceId, from: DateTime(year), to: DateTime(year, 12, 31), issuerSiteId: null);
    final fromDocuments = [
      for (final f in formats)
        if (holdsNoTillSale(f, hasLocalBook: local != null)) accountingFormatName(context.l10n, f),
    ];
    final apart = own != null && (own.from != whole.from || own.to != whole.to || sites.length > 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        // without a book the accountant's list still holds the closed days, and says itself what it leaves out
        if (local != null) TillSalesLeftOutSection(period: whole, heading: '$year', books: true),
        if (fromDocuments.isNotEmpty)
          TillSalesLeftOutSection(period: whole, heading: '$year · ${fromDocuments.join(', ')}', documents: true),
        if (apart)
          TillSalesLeftOutSection(
            books: true,
            period: (workspaceId: workspaceId, from: own.from, to: own.to, issuerSiteId: local!.issuerSiteId),
            heading: [
              for (final s in sites)
                if (s.id == local.issuerSiteId && sites.length > 1) s.name,
              _periodName(context, own.from, own.to),
            ].join(' · '),
          ),
      ],
    );
  }
}

/// Beside the French sales report: the month it is made for, to choose where more than one has a sale or a payment, and the
/// sales at the till which that month leaves out.
class SalesReportMonth extends ConsumerStatefulWidget {
  /// Chooses for the business [workspaceId], whose documents are [invoices].
  const SalesReportMonth({
    required this.workspaceId,
    required this.invoices,
    required this.onMonth,
    this.month,
    this.lastTillSale,
    super.key,
  });

  final String workspaceId;
  final List<Invoice> invoices;

  /// The month chosen before, where the page that makes the file still holds it: the field shows what the file is of.
  final DateTime? month;

  /// The last day the till sold on, for a business without an invoice.
  final DateTime? lastTillSale;

  /// Told the first day of the month the person chose.
  final ValueChanged<DateTime> onMonth;

  @override
  ConsumerState<SalesReportMonth> createState() => _SalesReportMonthState();
}

/// Holds the month chosen; none is the latest.
class _SalesReportMonthState extends ConsumerState<SalesReportMonth> {
  late DateTime? _month = widget.month;

  /// Shows [month] and tells the page.
  void _choose(DateTime? month) {
    if (month == null) return;
    setState(() => _month = month);
    widget.onMonth(month);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final provider = frReportMonthsProvider(widget.workspaceId);
    final read = ref.watch(provider);
    if (read.hasError) {
      return ReadFailureBanner(
        error: read.error!,
        retryKey: const ValueKey('sales-report-months-retry'),
        onRetry: () => ref.invalidate(provider),
      );
    }
    final answer = read.settled;
    if (answer == null) return Text(l10n.salesReportMonthsReading, key: const ValueKey('sales-report-months-reading'));
    final months = answer.months;
    if (months == null) return Text(l10n.accountingSourceRefused, key: const ValueKey('sales-report-months-refused'));
    final chosen = months.contains(_month) ? _month : months.firstOrNull;
    final month = salesReportMonth(chosen, widget.invoices, lastTillSale: widget.lastTillSale);
    final names = appFormatOf(context).dates(DateShape.monthYear);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (months.length > 1)
          AppDropdownField<DateTime>(
            key: const ValueKey('sales-report-month'),
            label: l10n.salesReportMonth,
            helper: l10n.salesReportMonthHelp,
            value: chosen,
            items: [for (final m in months) (m, names.format(m))],
            itemKey: (m) => ValueKey('sales-report-month-${yearMonth(m.year, m.month)}'),
            onChanged: _choose,
          ),
        TillInReturnSection(
          period: (workspaceId: widget.workspaceId, from: month.from, to: month.to),
          heading: _periodName(context, month.from, month.to),
        ),
        TillSalesLeftOutSection(
          period: (workspaceId: widget.workspaceId, from: month.from, to: month.to, issuerSiteId: null),
          heading: _periodName(context, month.from, month.to),
        ),
      ],
    );
  }
}

/// The days of the month [chosen] for the French sales report; where the business has nothing to report yet, the month of
/// the latest of [invoices], or of the till's [lastTillSale] without one. An export has one of the three.
({DateTime from, DateTime to}) salesReportMonth(DateTime? chosen, List<Invoice> invoices, {DateTime? lastTillSale}) {
  final issued = latestOf(invoices.map((i) => i.issuedAt));
  final day = chosen ?? (issued == null ? lastTillSale! : WorkspaceTime.dateOf(issued));
  return (from: DateTime(day.year, day.month), to: DateTime(day.year, day.month + 1, 0));
}

/// [from] to [to] as the person reads dates.
String _periodName(BuildContext context, DateTime from, DateTime to) {
  final format = appFormatOf(context);
  return context.l10n.bankPreviewPeriodValue(format.calendarDay(from), format.calendarDay(to));
}

/// What the accountant's folder says about the till's sales of [year], in the business's language [l10n]: null when there
/// are none; a count that could not be read is said too, so the folder never looks complete.
Future<String?> tillSalesNote(
  TillSalesLeftOutReader reader,
  AppLocalizations l10n, {
  required String workspaceId,
  required int year,
  required String formatLocale,
}) async {
  try {
    final left = await reader.read((
      workspaceId: workspaceId,
      from: DateTime(year),
      to: DateTime(year, 12, 31),
      issuerSiteId: null,
    ));
    return tillSalesNoteOf(left, l10n, year: year, formatLocale: formatLocale);
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'the sales at the till were not counted', error: e, stackTrace: st);
    return '$year\n${l10n.tillSalesLeftOutUnread}\n';
  }
}

/// The same for sales already counted: [left] is what the list beside the note leaves out.
String? tillSalesNoteOf(List<TillSalesLeftOut> left, AppLocalizations l10n, {required int year, required String formatLocale}) {
  if (left.isEmpty) return null;
  final said = tillSalesLeftOutSentences(l10n, left, (c) => documentMoneyFormat(c, locale: formatLocale));
  return '$year\n${said.join('\n')}\n';
}

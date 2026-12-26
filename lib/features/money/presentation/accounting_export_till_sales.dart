// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sales at the till an accounting export leaves out: which periods its files cover, and the same words in the folder
// for the accountant.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show Invoice;
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/features/enabled_feature_keys.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/money_format.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/time/workspace_time.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../l10n/app_localizations.dart';
import '../application/generic_journal_export.dart' show localBookOf;
import '../providers/book_profile_providers.dart';
import '../providers/money_workspace_seam.dart';
import '../providers/till_sales_left_out_providers.dart';
import 'widgets/till_sales_left_out_section.dart';

/// The file in the accountant's folder that says which sales at the till are not in it.
const String tillSalesFileName = 'till-sales.txt';

/// The line for the calendar [year], which the files made from the documents cover, and a second one for the book's own
/// year or issuer, which the files made from the postings cover, where that is another period or not the whole business.
class ExportTillSales extends ConsumerWidget {
  const ExportTillSales({
    required this.workspaceId,
    required this.year,
    required this.invoices,
    super.key,
  });

  final String workspaceId;
  final int year;

  /// The documents exported: the book's year is the one that holds the latest of them.
  final List<Invoice> invoices;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sites = ref.watch(sitesProvider).settled ?? const []; // empty-ok: only names the issuer of the second line
    final book = featureOn(ref.watch(enabledFeatureKeysProvider), accountingBookKey, byDefault: false);
    final profiles = book ? ref.watch(bookProfilesProvider).settled : null;
    final local = localBookOf(profiles ?? const [], year); // empty-ok: a book not read yet adds its line when it is
    final latest = invoices.map((i) => i.issuedAt).reduce((a, b) => a.isAfter(b) ? a : b);
    final own = local == null ? null : bookYearOf(local, DateTime(latest.year, latest.month, latest.day));
    final whole = (workspaceId: workspaceId, from: DateTime(year), to: DateTime(year, 12, 31), issuerSiteId: null);
    final apart = own != null && (own.from != whole.from || own.to != whole.to || sites.length > 1);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        TillSalesLeftOutSection(period: whole, heading: '$year'),
        if (apart)
          TillSalesLeftOutSection(
            period: (workspaceId: workspaceId, from: own.from, to: own.to, issuerSiteId: local!.issuerSiteId),
            heading: [
              for (final s in sites)
                if (s.id == local.issuerSiteId && sites.length > 1) s.name,
              tillSalesPeriodName(context, own.from, own.to),
            ].join(' · '),
          ),
      ],
    );
  }
}

/// The line for the month the French sales report covers: that of the latest of [invoices].
class SalesReportTillSales extends StatelessWidget {
  const SalesReportTillSales({required this.workspaceId, required this.invoices, super.key});

  final String workspaceId;
  final List<Invoice> invoices;

  @override
  Widget build(BuildContext context) {
    final month = salesReportMonth(invoices);
    return TillSalesLeftOutSection(
      period: (workspaceId: workspaceId, from: month.from, to: month.to, issuerSiteId: null),
      heading: tillSalesPeriodName(context, month.from, month.to),
    );
  }
}

/// The month the French sales report covers: the one of the latest of [invoices].
({DateTime from, DateTime to}) salesReportMonth(List<Invoice> invoices) {
  final last = WorkspaceTime.dateOf(invoices.map((i) => i.issuedAt).reduce((a, b) => a.isAfter(b) ? a : b));
  return (from: DateTime(last.year, last.month), to: DateTime(last.year, last.month + 1, 0));
}

/// [from] to [to] as the person reads dates.
String tillSalesPeriodName(BuildContext context, DateTime from, DateTime to) {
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
    if (left.isEmpty) return null;
    final said = tillSalesLeftOutSentences(l10n, left, (c) => documentMoneyFormat(c, locale: formatLocale));
    return '$year\n${said.join('\n')}\n';
  } on Object catch (e, st) {
    TraceLogger.instance.warn('money', 'the sales at the till were not counted', error: e, stackTrace: st);
    return '$year\n${l10n.tillSalesLeftOutUnread}\n';
  }
}

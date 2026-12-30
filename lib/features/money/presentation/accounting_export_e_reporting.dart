// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The French e-reporting file of one accounting export run: the month the person chose, or the latest that has something
// to report. It reads every document of the business and not the year of the run, because the money of a month can pay an
// invoice of the year before.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show yearMonth;

import '../../../core/trace/guarded.dart';
import '../../../core/ui/app_snack.dart';
import '../domain/fr_ereporting.dart';
import '../providers/fr_report_providers.dart';
import '../providers/till_sales_left_out_providers.dart';
import 'accounting_export_refusals.dart';
import 'accounting_export_run.dart';
import 'accounting_export_till_sales.dart';
import 'fr_ereporting_blocked_text.dart';

extension EReportingAccountingExports on AccountingExportRun {
  /// Writes the report of one month and names the file by it.
  Future<void> frEReportingExport() async {
    await runGuarded(
      context,
      domain: 'money',
      message: 'France e-reporting export failed',
      action: () async {
        final events = await ref.read(frReportEventsReaderProvider)(workspace.id);
        if (!context.mounted) return;
        if (events == null) return AppSnack.error(context, l10n.accountingSourceRefused);
        // a month that has lost its last entry since it was chosen gives way to the latest, as on the page
        final months = (await ref.read(frReportMonthsProvider(workspace.id).future)).months ?? events.months;
        final chosen = months.contains(reportMonth) ? reportMonth : months.firstOrNull;
        final month = salesReportMonth(chosen, invoices, lastTillSale: this.till.lastSale);
        final till = await ref.read(tillInReturnsReaderProvider)?.read((workspaceId: workspace.id, from: month.from, to: month.to));
        if (!context.mounted) return;
        final report = frEReportOf(events, start: month.from, end: month.to, currency: workspace.currencyCode, till: till);
        // #4163 -- a report that cannot sort a document is not written.
        if (!report.isComplete) {
          return AppSnack.error(
            context,
            frEReportingBlockedText(l10n, report.unresolved),
            wayOut: exportWayOut(context, eReportingFixOf(report.unresolved)),
          );
        }
        await save(report.toXml(), named('e-reporting ${yearMonth(month.from.year, month.from.month)}'));
      },
    );
  }
}

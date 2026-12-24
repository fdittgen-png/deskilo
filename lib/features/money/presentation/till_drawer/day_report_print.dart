// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4368 -- the day report on the till's receipt printer, at the paper width the device's printer has: the figures the
// server froze, in the same words as on screen (the sessions and their differences, the takings by tender, the sales
// by tax rate, cash paid in and out), the day's sales as the total. Shown only where the business prints its receipts.
// #4481 -- in a browser it goes to the print dialog as a PDF on the roll the setting names.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/files/file_delivery.dart';
import '../../../../core/files/file_delivery_notice.dart';
import '../../../../core/files/file_names.dart';
import '../../../../core/files/pdf_print.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/escpos_receipt.dart';
import '../../domain/till_day.dart';
import '../../domain/till_print_job.dart';
import '../../providers/till_printer_providers.dart';
import '../invoice_documents.dart' show developmentMark;
import '../till_web_print.dart';
import 'day_report_view.dart' show dayTenderName;


/// One line of the day's sales by rate: the rate as the locale writes a percentage, then the three amounts.
String dayRateLine(AppLocalizations l10n, AppFormat fmt, String Function(int) m, DayRate r) =>
    l10n.tillDayRateLine(fmt.ratePercent(r.percentValue), m(r.netMinor), m(r.taxMinor), m(r.grossMinor));

/// #4961 -- what the report says of [s] when a manager closed it while a device held offline sales of it not sent; null otherwise.
String? dayUnsentLine(AppLocalizations l10n, String Function(int) m, DaySession s) => !s.closedWithUnsent
    ? null
    : switch ((s.unsentCount, s.unsentMinor)) {
        (final int count, final int minor) => l10n.tillDayClosedWithUnsent(count, m(minor)),
        _ => l10n.tillDayClosedWithUnsentUnknown,
      };

/// What the day report [report] prints, in [currency].
@visibleForTesting
ReceiptPrint dayReportPrint({required AppLocalizations l10n, required AppFormat fmt, required String business, required DayReport report, required String currency}) {
  final money = fmt.moneyIn(currency);
  String m(int minor) => money.formatMinor(minor);
  ReceiptPrintLine said(String text) => ReceiptPrintLine(label: text, amount: '');
  return ReceiptPrint(
    business: business,
    title: l10n.tillDayReportTitle(report.number),
    issuedAt: l10n.tillDayReportDate(fmt.isoDay(report.businessDate)),
    lines: [
      said(l10n.tillDaySessions),
      for (final s in report.sessions) ...[
        said(l10n.tillDaySessionLine(s.till, m(s.expectedMinor), m(s.countedMinor), m(s.differenceMinor))),
        if (dayUnsentLine(l10n, m, s) case final unsent?) said(unsent),
      ],
      said(l10n.tillDayDifferences(m(report.differencesMinor))),
      if (report.firstReceipt.isNotEmpty) said(l10n.tillDayReceiptRange(report.firstReceipt, report.lastReceipt)),
      if (report.salesByRate.isNotEmpty) said(l10n.tillDayByRate),
      for (final r in report.salesByRate) said(dayRateLine(l10n, fmt, m, r)),
      said(l10n.tillDayPaidIn(m(report.paidInMinor))),
      said(l10n.tillDayPaidOut(m(report.paidOutMinor))),
      if (report.correctionsMinor != 0) said(l10n.tillDayCorrections(m(report.correctionsMinor))),
    ],
    taxLabel: l10n.tillReceiptTax,
    tax: m(report.salesByRate.fold(0, (a, r) => a + r.taxMinor)),
    totalLabel: l10n.tillPrintTotal,
    total: m(report.salesTotalMinor),
    tenders: [for (final e in report.salesByTender.entries) ReceiptPrintTender(label: dayTenderName(l10n, e.key), amount: m(e.value))],
  );
}

/// Prints the day report on this device's printer; nothing where the business prints no receipts or no printer is set.
class DayReportPrintButton extends ConsumerWidget {
  const DayReportPrintButton({super.key, required this.report, required this.currency});

  final DayReport report;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(tillPrinterSettingsProvider).value;
    final web = ref.watch(pdfPrintAvailableProvider);
    if (!ref.watch(tillPrinterOnProvider) || settings == null || !(web || settings.configured)) return const SizedBox.shrink();
    final l10n = context.l10n;
    return IconButton(
      key: const ValueKey('day-report-print'),
      tooltip: l10n.tillPrintReceipt,
      icon: const Icon(Icons.print_outlined),
      onPressed: () async {
        final receipt = dayReportPrint(l10n: l10n, fmt: appFormatOf(context), business: ref.read(tillBusinessProvider).name, report: report, currency: currency);
        final mark = developmentMark(context, ref);
        try {
          if (web) {
            await printTillDocument(ref, kindId: 'till_day_report', receipt: receipt, settings: settings, watermark: mark);
          } else {
            await ref.read(receiptSenderProvider(settings)).send(tillPrintJob(receipt: receipt, settings: settings));
          }
          if (context.mounted) AppSnack.info(context, l10n.tillPrinted);
        } on Object catch (e, st) {
          TraceLogger.instance.warn('money', 'the day report was not printed', error: e, stackTrace: st);
          if (context.mounted) AppSnack.error(context, l10n.tillDayReportNotPrinted);
        }
      },
    );
  }
}

/// #4367 -- saves the day report as an A4 PDF, to be filed with the books: on every device, whatever the till prints on.
class DayReportA4Button extends ConsumerWidget {
  const DayReportA4Button({super.key, required this.report, required this.currency});

  final DayReport report;
  final String currency;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    return IconButton(
      key: const ValueKey('day-report-a4'),
      tooltip: l10n.tillDayReportA4,
      icon: const Icon(Icons.description_outlined),
      onPressed: () async {
        final receipt = dayReportPrint(l10n: l10n, fmt: appFormatOf(context), business: ref.read(tillBusinessProvider).name, report: report, currency: currency);
        final mark = developmentMark(context, ref);
        try {
          final bytes = await dayReportA4Pdf(receipt, watermark: mark);
          if (!context.mounted) return;
          Future<void> deliver() async {
            final delivery = await deliverFile(context, ref, bytes: bytes, fileName: '${safeFileSlug(receipt.title)}.pdf');
            if (context.mounted) announceFileDelivery(context, delivery, retry: deliver);
          }

          await deliver();
        } on Object catch (e, st) {
          TraceLogger.instance.warn('money', 'the A4 day report was not made', error: e, stackTrace: st);
          if (context.mounted) AppSnack.error(context, l10n.tillDayReportNotPrinted);
        }
      },
    );
  }
}

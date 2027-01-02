// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4367 -- a day's report on screen: the figures the server froze, said in words with the business's currency.
import 'package:flutter/material.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/app_dialog.dart';
import '../../../../core/ui/form_kit.dart';
import '../../../../core/ui/kit/page_bar.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/cash_reason.dart';
import '../../domain/counter_book.dart' show TenderKind;
import '../../domain/till_day.dart';
import '../till_second_person_dialog.dart';
import 'cash_reason_text.dart';
import 'day_report_print.dart';

/// Shows [report] full screen; closed with the back button or the close icon. A difference's reason is said by the name of
/// one of [reasons] (#4514).
Future<void> showDayReport(BuildContext context, DayReport report, {required String currency, List<CashReason> reasons = const []}) => showAppDialog<void>(
  context: context,
  builder: (c) => AppDialog.fullscreen(
    child: Scaffold(
      appBar: pageBar(
        c,
        title: c.l10n.tillDayReportTitle(report.number),
        actions: [DayReportA4Button(report: report, currency: currency), DayReportPrintButton(report: report, currency: currency)], // #4368, #4367
        leading: IconButton(key: const ValueKey('day-report-close'), tooltip: MaterialLocalizations.of(c).closeButtonTooltip, icon: const Icon(Icons.close), onPressed: () => Navigator.of(c).pop()),
      ),
      body: _DayReportView(report: report, currency: currency, reasons: reasons),
    ),
  ),
);

/// A tender's name in the day report's words.
String dayTenderName(AppLocalizations l10n, String kind) =>
    switch (TenderKind.of(kind)) {
      TenderKind.cash => l10n.tillDayTenderCash,
      TenderKind.card => l10n.paymentMethodCard,
      TenderKind.mealVoucher => l10n.counterSaleTenderMealVoucher,
      TenderKind.other || TenderKind.unknown => l10n.tillDayTenderOther,
    };

/// The report as a scrolling column of figures.
class _DayReportView extends StatelessWidget {
  const _DayReportView({required this.report, required this.currency, required this.reasons});

  final DayReport report;
  final String currency;
  final List<CashReason> reasons;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final money = format.moneyIn(currency);
    String m(int minor) => money.formatMinor(minor);
    final title = Theme.of(context).textTheme.titleSmall;
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        // content-fit: a full-screen dialog of the report's figure lines, each label kept near its amount as on its paper
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          key: const ValueKey('day-report'),
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            Text(l10n.tillDayReportDate(format.isoDay(report.businessDate)), style: Theme.of(context).textTheme.titleMedium),
            const FormGap(),
            Text(l10n.tillDaySessions, style: title),
            for (final s in report.sessions)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.md),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.tillDaySessionLine(s.till, m(s.expectedMinor), m(s.countedMinor), m(s.differenceMinor)), key: ValueKey('day-session-${s.till}')),
                      if (s.differenceReason.isNotEmpty) Text(l10n.tillDaySessionReason(cashReasonText(l10n, s.differenceReason, reasons))),
                      if (tillSecondPersonText(l10n, approvedBy: s.approvedBy, decidedAlone: s.decidedAlone) case final said?) Text(said),
                      if (s.bankedMinor > 0) Text(l10n.tillDrawerClosedBanked(m(s.bankedMinor))),
                      if (dayUnsentLine(l10n, m, s) case final unsent?) Text(unsent, key: ValueKey('day-session-unsent-${s.till}')),
                    ],
                  ),
                ),
              ),
            Text(l10n.tillDayDifferences(m(report.differencesMinor)), key: const ValueKey('day-differences')),
            const FormGap(),
            Text(l10n.tillDaySalesTotal(m(report.salesTotalMinor)), key: const ValueKey('day-sales'), style: title),
            if (report.firstReceipt.isNotEmpty) Text(l10n.tillDayReceiptRange(report.firstReceipt, report.lastReceipt)),
            if (report.salesByTender.isNotEmpty) ...[
              const FormGap.small(),
              Text(l10n.tillDayByTender, style: title),
              for (final e in report.salesByTender.entries) Text(l10n.tillDayAmountLine(dayTenderName(l10n, e.key), m(e.value))),
            ],
            if (report.salesByRate.isNotEmpty) ...[
              const FormGap.small(),
              Text(l10n.tillDayByRate, style: title),
              for (final r in report.salesByRate) Text(dayRateLine(l10n, format, m, r)),
            ],
            const FormGap(),
            Text(l10n.tillDayPaidIn(m(report.paidInMinor))),
            Text(l10n.tillDayPaidOut(m(report.paidOutMinor))),
            if (report.depositsReturnedMinor != 0) Text(l10n.tillDayDepositsReturned(m(report.depositsReturnedMinor)), key: const ValueKey('day-deposits-returned')),
            if (report.refunds.isNotEmpty) Text(l10n.tillDayRefunds(m(report.refunds.values.fold(0, (a, b) => a + b)))),
            if (report.correctionsMinor != 0) Text(l10n.tillDayCorrections(m(report.correctionsMinor))),
            if (report.unresolvedCardMinor > 0) Text(l10n.tillDrawerClosedCard(m(report.unresolvedCardMinor))),
          ],
        ),
      ),
    );
  }
}

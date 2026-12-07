// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4645 -- two parts of the accounting book's task: the fiscal year's start, a month first and then only the days it
// has; and the entry kinds a local book still waits for, with a door to the chart that opens over the task, so what
// was typed is still there on the way back.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/navigation/routes.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../books/book_chart_words.dart';
import '../books/chart_of_accounts_screen.dart' show ChartOfAccountsScreen;

/// The day a fiscal year starts on: its month, then a day that month has.
class FiscalStartField extends StatelessWidget {
  const FiscalStartField({super.key, required this.month, required this.day, required this.onChanged});

  final int month;
  final int day;

  /// The month and the day chosen; a day the new month lacks becomes its last.
  final ValueChanged<(int, int)> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final months = appFormatOf(context).dates(DateShape.month);
    return Row(
      children: [
        Expanded(
          flex: 2,
          child: AppDropdownField<int>(
            key: const ValueKey('book-fiscal-month'),
            label: l10n.reserveMonthView,
            value: month,
            items: [for (var m = 1; m <= 12; m++) (m, months.format(DateTime(2026, m)))],
            onChanged: (m) => onChanged((m ?? month, day.clamp(1, fiscalStartDaysIn(m ?? month)))),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: AppDropdownField<int>(
            key: const ValueKey('book-fiscal-day'),
            label: l10n.calendarDay,
            value: day,
            items: [for (var d = 1; d <= fiscalStartDaysIn(month); d++) (d, '$d')],
            onChanged: (d) => onChanged((month, d ?? day)),
          ),
        ),
      ],
    );
  }
}

/// The entry kinds a local book of [issuerSiteId] waits for, and the door to the chart where they are mapped.
class BookUnmappedNotice extends StatelessWidget {
  const BookUnmappedNotice({super.key, required this.unmapped, required this.issuerSiteId});

  final List<BookRole> unmapped;
  final String issuerSiteId;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.bookProblemUnmapped(unmapped.map((r) => bookRoleLabel(l10n, r)).join(', ')),
          key: const ValueKey('book-unmapped'),
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('book-open-chart'),
            onPressed: () => context.push('${Routes.bookChart}?${ChartOfAccountsScreen.siteQuery}=$issuerSiteId'),
            child: Text(l10n.bookOpenChart),
          ),
        ),
      ],
    );
  }
}

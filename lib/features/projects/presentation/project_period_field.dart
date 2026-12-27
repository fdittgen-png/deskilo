// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The days a list of work is narrowed to, as the work of a project and the page Time both choose them.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/time/clock.dart';
import '../../../core/ui/app_date_picker.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project_work_filter.dart';
import 'project_words.dart';

/// [period] in words: its two days, the one it has, or that no day is left out.
String projectWorkPeriodText(AppLocalizations l10n, AppFormat format, ProjectWorkPeriod period) =>
    switch ((period.from, period.to)) {
      (final from?, final to?) => l10n.projectsPeriod(format.isoDay(from), format.isoDay(to)),
      (final from?, null) => l10n.projectWorkFrom(format.isoDay(from)),
      (null, final to?) => l10n.projectWorkUntil(format.isoDay(to)),
      (null, null) => l10n.projectWorkAllDates,
    };

/// The choice of a [period]: this week with one press, any days from the calendar, and all of them again.
class ProjectPeriodField extends ConsumerWidget {
  const ProjectPeriodField({super.key, required this.period, required this.onChanged});

  final ProjectWorkPeriod period;
  final ValueChanged<ProjectWorkPeriod> onChanged;

  /// Asks for the first and the last day, around those of [period].
  Future<void> _pick(BuildContext context, DateTime today) async {
    // an address may name days no calendar would offer by itself
    final from = DateTime.parse(period.from ?? period.to ?? today.toIso8601String());
    final to = DateTime.parse(period.to ?? period.from ?? today.toIso8601String());
    final picked = await showAppDateRangePicker(
      context: context,
      firstDate: DateTime(from.year < today.year ? from.year - 10 : today.year - 10),
      lastDate: DateTime(to.year > today.year ? to.year + 5 : today.year + 5),
      initialDateRange: period.set ? DateTimeRange(start: from, end: to) : null,
    );
    if (picked == null || !context.mounted) return;
    onChanged(ProjectWorkPeriod(from: _iso(picked.start), to: _iso(picked.end)));
  }

  /// [day] as `yyyy-mm-dd`.
  static String _iso(DateTime day) => day.toIso8601String().substring(0, 10);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n, format = appFormatOf(context);
    final today = projectToday(ref.watch(businessCalendarProvider), ref.watch(clockProvider).now());
    final week = ProjectWorkPeriod.weekFrom(startOfWeek(today, weekStartOf(format)));
    return Wrap(
      spacing: AppSpacing.sm,
      runSpacing: AppSpacing.xs,
      children: [
        FilterChip(
          key: const ValueKey('project-period-week'),
          label: Text(l10n.projectWorkThisWeek),
          selected: period == week,
          onSelected: (on) => onChanged(on ? week : const ProjectWorkPeriod()),
        ),
        InputChip(
          key: const ValueKey('project-period-days'),
          showCheckmark: false,
          avatar: const Icon(Icons.date_range_outlined),
          label: Text(projectWorkPeriodText(l10n, format, period)),
          onPressed: () => _pick(context, today),
          deleteButtonTooltipMessage: l10n.projectWorkAllDates,
          onDeleted: period.set ? () => onChanged(const ProjectWorkPeriod()) : null,
        ),
      ],
    );
  }
}

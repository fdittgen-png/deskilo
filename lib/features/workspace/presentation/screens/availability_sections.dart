// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../../../core/help/help_anchors.dart';
import '../../../../core/help/help_dot.dart';
import '../../../../core/i18n/app_format.dart';
import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/closure_reason_words.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/work_hours.dart';
import '../../../../core/ui/dropdown_field.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/booking_granularity.dart';
import '../../domain/closure_day.dart';
import '../widgets/availability_tiles.dart';
import '../widgets/holiday_import_review.dart';
import '../widgets/holiday_import_sheet.dart';
import '../widgets/whole_day_rule_row.dart';
import '../widgets/work_hours_provenance_row.dart';
import 'availability_actions.dart';

/// The open weekdays: one chip each (#127).
class AvailabilityWeekdays extends StatelessWidget {
  const AvailabilityWeekdays({
    super.key,
    required this.actions,
    required this.open,
    this.headed = true,
  });

  final AvailabilityActions actions;
  final List<int> open;

  /// Whether the section draws its own heading (and explanation); false
  /// where the page names it.
  final bool headed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (headed)
          Row(
            children: [
              Flexible(child: SectionHeader(l10n.availabilityOpenWeekdays)),
              HelpDot(
                l10n.availabilityTitle,
                anchor: AvailabilityHelpAnchor.availabilityOpenWeekdays,
              ),
            ],
          ),
        Padding(
          padding: headed
              ? AppSpacing.lgH
              : const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
          child: Wrap(
            spacing: 8,
            children: [
              for (var weekday = 1; weekday <= 7; weekday++)
                FilterChip(
                  // 2024-01-01 was a Monday, so day-of-month == isodow:
                  // locale weekday names without hardcoded strings.
                  key: ValueKey('availability-filter-chip-$weekday'),
                  label: Text(
                    appFormatOf(context).dates(DateShape.weekday).format(DateTime(2024, 1, weekday)),
                  ),
                  selected: open.contains(weekday),
                  onSelected: (selected) =>
                      actions.toggleWeekday(open, weekday, selected: selected),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The booking granularity (#2313: one dropdown).
class AvailabilityGranularity extends StatelessWidget {
  const AvailabilityGranularity({
    super.key,
    required this.actions,
    required this.granularity,
    required this.workingHoursOn,
    this.headed = true,
  });

  final AvailabilityActions actions;
  final BookingGranularity granularity;
  final bool workingHoursOn;

  /// Whether the section draws its own heading (and explanation); false
  /// where the page names it.
  final bool headed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (headed)
          Row(
            children: [
              Flexible(child: SectionHeader(l10n.availabilityGranularityTitle)),
              HelpDot(
                l10n.availabilityTitle,
                anchor: AvailabilityHelpAnchor.availabilityGranularity,
              ),
            ],
          ),
        if (headed)
          Padding(
            padding: AppSpacing.lgH,
            child: Text(
              granularityHint(l10n, granularity),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ),
        // #2313 — one choice, one control: a dropdown instead of
        // eight radio rows pushing the rest of the page down.
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.md,
          ),
          // The section title above names it; no second label.
          child: AppCompactDropdown<BookingGranularity>(
            key: const ValueKey('availability-granularity'),
            expanded: true,
            semanticLabel: l10n.availabilityGranularityTitle,
            value: granularity,
            items: [
              for (final (value, label) in [
                (
                  BookingGranularity.flexible,
                  l10n.availabilityGranularityFlexible,
                ),
                (BookingGranularity.minutes5, l10n.availabilityGranularity5),
                (BookingGranularity.minutes15, l10n.availabilityGranularity15),
                (BookingGranularity.minutes30, l10n.availabilityGranularity30),
                (BookingGranularity.minutes60, l10n.availabilityGranularity60),
                (
                  BookingGranularity.halfDay,
                  l10n.availabilityGranularityHalfDay,
                ),
                (
                  BookingGranularity.fullDay,
                  l10n.availabilityGranularityFullDay,
                ),
                if (workingHoursOn)
                  (BookingGranularity.hours, l10n.availabilityGranularityHours),
              ])
                (value, label),
            ],
            onChanged: actions.setGranularity,
          ),
        ),
      ],
    );
  }
}

/// The working day and the hour counts of the hours granularity (#446).
class AvailabilityWorkHours extends StatelessWidget {
  const AvailabilityWorkHours({
    super.key,
    required this.actions,
    required this.workHours,
    required this.granularity,
    this.headed = true,
  });

  final AvailabilityActions actions;
  final WorkHours workHours;
  final BookingGranularity granularity;

  /// Whether the section draws its own heading (and explanation); false
  /// where the page names it.
  final bool headed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (headed)
          Row(
            children: [
              Flexible(child: SectionHeader(l10n.availabilityWorkHoursTitle)),
              HelpDot(
                l10n.helpTopicWorkingHours,
                anchor: AvailabilityHelpAnchor.availabilityWorkingHours,
              ),
            ],
          ),
        if (headed)
          Padding(
            padding: AppSpacing.lgH,
            child: Text(
              l10n.availabilityWorkHoursDescription,
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ),
        const WorkHoursProvenanceRow(),
        WorkTimeTile(
          key: const ValueKey('availability-work-start'),
          keySuffix: 'start',
          title: l10n.availabilityWorkStart,
          minutes: workHours.startMinutes,
          onTap: () => actions.pickWorkTime(
            workHours,
            workHours.startMinutes,
            (m) => workHours.copyWith(startMinutes: m),
          ),
        ),
        WorkTimeTile(
          key: const ValueKey('availability-half-boundary'),
          keySuffix: 'boundary',
          title: l10n.availabilityHalfBoundary,
          minutes: workHours.halfBoundaryMinutes,
          onTap: () => actions.pickWorkTime(
            workHours,
            workHours.halfBoundaryMinutes,
            (m) => workHours.copyWith(halfBoundaryMinutes: m),
          ),
        ),
        WorkTimeTile(
          key: const ValueKey('availability-work-end'),
          keySuffix: 'end',
          title: l10n.availabilityWorkEnd,
          minutes: workHours.endMinutes,
          onTap: () => actions.pickWorkTime(
            workHours,
            workHours.endMinutes,
            (m) => workHours.copyWith(endMinutes: m),
          ),
        ),
        if (granularity != BookingGranularity.hours) const WholeDayRuleRow(),
        // The hour counts only price bookings under the hours
        // granularity - half-day equivalents on the statement.
        if (granularity == BookingGranularity.hours) ...[
          HourCountTile(
            key: const ValueKey('availability-half-day-hours'),
            keySuffix: 'half-day-hours',
            title: l10n.availabilityHalfDayHours,
            value: workHours.halfDayHours,
            onChanged: (v) =>
                actions.setWorkHours(workHours.copyWith(halfDayHours: v)),
          ),
          HourCountTile(
            key: const ValueKey('availability-full-day-hours'),
            keySuffix: 'full-day-hours',
            title: l10n.availabilityFullDayHours,
            value: workHours.fullDayHours,
            onChanged: (v) =>
                actions.setWorkHours(workHours.copyWith(fullDayHours: v)),
          ),
        ],
      ],
    );
  }
}

/// One-off closure days and the public holidays (#127, #1274, #2051).
class AvailabilityClosures extends StatelessWidget {
  const AvailabilityClosures({
    super.key,
    required this.actions,
    required this.closures,
    required this.holidaysOn,
    this.headed = true,
  });

  final AvailabilityActions actions;
  final List<ClosureDay> closures;
  final bool holidaysOn;

  /// Whether the section draws its own heading (and explanation); false
  /// where the page names it.
  final bool headed;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (headed)
          Row(
            children: [
              Flexible(child: SectionHeader(l10n.availabilityClosureDays)),
              HelpDot(
                l10n.helpTopicWorkingHours,
                anchor: AvailabilityHelpAnchor.availabilityClosureDays,
              ),
            ],
          ),
        // #2313 — adding a closure day is a row of its own section,
        // not a floating button over every other section.
        ListTile(
          key: const ValueKey('availability-add-closure'),
          leading: const Icon(Icons.add),
          title: Text(l10n.availabilityAddClosure),
          trailing: const Icon(Icons.chevron_right),
          onTap: actions.addClosure,
        ),
        if (holidaysOn)
          ListTile(
            key: const ValueKey('availability-public-holidays'),
            leading: const Icon(Icons.flag_outlined),
            title: Text(l10n.publicHolidaysAction),
            trailing: const Icon(Icons.chevron_right),
            // The screen already holds the repository for its own
            // closure-day writes; the sheet is handed the decision
            // rather than reaching for one itself (ADR 0024).
            onTap: actions.showPublicHolidays,
          ),
        if (holidaysOn) const HolidayImportTile(), // #2051
        if (closures.isEmpty)
          Padding(
            padding: AppSpacing.lgH,
            child: Text(l10n.availabilityNoClosures),
          ),
        for (final closure in closures)
          ListTile(
            leading: const Icon(Icons.event_busy_outlined),
            title: Text(appFormatOf(context).dates(DateShape.longDate).format(closure.day)),
            // #5119 — an imported day says where it came from.
            subtitle: _closureSubtitle(context, closure),
            trailing: IconButton(
              key: ValueKey('availability-delete-${closure.id}'),
              tooltip: l10n.commonDelete,
              icon: const Icon(Icons.delete_outline),
              onPressed: () => actions.removeClosure(closure),
            ),
          ),
      ],
    );
  }
}

/// The closure day's name and, for an imported day, its source (#5119).
Widget? _closureSubtitle(BuildContext context, ClosureDay closure) {
  final lines = [
    if (closure.reason.isNotEmpty) closureReasonText(context.l10n, closure.reason),
    ?closureDayProvenance(context, closure),
  ];
  return lines.isEmpty ? null : Text(lines.join('\n'));
}

/// What [granularity] means for a booking: one sentence for the choice made.
String granularityHint(AppLocalizations l10n, BookingGranularity granularity) => switch (granularity) {
  BookingGranularity.flexible => l10n.availabilityGranularityFlexibleHint,
  BookingGranularity.halfDay => l10n.availabilityGranularityDescription,
  BookingGranularity.fullDay => l10n.availabilityGranularityFullDayHint,
  BookingGranularity.hours => l10n.availabilityGranularityHoursHint,
  BookingGranularity.minutes5 ||
  BookingGranularity.minutes15 ||
  BookingGranularity.minutes30 ||
  BookingGranularity.minutes60 => l10n.availabilityGranularityGridHint(granularity.snapStepMinutes),
};

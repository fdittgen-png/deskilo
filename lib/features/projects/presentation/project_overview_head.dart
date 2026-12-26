// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The parts of a project's overview that come from its entries: whom it is for and how it stands in time, what one does
// most, and the timeline.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../domain/project.dart';
import '../domain/project_overview.dart' show ProjectNextEvent;
import '../domain/project_rules.dart';
import 'project_closing.dart';
import 'project_entry_line.dart';
import 'project_parts.dart';
import 'project_words.dart';

/// Whom the project is for, how it stands in time, who leads it and what comes [next], with the changes to the project
/// itself, its closing and the two things one does most. A closed project offers neither of the two.
class ProjectHead extends ConsumerWidget {
  const ProjectHead({super.key, required this.shown, required this.actions, this.next});

  final ProjectShown shown;
  final ProjectPageActions actions;

  /// The next event; null when there is none or it is not known.
  final ProjectNextEvent? next;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final project = shown.project;
    final who = projectWhoText(l10n, project, shown.contacts);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (who.isNotEmpty) Text(who, style: Theme.of(context).textTheme.titleMedium),
        Text(projectStateText(l10n, format, project, shown.today)),
        if (shown.people.leadName case final lead?) Text(l10n.projectsLedBy(lead)),
        if (next case final next?)
          Text(
            [
              projectNextText(l10n, format, ref.watch(businessCalendarProvider), next),
              ?shown.people.whoIsNext(l10n, next),
            ].join(' · '),
          ),
        Wrap(
          children: [
            TextButton.icon(
              key: const ValueKey('project-edit'),
              onPressed: actions.edit,
              icon: const Icon(Icons.edit_outlined),
              label: Text(l10n.projectsEditProject),
            ),
            if (actions.schedule case final schedule?)
              TextButton.icon(
                key: const ValueKey('project-schedule'),
                onPressed: schedule,
                icon: const Icon(Icons.view_timeline_outlined),
                label: Text(l10n.projectScheduleTitle),
              ),
            ProjectClosingButton(project: project, enabled: actions.edit != null, onInvoice: actions.invoice),
          ],
        ),
        if (!project.closed)
          Wrap(
            spacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ActionChip(
                key: ValueKey('project-add-${ProjectKind.time.name}'),
                label: Text(l10n.projectsAddKind(l10n.projectsKindTime)),
                onPressed: () => actions.add(ProjectKind.time),
              ),
              if (projectInvoiceable(shown.entries).isNotEmpty)
                FilledButton.tonalIcon(
                  key: const ValueKey('project-invoice'),
                  onPressed: actions.invoice,
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: Text(l10n.projectsInvoice),
                ),
              if (actions.order case final order?)
                TextButton.icon(
                  key: const ValueKey('project-order'),
                  onPressed: order,
                  icon: const Icon(Icons.local_shipping_outlined),
                  label: Text(l10n.stockEmptyOrder),
                ),
            ],
          ),
      ],
    );
  }
}

/// What comes next on the project and what was done last, around the line of today, and the way to the whole work.
class ProjectTimelinePart extends ConsumerWidget {
  const ProjectTimelinePart({super.key, required this.shown, required this.onAll});

  final ProjectShown shown;

  /// Opens the whole work.
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = appFormatOf(context);
    final calendar = ref.watch(businessCalendarProvider);
    final (:ahead, :behind) = projectTimeline(shown.entries, shown.today);
    Widget line(ProjectEntry e) => ListTile(
      dense: true,
      contentPadding: EdgeInsets.zero,
      title: Text(projectEntryName(l10n, e)),
      subtitle: Text(
          projectEntryLine(l10n, format, calendar, e, shown.supplierOf(e), who: shown.people.whoDoes(l10n, e)),
        ),
    );
    return Column(
      key: const ValueKey('project-timeline'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.journeyTimelineTitle, style: Theme.of(context).textTheme.titleSmall),
        if (ahead.isEmpty && behind.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: Text(l10n.projectsTimelineEmpty),
          )
        else ...[
          for (final e in ahead) line(e),
          const _TodayLine(),
          for (final e in behind) line(e),
        ],
        TextButton(key: const ValueKey('project-all-work'), onPressed: onAll, child: Text(l10n.projectsAllWork)),
      ],
    );
  }
}

/// The line between what is still to come and what was done.
class _TodayLine extends StatelessWidget {
  const _TodayLine();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          context.l10n.calendarToday,
          style: theme.textTheme.labelLarge?.copyWith(color: theme.colorScheme.primary),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(child: Divider(color: theme.colorScheme.primary)),
      ],
    );
  }
}

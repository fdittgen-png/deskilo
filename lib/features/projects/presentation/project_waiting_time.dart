// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time of members that waits for a decision or was returned, on the page of the project: it counts in no total.
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../domain/project.dart';
import 'project_time_words.dart';

/// Every time in [times] with who recorded it and how far it is; nothing at all while there is none. A returned one can be
/// taken out through [onRemove], which is null while the page may not change anything.
class ProjectWaitingPart extends StatelessWidget {
  const ProjectWaitingPart({super.key, required this.times, required this.nameOf, required this.onRemove});

  final List<ProjectWaitingTime> times;

  /// The name of the member who did the work of an entry; null when it is not known.
  final String? Function(ProjectEntry entry) nameOf;
  final void Function(ProjectEntry entry)? onRemove;

  @override
  Widget build(BuildContext context) {
    if (times.isEmpty) return const SizedBox.shrink();
    final l10n = context.l10n, theme = Theme.of(context), remove = onRemove;
    return Column(
      key: const ValueKey('project-waiting'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(l10n.eventOutcomePending, style: theme.textTheme.titleMedium),
        Text(l10n.projectWaitingHelp, style: theme.textTheme.bodySmall),
        for (final (:entry, :returned) in times)
          Card(
            key: ValueKey('project-waiting-${entry.id}'),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: AppSpacing.xs,
                children: [
                  Text(entry.label, style: theme.textTheme.titleSmall),
                  Text(
                    [
                      ?nameOf(entry),
                      appFormatOf(context).date(DateTime.parse(entry.day)),
                      projectTimeText(l10n, appFormatOf(context), entry.minutes),
                    ].join(' · '),
                  ),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: AppSpacing.sm,
                    children: [
                      StatusChip(
                        label: returned ? l10n.projectTimeReturned : l10n.eventOutcomePending,
                        tone: returned ? StatusTone.warn : StatusTone.info,
                        whole: true,
                      ),
                      if (returned && remove != null)
                        TextButton(
                          key: ValueKey('project-waiting-remove-${entry.id}'),
                          onPressed: () => remove(entry),
                          child: Text(l10n.projectsRemove),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        const SizedBox(height: AppSpacing.md),
      ],
    );
  }
}

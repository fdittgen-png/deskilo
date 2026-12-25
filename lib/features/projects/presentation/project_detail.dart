// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show Currencies;
import 'package:flutter/material.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../domain/project.dart';
import '../domain/project_rules.dart';
import 'project_contacts.dart';
import 'project_entry_card.dart';
import 'project_words.dart';

export 'project_contacts.dart';

/// One open [project]: its customer and period, which [onEdit] changes on
/// the form it was created with, its figures against its limits, the kinds
/// of entry [onAdd] adds, and its [entries].
class ProjectDetail extends StatelessWidget {
  const ProjectDetail({
    super.key,
    required this.project,
    required this.entries,
    required this.contacts,
    required this.onAdd,
    required this.onEdit,
    required this.actions,
    this.onInvoice,
    this.onSchedule,
  });

  final Project project;
  final List<ProjectEntry> entries;
  final ProjectContacts contacts;
  final ValueChanged<ProjectKind> onAdd;

  /// Opens the editor on the project; null while the values shown are not the server's present ones.
  final VoidCallback? onEdit;
  final ProjectEntryActions actions;

  /// Puts the open time and sales into one invoice draft; offered while there are some.
  final VoidCallback? onInvoice;

  /// Opens its schedule; null where the business does not plan its projects.
  final VoidCallback? onSchedule;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final minutes = projectMinutes(entries);
    final format = appFormatOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(project.title, style: Theme.of(context).textTheme.headlineSmall),
        Text(
          projectSummary(l10n, project, contacts),
        ),
        Wrap(
          children: [
            TextButton.icon(
              key: const ValueKey('project-edit'),
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined),
              label: Text(l10n.projectsEditProject),
            ),
            if (onSchedule != null)
              TextButton.icon(
                key: const ValueKey('project-schedule'),
                onPressed: onSchedule,
                icon: const Icon(Icons.view_timeline_outlined),
                label: Text(l10n.projectScheduleTitle),
              ),
          ],
        ),
        SizedBox(
          width: double.infinity,
          child: Card(
            child: Padding(
              padding: AppSpacing.mdAll,
              child: Text(
                l10n.projectsProgress(
                  format.number(minutes / 60, decimals: 2),
                  project.hours?.toString() ?? l10n.projectsUnlimited,
                  projectMoney(format, projectNetSales(entries, Currencies.minorDigits(format.currencyCode))),
                  switch (project.budget) {
                    final b? => projectMoney(format, b),
                    null => l10n.projectsUnlimited,
                  },
                ),
              ),
            ),
          ),
        ),
        if (onInvoice != null && projectInvoiceable(entries).isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            child: FilledButton.tonalIcon(
              key: const ValueKey('project-invoice'),
              onPressed: onInvoice,
              icon: const Icon(Icons.receipt_long_outlined),
              label: Text(l10n.projectsInvoice),
            ),
          ),
        Wrap(
          spacing: AppSpacing.xs,
          children: [
            for (final kind in ProjectKind.added)
              ActionChip(
                key: ValueKey('project-add-${kind.name}'),
                label: Text(l10n.projectsAddKind(projectKindName(l10n, kind))),
                onPressed: () => onAdd(kind),
              ),
          ],
        ),
        for (final e in entries)
          ProjectEntryCard(
            entry: e,
            supplier: contacts.suppliers[e.supplier],
            actions: actions,
          ),
      ],
    );
  }
}

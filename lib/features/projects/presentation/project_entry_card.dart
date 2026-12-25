// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/time/business_calendar.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project.dart';
import 'project_contacts.dart';
import 'project_entry_line.dart';
import 'project_people_shown.dart';
import 'project_words.dart';

/// One entry of the open project: what it is, when, what it comes to and who does it (a person on the team: the name and
/// the role), and what can be done with it: review the documents made from it, or, while none was made, log it as time,
/// make its drafts or remove it; say that an event was done and who is to do it; order from a supplier on the team. An
/// entry of a kind this app does not know offers nothing.
class ProjectEntryCard extends ConsumerWidget {
  const ProjectEntryCard({
    super.key,
    required this.entry,
    required this.actions,
    required this.people,
    this.supplier,
  });

  final ProjectEntry entry;
  final ProjectEntryActions actions;

  /// Who does the project's work, by name.
  final ProjectPeopleShown people;

  /// The supplier's name, when the entry has one the person may see.
  final String? supplier;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final e = entry;
    return Card(
      key: ValueKey('project-entry-${e.id}'),
      child: Column(
        children: [
          ListTile(
            title: Text(
              e.kind == ProjectKind.partner
                  ? people.nameOf(e.worker) ?? supplier ?? projectKindName(l10n, e.kind)
                  : projectEntryName(l10n, e),
            ),
            subtitle: Text(
              e.kind == ProjectKind.partner
                  ? e.label
                  : projectEntryLine(
                      l10n,
                      appFormatOf(context),
                      ref.watch(businessCalendarProvider),
                      e,
                      supplier,
                      who: people.whoDoes(l10n, e),
                    ),
            ),
          ),
          // of an entry this app does not know nobody can say what an action would do
          if (e.kind != ProjectKind.unknown) Wrap(
            children: [
              if (e.invoice != null)
                TextButton(
                  key: ValueKey('project-entry-invoice-${e.id}'),
                  onPressed: () => actions.openDraft(e),
                  child: Text(l10n.projectsReviewInvoice),
                ),
              if (e.bill != null)
                TextButton(
                  key: ValueKey('project-entry-bill-${e.id}'),
                  onPressed: () => actions.openBill(e),
                  child: Text(l10n.projectsReviewBill),
                ),
              if (e.kind == ProjectKind.partner && e.supplier != null)
                if (actions.order case final order?)
                  TextButton(
                    key: ValueKey('project-entry-order-${e.id}'),
                    onPressed: () => order(e),
                    child: Text(l10n.stockEmptyOrder),
                  ),
              ..._eventActions(l10n),
              if (e.loggable)
                TextButton(
                  key: ValueKey('project-entry-log-${e.id}'),
                  onPressed: () => actions.logTime(e),
                  child: Text(l10n.projectsLogTime),
                ),
              if (e.draftable)
                FilledButton.tonal(
                  key: ValueKey('project-entry-draft-${e.id}'),
                  onPressed: () => actions.bill(e),
                  child: Text(
                    e.makesBothDrafts
                        ? l10n.projectsCreateBothDrafts
                        : l10n.projectsCreateDraft,
                  ),
                ),
              if (e.removable)
                IconButton(
                  key: ValueKey('project-entry-remove-${e.id}'),
                  tooltip: l10n.projectsRemoveEntry,
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => actions.remove(e),
                ),
            ],
          ),
        ],
      ),
    );
  }

  /// That an event was done or is open again, and who is to do it.
  List<Widget> _eventActions(AppLocalizations l10n) => [
    if (people.follows(entry))
      if (entry.done)
        TextButton(
          key: ValueKey('project-entry-reopen-${entry.id}'),
          onPressed: () => actions.reopen(entry),
          child: Text(l10n.bankReopenConfirm),
        )
      else
        TextButton(
          key: ValueKey('project-entry-done-${entry.id}'),
          onPressed: () => actions.done(entry),
          child: Text(l10n.boardPlanDone),
        ),
    if (people.assignable(entry))
      TextButton(
        key: ValueKey('project-entry-assign-${entry.id}'),
        onPressed: () => actions.assign(entry),
        child: Text(l10n.projectsAssign),
      ),
  ];
}

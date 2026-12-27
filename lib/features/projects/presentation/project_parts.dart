// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The parts of a project's page that show its work and its people, and what every part is given.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../domain/project.dart';
import 'project_contacts.dart';
import 'project_entry_card.dart';
import 'project_people_shown.dart';
import 'project_places_part.dart';
import 'project_waiting_time.dart';
import 'project_words.dart';

/// The open project as its page shows it.
class ProjectShown {
  const ProjectShown({
    required this.project,
    required this.entries,
    required this.contacts,
    required this.today,
    this.waiting = const [],
    this.people = const ProjectPeopleShown(),
  });

  final Project project;

  /// Everything on the project, the people on it too.
  final List<ProjectEntry> entries;

  /// The time of members that does not count yet.
  final List<ProjectWaitingTime> waiting;
  final ProjectContacts contacts;

  /// The day in the business, `yyyy-mm-dd`.
  final String today;

  /// Who leads it and who does its work, by name.
  final ProjectPeopleShown people;

  /// The supplier of [e] by name, when the person may see it.
  String? supplierOf(ProjectEntry e) => contacts.suppliers[e.supplier];
}

/// What a person can do on the page of a project.
class ProjectPageActions {
  const ProjectPageActions({
    required this.add,
    required this.invoice,
    required this.edit,
    required this.schedule,
    required this.openWork,
    required this.order,
    required this.entry,
    this.invoiceSelected,
  });

  /// Opens the choice of work for an invoice with the entries of these ids ticked; null on a closed project, and where the
  /// server does not say which work is ready.
  final ValueChanged<Set<String>>? invoiceSelected;

  /// Opens the editor of a new entry of a kind.
  final ValueChanged<ProjectKind> add;

  /// Puts the open time and sales into one invoice draft.
  final VoidCallback invoice;

  /// Opens the editor on the project; null while the values shown are not the server's present ones.
  final VoidCallback? edit;

  /// Opens its schedule; null where the business does not plan its projects.
  final VoidCallback? schedule;

  /// Opens the part with the whole work.
  final VoidCallback openWork;

  /// Opens a new purchase order for the project; null for who may not order, on a closed project, and where the server
  /// keeps no project of an order.
  final VoidCallback? order;
  final ProjectEntryActions entry;
}

/// The work of a project: the kinds of entry to add while it is open, and every entry with what can be done with it.
class ProjectWorkPart extends StatelessWidget {
  const ProjectWorkPart({super.key, required this.shown, required this.actions, required this.list});

  /// The recorded work, narrowed as the page's address says.
  final Widget list;
  final ProjectShown shown;
  final ProjectPageActions actions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!shown.project.closed)
          Wrap(
            spacing: AppSpacing.xs,
            children: [
              for (final kind in ProjectKind.added)
                ActionChip(
                  key: ValueKey('project-add-${kind.name}'),
                  label: Text(l10n.projectsAddKind(projectKindName(l10n, kind))),
                  onPressed: () => actions.add(kind),
                ),
            ],
          ),
        if (!shown.project.closed) ProjectPlacesPart(targets: [projectPlaceTarget(shown.project)]),
        ProjectWaitingPart(
          times: shown.waiting,
          nameOf: (e) => shown.people.nameOf(e.doer?.member),
          onRemove: shown.project.closed ? null : actions.entry.remove,
        ),
        list,
      ],
    );
  }
}

/// The people of a project: its customer, who leads it, the members and then the suppliers, each with what they do.
class ProjectTeamPart extends StatelessWidget {
  const ProjectTeamPart({super.key, required this.shown, required this.actions});

  final ProjectShown shown;
  final ProjectPageActions actions;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final project = shown.project;
    // a name that is not known is left out: the page says when names could not be read
    final customer = projectCustomerText(l10n, project, shown.contacts.customers);
    final lead = project.lead == null ? l10n.visibilityNobody : shown.people.leadName;
    final team = shown.entries.where((e) => e.kind == ProjectKind.partner);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (customer.isNotEmpty) _Person(name: customer, role: l10n.invoicingColCustomer),
        if (lead != null) _Person(name: lead, role: l10n.projectsFieldLead),
        for (final e in team.where((e) => e.worker != null).followedBy(team.where((e) => e.worker == null)))
          ProjectEntryCard(entry: e, supplier: shown.supplierOf(e), people: shown.people, actions: actions.entry),
        if (!project.closed) ...[
          const SizedBox(height: AppSpacing.sm),
          FilledButton.tonalIcon(
            key: const ValueKey('project-team-add'),
            onPressed: () => actions.add(ProjectKind.partner),
            icon: const Icon(Icons.person_add_outlined),
            label: Text(l10n.projectsAddToTeam),
          ),
        ],
      ],
    );
  }
}

/// One of the team by [name], and what they are to the project.
class _Person extends StatelessWidget {
  const _Person({required this.name, required this.role});

  final String name, role;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(title: Text(name), subtitle: Text(role)),
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/business_calendar.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/kit/status_chip.dart';
import '../../../core/ui/open_modal.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project.dart';
import '../domain/project_booking.dart';
import '../providers/project_places.dart';
import 'project_booking_line.dart';
import 'project_contacts.dart';
import 'project_entry_line.dart';
import 'project_milestone_choice.dart';
import 'project_people_shown.dart';
import 'project_team_rate.dart';
import 'project_words.dart';

/// What opens [booking] over a page; null where the reader may not see it or the app has no page for it.
void Function(BuildContext context)? projectBookingOpener(WidgetRef ref, ProjectBooking? booking) {
  final places = ref.read(projectPlacesProvider), id = booking?.id;
  return places == null || id == null ? null : (context) => places.open(context, ref, id);
}

/// Asks whether an entry of a project is to be removed; true when the person says so. Of an entry made of a [booking] it says
/// that the booking stays, and leads to it with [open].
Future<bool> confirmEntryRemoval(
  BuildContext context, {
  ProjectBooking? booking,
  void Function(BuildContext context)? open,
}) async {
  final l10n = context.l10n;
  final answer = await showAppDialog<_Removal>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(l10n.projectsRemoveEntryTitle),
      content: booking == null || booking.gone ? null : Text(l10n.projectsBookingStays),
      actions: [
        if (open != null)
          TextButton(
            key: const ValueKey('project-remove-booking'),
            onPressed: () => Navigator.pop(c, _Removal.booking),
            child: Text(l10n.projectsBookingOpen),
          ),
        TextButton(
          key: const ValueKey('project-remove-confirm'),
          onPressed: () => Navigator.pop(c, _Removal.remove),
          child: Text(l10n.projectsRemove),
        ),
      ],
    ),
  );
  // opened from the page: the question is gone by the time the booking was read
  if (answer == _Removal.booking && context.mounted) open?.call(context);
  return answer == _Removal.remove;
}

/// What the person answers before an entry is taken out: to take it out, or to look at its booking first.
enum _Removal { remove, booking }

/// The tick that puts an entry on an invoice: whether it is [ticked], what a press does, and the [reason] it has none.
typedef ProjectEntryTick = ({bool ticked, String? reason, ValueChanged<bool> onChanged});

/// One entry of the open project: what it is, when, what it comes to and who does it (a person on the team: the name and
/// the role), how far a time or a sale is, and what can be done with it: review the documents made from it, or, while none was made, log it as time,
/// make its drafts or remove it; say that an event was done and who is to do it; order from a supplier on the team. An
/// entry of a kind this app does not know offers nothing.
class ProjectEntryCard extends ConsumerWidget {
  const ProjectEntryCard({
    super.key,
    required this.entry,
    required this.actions,
    required this.people,
    this.supplier,
    this.tick,
  });

  /// The tick before the entry; null where no work is chosen.
  final ProjectEntryTick? tick;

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
            leading: _tickBox(l10n),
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
          if (e.kind == ProjectKind.partner && e.worker != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: ProjectTeamRate(entry: e, name: people.nameOf(e.worker) ?? e.label),
            ),
          if (e.state case final state?)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
                child: StatusChip(
                  key: ValueKey('project-entry-state-${e.id}'),
                  label: projectEntryStateText(l10n, state),
                  tone: _toneOf(state),
                  whole: true,
                ),
              ),
            ),
          if (e.booking case final booking?)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                child: ProjectBookingLine(booking: booking),
              ),
            ),
          ProjectEntryMilestone(entry: e, onChoose: actions.milestone),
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
              ..._newWork(l10n),
              ..._billableAction(l10n),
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

  /// The box of the [tick]; one that cannot be ticked says why to who points at it, holds it or hears the page.
  Widget? _tickBox(AppLocalizations l10n) {
    final tick = this.tick;
    if (tick == null) return null;
    final box = AppCheckbox(
      key: ValueKey('project-entry-tick-${entry.id}'),
      semanticLabel: projectEntryName(l10n, entry),
      value: tick.ticked && tick.reason == null,
      onChanged: tick.reason == null ? tick.onChanged : null,
    );
    return tick.reason == null ? box : Tooltip(message: tick.reason, child: box);
  }

  /// The colour of the word that says how far a time or a sale is.
  static StatusTone _toneOf(ProjectEntryState state) => switch (state) {
    ProjectEntryState.ready => StatusTone.due,
    ProjectEntryState.invoiced => StatusTone.ok,
    ProjectEntryState.inReview || ProjectEntryState.notBillable || ProjectEntryState.unknown => StatusTone.info,
  };

  /// What makes something new of the entry: time of an event, and the draft documents. None on a closed project.
  List<Widget> _newWork(AppLocalizations l10n) => [
    if (actions.logTime case final logTime? when entry.loggable)
      TextButton(
        key: ValueKey('project-entry-log-${entry.id}'),
        onPressed: () => logTime(entry),
        child: Text(l10n.projectsLogTime),
      ),
    if (actions.bill case final bill? when entry.draftable)
      FilledButton.tonal(
        key: ValueKey('project-entry-draft-${entry.id}'),
        onPressed: () => bill(entry),
        child: Text(entry.makesBothDrafts ? l10n.projectsCreateBothDrafts : l10n.projectsCreateDraft),
      ),
  ];

  /// That nobody is billed for a time or a sale that is ready, or that somebody is again.
  List<Widget> _billableAction(AppLocalizations l10n) {
    final set = actions.setBillable;
    if (set == null) return const [];
    return switch (entry.state) {
      ProjectEntryState.ready => [
        TextButton(
          key: ValueKey('project-entry-not-billable-${entry.id}'),
          onPressed: () => set(entry, billable: false),
          child: Text(l10n.projectsNotBillable),
        ),
      ],
      ProjectEntryState.notBillable => [
        TextButton(
          key: ValueKey('project-entry-billable-${entry.id}'),
          onPressed: () => set(entry, billable: true),
          child: Text(l10n.projectsBillable),
        ),
      ],
      _ => const [],
    };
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

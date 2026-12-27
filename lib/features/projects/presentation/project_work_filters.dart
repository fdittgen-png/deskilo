// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The filters over the work of a project: side by side where the page is wide, behind one button with their number on a
// phone. Each choice is applied at once; the page keeps them in its address.
import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/help/help_anchors_money.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/board/board_filters.dart';
import '../../../core/ui/dropdown_field.dart';
import '../../../core/ui/form_kit.dart';
import '../../../l10n/app_localizations.dart';
import '../domain/project_work_filter.dart';
import 'project_period_field.dart';
import 'project_words.dart';

/// The narrowest page that has room for the filters side by side.
const _wide = 600.0;

/// The width of one choice among the others on a wide page.
const _choiceWidth = 220.0;

/// The choices beside the period: of the [people] and the [milestones] by their ids and names; null for the milestones where
/// the business has none. A name that is gone stays among them as long as the filter names it.
List<BoardFilterChoice<ProjectWorkFilter>> projectWorkChoices(
  AppLocalizations l10n,
  ProjectWorkFilter filter, {
  required Map<String, String> people,
  required Map<String, String>? milestones,
}) {
  /// [names] and the [chosen] one, also when it is not among them.
  Map<String, String> withChosen(Map<String, String> names, String? chosen) => {
    ...names,
    if (chosen != null && !names.containsKey(chosen)) chosen: l10n.projectWorkGone,
  };
  return [
    BoardFilterChoice(
      ProjectWorkFilter.personKey,
      l10n.refFacetPerson,
      withChosen(people, filter.person),
      chosen: filter.person,
      choose: filter.by,
    ),
    if (milestones != null)
      BoardFilterChoice(
        ProjectWorkFilter.milestoneKey,
        l10n.projectMilestoneColumn,
        withChosen(milestones, filter.milestone),
        chosen: filter.milestone,
        choose: filter.forMilestone,
      ),
    BoardFilterChoice(
      ProjectWorkFilter.kindKey,
      l10n.myReservationsColumnKind,
      {for (final kind in ProjectWorkFilter.kinds) kind.name: projectKindName(l10n, kind)},
      chosen: filter.kind?.name,
      choose: (name) => filter.ofKind(ProjectWorkFilter.kinds.where((k) => k.name == name).firstOrNull),
    ),
    BoardFilterChoice(
      ProjectWorkFilter.stateKey,
      l10n.projectMilestoneColumnState,
      {for (final state in ProjectWorkFilter.states) state.wire: projectEntryStateText(l10n, state)},
      chosen: filter.state?.wire,
      choose: (wire) => filter.inState(ProjectWorkFilter.states.where((s) => s.wire == wire).firstOrNull),
    ),
  ];
}

/// The filters of the work list, and the way to take them all off while one is set.
class ProjectWorkFilters extends StatelessWidget {
  const ProjectWorkFilters({super.key, required this.filter, required this.choicesOf, required this.onChanged});

  final ProjectWorkFilter filter;

  /// The choices over a filter, beside its period.
  final List<BoardFilterChoice<ProjectWorkFilter>> Function(ProjectWorkFilter filter) choicesOf;
  final ValueChanged<ProjectWorkFilter> onChanged;

  /// Opens the filters as a short task.
  void _open(BuildContext context) => unawaited(
    openBoardFilters<ProjectWorkFilter>(
      context,
      filter: filter,
      onChanged: onChanged, // recorder-key-exempt: the fields of the task carry the keys
      fields: (context, filter, onChanged) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ProjectPeriodField(
            key: const ValueKey('project-work-sheet-period'),
            period: filter.period,
            onChanged: (period) => onChanged(filter.within(period)),
          ),
          const FormGap(),
          choiceFields(choicesOf)(context, filter, onChanged),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final clear = filter.count == 0
        ? null
        : TextButton(
            key: const ValueKey('project-work-clear'),
            onPressed: () => onChanged(const ProjectWorkFilter()),
            child: Text(l10n.refFilterClear),
          );
    return LayoutBuilder(
      builder: (context, box) => Wrap(
        spacing: AppSpacing.sm,
        runSpacing: AppSpacing.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // content-fit: the choices stand side by side where the list itself has room, also beside the projects table
          if (box.maxWidth < _wide)
            OutlinedButton.icon(
              key: const ValueKey('project-work-filter'),
              onPressed: () => _open(context),
              icon: const Icon(Icons.filter_list),
              label: Text(l10n.projectWorkFilters(filter.count)),
            )
          else ...[
            ProjectPeriodField(
              key: const ValueKey('project-work-period'),
              period: filter.period,
              onChanged: (period) => onChanged(filter.within(period)),
            ),
            for (final choice in choicesOf(filter))
              SizedBox(
                width: _choiceWidth,
                child: AppDropdownField<String?>(
                  key: ValueKey('project-work-${choice.name}'),
                  label: choice.label,
                  value: choice.chosen,
                  items: [
                    (null, l10n.calendarDeskAll),
                    for (final MapEntry(:key, :value) in choice.values.entries) (key, value),
                  ],
                  onChanged: (value) => onChanged(choice.choose(value)),
                ),
              ),
          ],
          ?clear,
          HelpDot(l10n.projectsTabWork, anchor: MoneyHelpAnchor.invoicingProjectReport),
        ],
      ),
    );
  }
}

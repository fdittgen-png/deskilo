// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who leads a class, as a form's field: the teachers and organisers in their order, the first the lead. The timetable's
// sheet and the form of one date share it.
import 'package:flutter/material.dart';

import '../../../core/help/help_anchors.dart';
import '../../../core/help/help_dot.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/adaptive/task_surface.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/session_leaders.dart';
import '../domain/session_resources.dart' show SessionPractitioner;

/// The people who lead a class: each with their role and their place in the order, and the choice of who joins them. With
/// nobody chosen it offers those who give the class, so the first person is one tap.
class SessionLeadersField extends StatelessWidget {
  const SessionLeadersField({
    required this.leaders,
    required this.practitioners,
    required this.serviceId,
    required this.max,
    required this.onChanged,
    required this.fieldKey,
    required this.keyPrefix,
    this.teacherWord,
    super.key,
  });

  final List<SessionLeader> leaders;

  /// What the activity of the class calls who teaches it; null: a teacher.
  final String? teacherWord;

  /// The business's practitioners, those no longer active included: they still name a leader.
  final List<SessionPractitioner> practitioners;

  /// The class led; empty while none is chosen, when anybody may teach.
  final String serviceId;

  /// The most people who may lead one class.
  final int max;
  final ValueChanged<List<SessionLeader>> onChanged;

  /// Where the form names a problem of the leaders.
  final String fieldKey;

  /// What the keys of the controls start with, one per form.
  final String keyPrefix;

  bool _gives(String id) =>
      serviceId.isEmpty || practitioners.any((p) => p.id == id && p.serviceIds.contains(serviceId));

  /// The name to show for [leader]: the practitioner's, or the one read with the class when they are not listed any more.
  String _name(SessionLeader leader) =>
      practitioners.where((p) => p.id == leader.practitionerId).firstOrNull?.displayName ?? leader.name;

  void _change(BuildContext context, List<SessionLeader> next) {
    TaskSession.maybeOf(context)?.markChanged();
    FormErrorsScope.maybeOf(context)?.onEdit(fieldKey);
    onChanged(next);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final full = leaders.length >= max;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(l10n.sessionLeadersTitle, style: theme.textTheme.titleSmall)),
            HelpDot(l10n.sessionLeadersTitle, anchor: HelpAnchor.sessionTimetableLeaders),
          ],
        ),
        for (final (i, leader) in leaders.indexed)
          _LeaderRow(
            // the row, and the button that has the focus in it, follow the person when the order changes
            key: ValueKey('$keyPrefix-leader-${leader.practitionerId}'),
            keyPrefix: '$keyPrefix-leader-${leader.practitionerId}',
            teacherWord: teacherWord,
            leader: leader,
            name: _name(leader),
            leads: i == 0 && leader.teaches,
            roles: {
              if (leader.teaches || _gives(leader.practitionerId)) LeaderRole.teacher,
              // the only teacher stays one: somebody has to lead
              if (!leader.teaches || leaders.where((l) => l.teaches).length > 1) LeaderRole.organiser,
            },
            onRole: (role) => _change(context, leaders.withRole(leader.practitionerId, role)),
            onUp: leaders.canMove(i, -1) ? () => _change(context, leaders.moving(i, -1)) : null,
            onDown: leaders.canMove(i, 1) ? () => _change(context, leaders.moving(i, 1)) : null,
            onOut: () => _change(context, leaders.without(leader.practitionerId)),
          ),
        if (full)
          Text(l10n.refusalSessionLeadersTooMany(max), key: ValueKey('$keyPrefix-leaders-most'))
        else
          _adding(context),
        FieldProblem(key: ValueKey('$keyPrefix-practitioner-error'), fieldKey: fieldKey),
      ],
    );
  }

  /// The people not in the list yet: those who give the class join as teachers, the others as organisers.
  Widget _adding(BuildContext context) {
    final l10n = context.l10n;
    final held = {for (final l in leaders) l.practitionerId};
    final choices = [
      for (final p in practitioners)
        if (!p.retired && !held.contains(p.id) && (leaders.isNotEmpty || _gives(p.id))) p,
    ];
    if (choices.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (leaders.isNotEmpty) ...[
          const FormGap(),
          Text(l10n.sessionTimetableAddShort, style: Theme.of(context).textTheme.labelLarge),
        ],
        AppChoiceChips<String>(
          key: ValueKey('$keyPrefix-practitioner-chips'),
          choices: [
            for (final p in choices)
              AppChoice(
                value: p.id,
                label: _gives(p.id) ? p.displayName : l10n.sessionLeadersAsOrganiser(p.displayName),
                key: ValueKey('$keyPrefix-practitioner-${p.id}'),
              ),
          ],
          selected: null,
          onSelected: (id) => _change(
            context,
            leaders.adding(SessionLeader(id, role: _gives(id) ? LeaderRole.teacher : LeaderRole.organiser)),
          ),
        ),
      ],
    );
  }
}

/// One person who leads the class: their name, their role, and the buttons that move them or take them out.
class _LeaderRow extends StatelessWidget {
  const _LeaderRow({
    required this.keyPrefix,
    required this.leader,
    required this.name,
    required this.leads,
    required this.roles,
    required this.onRole,
    required this.onUp,
    required this.onDown,
    required this.onOut,
    this.teacherWord,
    super.key,
  });

  final String? teacherWord;
  final String keyPrefix;
  final SessionLeader leader;
  final String name;

  /// Whether they are the lead.
  final bool leads;

  /// The roles they may have here.
  final Set<LeaderRole> roles;
  final ValueChanged<LeaderRole> onRole;
  final VoidCallback? onUp;
  final VoidCallback? onDown;
  final VoidCallback onOut;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.sm),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(name, style: theme.textTheme.bodyLarge),
          if (leads)
            Text(
              l10n.sessionLeadersLead,
              key: ValueKey('$keyPrefix-leads'),
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.primary),
            ),
          Wrap(
            spacing: AppSpacing.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              AppChoiceChips<LeaderRole>(
                key: ValueKey('$keyPrefix-role'),
                choices: [
                  AppChoice(
                    value: LeaderRole.teacher,
                    label: teacherWord ?? l10n.sessionLeadersTeacher,
                    key: ValueKey('$keyPrefix-teacher'),
                    enabled: roles.contains(LeaderRole.teacher),
                  ),
                  AppChoice(
                    value: LeaderRole.organiser,
                    label: l10n.sessionLeadersOrganiser,
                    key: ValueKey('$keyPrefix-organiser'),
                    enabled: roles.contains(LeaderRole.organiser),
                  ),
                ],
                selected: leader.role,
                onSelected: onRole,
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    key: ValueKey('$keyPrefix-up'),
                    tooltip: l10n.sessionLeadersMoveUp(name),
                    icon: const Icon(Icons.arrow_upward),
                    onPressed: onUp,
                  ),
                  IconButton(
                    key: ValueKey('$keyPrefix-down'),
                    tooltip: l10n.sessionLeadersMoveDown(name),
                    icon: const Icon(Icons.arrow_downward),
                    onPressed: onDown,
                  ),
                  IconButton(
                    key: ValueKey('$keyPrefix-out'),
                    tooltip: l10n.sessionLeadersTakeOut(name),
                    icon: const Icon(Icons.person_remove_outlined),
                    onPressed: onOut,
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

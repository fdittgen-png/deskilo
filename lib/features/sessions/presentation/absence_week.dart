// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who is away in a week, for whoever plans: each person with their days shaded and the one word "away".
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/state/keeps_shown_people.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/theme/app_radius.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/time/calendar_days.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/member_absences.dart';
import '../providers/member_absence_providers.dart';
import 'absence_words.dart';

/// The people other than the reader who are away in the week from [weekStart]; it takes no room while there is none.
class AbsenceWeek extends ConsumerWidget {
  const AbsenceWeek({super.key, required this.workspaceId, required this.weekStart});

  final String workspaceId;
  final DateTime weekStart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final days = (workspaceId: workspaceId, from: weekStart, to: addCalendarDays(weekStart, 6));
    final read = ref.watch(absencesProvider(days)).shownRead(keep: ref.watch(keepsShownPeopleProvider)).settled;
    final people = <String, List<MemberAbsence>>{};
    for (final a in read ?? const <MemberAbsence>[]) { // empty-ok: the week is shown before its absences are read
      // what is only asked for takes nothing and is shown to whoever decides, on the request
      if (!a.mine && (a.takesTime || a.state == AbsenceState.ended)) people.putIfAbsent(a.memberId, () => []).add(a);
    }
    if (people.isEmpty) return const SizedBox.shrink();
    return Column(
      key: const ValueKey('absence-week'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const FormGap(),
        Text(context.l10n.absenceWeek, style: Theme.of(context).textTheme.titleSmall),
        for (final absences in people.values) _PersonWeek(absences: absences, weekStart: weekStart),
      ],
    );
  }
}

/// The week of one person: their name, "away", and the seven days with the ones they are away on shaded.
class _PersonWeek extends StatelessWidget {
  const _PersonWeek({required this.absences, required this.weekStart});

  /// The absences of one person that touch the week, at least one.
  final List<MemberAbsence> absences;
  final DateTime weekStart;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final format = businessClockFormatOf(context);
    // the days on the business's own clock, compared without a zone
    DateTime wall(DateTime instant) {
      final w = format.wall(instant);
      return DateTime(w.year, w.month, w.day, w.hour, w.minute);
    }

    bool away(DateTime day) => absences.any((a) {
      final end = a.endsAt;
      return wall(a.startsAt).isBefore(addCalendarDays(day, 1)) && (end == null || wall(end).isAfter(day));
    });
    final week = [for (var i = 0; i < 7; i++) addCalendarDays(weekStart, i)];
    final person = absences.first.person;
    final said = [
      for (final a in absences) absenceWhen(l10n, format, a),
    ].join(', ');
    return Semantics(
      container: true,
      button: true,
      label: l10n.absenceSpoken(person, l10n.absenceAway, said),
      excludeSemantics: true,
      // recorder-key-exempt: the row inside it is the control and carries the key
      onTap: () => _open(context),
      child: InkWell(
        key: ValueKey('absence-person-${absences.first.memberId}'),
        onTap: () => _open(context),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: AppSpacing.sm,
                children: [
                  Text(person, style: theme.textTheme.titleSmall),
                  Text(l10n.absenceAway, key: ValueKey('absence-away-${absences.first.memberId}')),
                ],
              ),
              Text(said, style: theme.textTheme.bodySmall),
              const SizedBox(height: AppSpacing.xs),
              Row(
                children: [
                  for (final day in week)
                    Expanded(
                      child: Container(
                        key: ValueKey('absence-day-${absences.first.memberId}-${absenceDay(day)}'),
                        margin: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
                        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          borderRadius: AppRadius.smAll,
                          color: away(day) ? theme.colorScheme.surfaceContainerHighest : null,
                          border: Border.all(color: theme.colorScheme.outlineVariant),
                        ),
                        child: Text('${day.day}', style: theme.textTheme.labelSmall),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Opens the absence that starts first, with the sessions it touches.
  void _open(BuildContext context) => unawaited(context.push(Routes.absenceOf(absences.first.id)));
}

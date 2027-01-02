// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The courses somebody cancelled and still owes, below the people of the roster of their first session, and on the page of
// an appointment the late cancellation it was given up by: the place is gone, the amount is not, and it is settled here as
// a place is.
import 'package:flutter/material.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/session_roster.dart';
import 'roster_place_payment.dart';

/// The courses given up on [roster] that are still owed, each with its person, its amount and what settles it; nothing
/// when there is none, or when the roster does not tell this reader.
class RosterCourseOwed extends StatelessWidget {
  const RosterCourseOwed({required this.roster, required this.workspaceId, super.key});

  final SessionRoster roster;
  final String workspaceId;

  @override
  Widget build(BuildContext context) {
    if (roster.courseOwed.isEmpty) return const SizedBox.shrink();
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        Text(
          // a session has the one or the other: no appointment belongs to a course
          roster.courseOwed.first.lateAppointment
              ? context.l10n.rosterCancelledOwedTitle
              : context.l10n.rosterCourseOwedTitle,
          key: const ValueKey('roster-course-owed'),
          style: text.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final owed in roster.courseOwed)
          Card(
            key: ValueKey('roster-course-owed-${owed.bookingId}'),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(owed.person, style: text.titleSmall),
                  RosterPlacePayment.ofCourse(owed: owed, workspaceId: workspaceId),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

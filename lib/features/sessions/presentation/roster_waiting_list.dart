// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who waits for a place, below the people of the roster (#5759). A freed place is offered to the first in line for a while, and
// the app tells them; somebody who does not use the app hears nothing of it, so the desk sees here whom to call, and until when.
import 'package:flutter/material.dart';

import '../../../core/i18n/app_format.dart';
import '../../../core/i18n/format_controller.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/session_roster.dart';

/// The waiting list of [roster], first whoever a freed place is held for; nothing when nobody waits, or once the session is over.
class RosterWaitingList extends StatelessWidget {
  const RosterWaitingList({required this.roster, super.key});

  final SessionRoster roster;

  @override
  Widget build(BuildContext context) {
    if (roster.waiting.isEmpty || roster.closed) return const SizedBox.shrink();
    final l10n = context.l10n;
    final text = Theme.of(context).textTheme;
    final format = businessClockFormatOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const FormGap(),
        Text(l10n.sessionRosterWaitingTitle, key: const ValueKey('roster-waiting'), style: text.titleMedium),
        const SizedBox(height: AppSpacing.sm),
        for (final w in roster.waiting)
          Card(
            key: ValueKey('roster-waiting-${w.bookingId}'),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(w.person, style: text.titleSmall),
                  Text(switch ((w.offeredUntil, w.position)) {
                    (final until?, _) => l10n.sessionRosterWaitingOffered(
                      '${format.dates(DateShape.weekdayDate).format(format.wall(until))}, ${format.time(until)}',
                    ),
                    (_, final position?) => l10n.sessionRosterWaitingPosition(position),
                    _ => l10n.sessionRosterWaitingNoNumber,
                  }),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

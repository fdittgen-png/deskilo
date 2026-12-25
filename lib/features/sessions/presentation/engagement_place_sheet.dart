// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rooms and the hours of one engagement, over the practitioner's sheet: none chosen is every room, no hours are the
// practitioner's own. What is confirmed here is kept in that sheet and saved with it.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/l10n/context_l10n.dart';
import '../../../core/state/settled_value.dart';
import '../../../core/text/collation.dart';
import '../../../core/ui/async_read_body.dart';
import '../../../core/ui/form_choice_controls.dart';
import '../../../core/ui/form_kit.dart';
import '../domain/practitioner_engagements.dart';
import '../providers/session_providers.dart';
import 'practitioner_hours_fields.dart';

/// Asks for the rooms and the hours of an engagement that is for [place] now; [hours] holds its week and is let go with the
/// sheet. Null when the person closes it.
Future<EngagementPlace?> showEngagementPlaceSheet(
  BuildContext context, {
  required String workspaceId,
  required EngagementPlace place,
  required PractitionerHoursDraft hours,
}) async {
  final l10n = context.l10n;
  final rooms = {...place.roomIds};
  final done = await showAppFormSheet(
    context,
    AppFormSheet(
      title: l10n.sessionEngagementPlace,
      submitLabel: MaterialLocalizations.of(context).okButtonLabel,
      submitKey: const ValueKey('engagement-place-save'),
      onDispose: hours.dispose,
      // each span says its own problem under it
      validate: () => {if (!hours.check()) 'engagementHours': l10n.sessionHoursInvalid},
      onSubmit: () async {
        place = (roomIds: rooms, hours: hours.weekly);
        return null;
      },
      builder: (context, refresh) => [
        Text(l10n.biSalesKindOffice, style: Theme.of(context).textTheme.titleSmall),
        const FormGap.small(),
        _EngagementRooms(
          workspaceId: workspaceId,
          held: place.roomIds,
          chosen: rooms,
          onToggled: (id) {
            if (!rooms.remove(id)) rooms.add(id);
            refresh();
          },
        ),
        const FormGap(),
        Text(l10n.sessionHoursWeekly, style: Theme.of(context).textTheme.titleSmall),
        const FormGap.small(),
        WeeklyHoursFields(draft: hours, none: l10n.sessionEngagementHoursNone, keyPrefix: 'engagement-hours'),
        const FieldProblem(fieldKey: 'engagementHours'),
      ],
    ),
  );
  return done ? place : null;
}

/// The rooms in use, and those the engagement has already, to choose from.
class _EngagementRooms extends ConsumerWidget {
  const _EngagementRooms({
    required this.workspaceId,
    required this.held,
    required this.chosen,
    required this.onToggled,
  });

  final String workspaceId;

  /// The rooms it has: one out of use stays to be taken away.
  final Set<String> held;
  final Set<String> chosen;
  final ValueChanged<String> onToggled;

  @override
  Widget build(BuildContext context, WidgetRef ref) => AsyncReadBody<List<SessionRoom>>.part(
    value: ref.watch(sessionRoomsProvider(workspaceId)).settledRead,
    onRetry: () => ref.invalidate(sessionRoomsProvider(workspaceId)),
    data: (all) {
      final offered = [
        for (final r in all)
          if (!r.retired || held.contains(r.id)) r,
      ]..sort((a, b) => compareNames(a.name, b.name));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (offered.isNotEmpty)
            AppFilterChips<String>(
              key: const ValueKey('engagement-rooms'),
              choices: [
                for (final r in offered) AppChoice(value: r.id, label: r.name, key: ValueKey('engagement-room-${r.id}')),
              ],
              selected: chosen,
              onToggled: onToggled,
            ),
          if (chosen.isEmpty)
            Text(
              context.l10n.serviceActivityAllRooms,
              key: const ValueKey('engagement-rooms-all'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
        ],
      );
    },
  );
}

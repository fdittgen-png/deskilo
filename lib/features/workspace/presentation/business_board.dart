// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What every board of a business starts from: its own clock, when it is open, and what it set for its calendars.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../../core/i18n/format_controller.dart';
import '../../../core/i18n/week_start.dart';
import '../../../core/state/kept_unless_refused.dart';
import '../../../core/ui/board/board_preferences.dart';
import '../../../core/ui/board/board_zones.dart';
import '../providers/workspace_providers.dart';

typedef BusinessBoard = ({
  BusinessZone zone,
  OpenHours hours,
  BoardOptions options,
  bool compact,
  CalendarColour colour,
});

/// The board of the active business; null until the business is read.
///
/// The one last read stays while the business is read again after a change of its row: a page would otherwise be made anew,
/// without its days and what is open on it, at every such change. A refusal ends it, and another business's never stands in.
BusinessBoard? businessBoardOf(WidgetRef ref) {
  final business = keptUnlessRefused(ref.watch(workspaceContextProvider)).value;
  final active = ref.watch(currentWorkspaceProvider.select((read) => read.value?.id));
  if (business == null || business.target.workspaceId != active) return null;
  final calendar = business.calendar;
  final settings = ref.watch(boardPreferencesProvider), hours = openHoursOf(calendar);
  return (
    zone: BusinessZone(calendar),
    hours: hours,
    options: settings.options(
      hours: hours,
      firstWeekday: weekStartOf(ref.watch(appFormatProvider)),
      grid: ref.watch(bookingGranularityProvider).value?.stepMinutes ?? 1,
      atLeast: ref.watch(bookingPoliciesProvider).value?.minDurationMinutes ?? 0,
    ),
    compact: settings.compact,
    colour: settings.colour,
  );
}

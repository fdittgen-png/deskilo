// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Which kinds of entries a calendar asks for, and in which order it offers them. Pure: no widget, no provider.
import '../../../../../core/calendar/calendar_item.dart';

/// The kinds to ask for: null means "everything the workspace offers", which is not the same as everything the
/// server knows. #843 -- with decisions off the timeline, the query never asks for them. #5012 -- nor for the
/// projects' work, which the app reads itself: chosen alone, the server is asked for nothing.
Set<CalendarKind>? askedCalendarKinds(Set<CalendarKind>? chosen, {required bool validations}) {
  if (chosen != null) return {...chosen}..remove(CalendarKind.project);
  if (validations) return null;
  return CalendarKind.values.toSet()..remove(CalendarKind.validation)..remove(CalendarKind.project);
}

/// #5012 -- the kinds in the order of the filter chips: the projects' work directly beside the classes, every other
/// kind where it always stood.
final List<CalendarKind> calendarChipOrder = [
  for (final kind in CalendarKind.values)
    if (kind != CalendarKind.project) ...[kind, if (kind == CalendarKind.session) CalendarKind.project],
];

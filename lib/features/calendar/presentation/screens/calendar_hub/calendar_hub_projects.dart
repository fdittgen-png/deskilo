// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S2) -- the projects' dated work in the hub, apart from its state: the app hands the reading
// ([CalendarProjects]); the hub's filters and whose calendar it is decide whether it is shown.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/calendar/calendar_item.dart';
import '../../../../../core/calendar/calendar_projects.dart';

/// The projects' work the hub shows for [query], and the failure to say when it could not be read. None when the
/// app gave no reading, the person may not see the projects, the [kinds] chosen leave them out, or the calendar is
/// another member's ([memberId]): the projects are the business's, not that member's.
({List<CalendarItem> items, Object? error}) hubProjects(
  WidgetRef ref,
  CalendarProjects? projects,
  CalendarQuery query, {
  required Set<CalendarKind>? kinds,
  required String? memberId,
}) {
  const none = (items: <CalendarItem>[], error: null);
  if (projects == null || memberId != null || !projects.offered(ref)) return none;
  if (kinds != null && !kinds.contains(CalendarKind.project)) return none;
  final read = projects.items(ref, query.from, query.to);
  return (items: read.value ?? const [], error: read.hasError && !read.hasValue ? read.error : null);
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S2) -- the projects' dated work in the hub, apart from its state: the app hands the reading
// ([CalendarProjects]); the hub's filters and whose calendar it is decide whether it is shown.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/calendar/calendar_item.dart';
import '../../../../../core/calendar/calendar_projects.dart';

/// The projects' work the hub shows for [query], and the failure to say when it could not be read: on the person's own
/// calendar all of it; on another member's ([memberId]) the work that member recorded, planned or spent. None when
/// the app gave no reading, the person may not see the projects, or the [kinds] chosen leave them out.
({List<CalendarItem> items, Object? error}) hubProjects(
  WidgetRef ref,
  CalendarProjects? projects,
  CalendarQuery query, {
  required Set<CalendarKind>? kinds,
  required String? memberId,
}) {
  const none = (items: <CalendarItem>[], error: null);
  if (projects == null || !projects.offered(ref)) return none;
  if (kinds != null && !kinds.contains(CalendarKind.project)) return none;
  final read = projects.items(ref, query.from, query.to, memberId: memberId);
  // a failed read is said (the hub's banner, with Try again), never an empty section; still reading shows none yet
  if (read.hasValue) return (items: read.requireValue, error: null);
  // #4414 kept: the failure is handed to the hub, which shows it with ReadFailureBanner
  if (read.hasError) return (items: const <CalendarItem>[], error: read.error);
  return none;
}

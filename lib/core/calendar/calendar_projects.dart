// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5012 (S2) -- the projects' dated work on the calendar, handed to the hub by the app: the calendar does not import
// the projects, and the projects do not import the calendar. The app says who may see it and reads it for a range.
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'calendar_item.dart';

/// The projects' dated work the calendar shows in its own section.
class CalendarProjects {
  const CalendarProjects({required this.offered, required this.items, required this.retry});

  /// Whether the person may see the projects; the kind's chip and the section follow it.
  final bool Function(WidgetRef ref) offered;

  /// The dated work in the half-open UTC range `[from, to)`, as calendar items of [CalendarKind.project]: all of it,
  /// or with a [memberId] the work that member does (from a server that does not say who does it, the work they recorded).
  final AsyncValue<List<CalendarItem>> Function(WidgetRef ref, DateTime from, DateTime to, {String? memberId}) items;

  /// Reads the work again after a failed read.
  final void Function(WidgetRef ref) retry;
}

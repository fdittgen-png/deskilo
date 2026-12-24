// SPDX-License-Identifier: AGPL-3.0-or-later
/// The model under a schedule board: days, items and resources, overlap packing, opening hours, checked and undoable
/// changes, iCalendar export and the critical path. Pure Dart: the host owns its records, its words, its clock and its
/// server; the package only computes.
library;

export 'src/change.dart';
export 'src/day.dart';
export 'src/edit_session.dart';
export 'src/icalendar.dart';
export 'src/item.dart';
export 'src/open_hours.dart';
export 'src/packing.dart';
export 'src/period.dart';
export 'src/plan.dart';
export 'src/spot.dart';
export 'src/zone.dart';

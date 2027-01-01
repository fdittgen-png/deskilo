// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Asked at the start of the web app, before there is a provider; it belongs to the first download and reaches nothing else of a visit.
import '../time/clock.dart' show SystemClock;
import 'data/look_visit.dart';
import 'look_tab.dart';

/// Whether this tab is in a visit to the made-up businesses, or at the end of one. Whoever opens the page of the scenarios, [atDoor],
/// is done with a visit that ended.
bool lookVisitGoesOn({bool atDoor = false}) {
  final kept = LookVisit.fromTab(readLookTab(), const SystemClock().now());
  if (kept == null) return false;
  if (!atDoor || kept.ended == null) return true;
  writeLookTab(null);
  return false;
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk walk's lists (walked_routes.dart) in slices, one test file each.
// The first list (deskWalkPages) is cut by module into the money pages, the
// settings pages and the rest; the second list (deskWalkMorePages) is the
// fourth. Each is cut into DeskGuardList.slices contiguous slices: slice 1
// of a list is desk_guard_<list>_pages_test.dart (for the rest,
// desk_guard_pages_test.dart, which also holds the checks that hold for every
// list), slice n is desk_guard_<list>_pages_<n>_test.dart.
//
// A test process grows with every page it walks (about six megabytes per
// test, measured, and not from the image cache), and the guarded runner
// holds three such processes at once beside the compiler under its 5 GB
// limit. Each slice keeps to about 45 tests (about 0.8 GB), so a whole
// test/ux run fits. Every page of a list is in exactly one slice.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'desk_walk_kit.dart';
import 'experience_guards.dart';
import 'walked_routes.dart';

/// The lists the desk walk is cut into, and how many slices each has.
enum DeskGuardList {
  /// The money pages of the first list.
  money({'money'}, 11),

  /// The settings pages of the first list.
  settings({'settings'}, 6),

  /// The pages of the first list the money and settings lists leave.
  rest({}, 7),

  /// The second list, the routes the first left out; walked without sheets.
  more({}, 5);

  const DeskGuardList(this.modules, this.slices);

  /// The modules this list's pages are filed under; empty for the rest.
  final Set<String> modules;

  /// How many slices, one test file each, this list is cut into.
  final int slices;

  /// Whether the walk writes this list's sheets (SHEET=1): the pictures are
  /// those of the first list.
  bool get pictured => this != more;

  /// Every page of this list, in the order of walked_routes.dart.
  List<DeskWalkPage> get pages => switch (this) {
    more => deskWalkMorePages,
    rest => [
      for (final page in deskWalkPages)
        if (!money.modules.contains(page.$3) &&
            !settings.modules.contains(page.$3))
          page,
    ],
    _ => [
      for (final page in deskWalkPages)
        if (modules.contains(page.$3)) page,
    ],
  };

  /// The [slice]-th of [slices] contiguous runs of [pages], from 0: the runs
  /// differ by at most one page, and together they are [pages] in order.
  List<DeskWalkPage> slicePages(int slice) {
    final all = pages;
    final start = all.length * slice ~/ slices;
    final end = all.length * (slice + 1) ~/ slices;
    return all.sublist(start, end);
  }
}

/// The desk walk of the [slice]-th slice of [list], from 0, with its sheets
/// when the list is pictured.
void runDeskGuardSlice(DeskGuardList list, int slice) {
  setUpAll(() => loadSheetFonts(always: true));
  // A sheet runs on the real clock, where the records table's read of its
  // saved columns needs a store to answer.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  runDeskWalk(list.slicePages(slice), pictures: list.pictured);
}

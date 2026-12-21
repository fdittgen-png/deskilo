// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The desk walk's lists (walked_routes.dart) in parts, one test file each.
// The first list (deskWalkPages) is cut by module and then into slices: the
// money pages into desk_guard_money_pages_test.dart and
// desk_guard_money_pages_2_test.dart to _6, the settings pages into
// desk_guard_settings_pages_test.dart, _2 and _3, and the modules the other
// parts leave into desk_guard_pages_test.dart (which also holds the checks
// that hold for every list) and desk_guard_rest_pages_2_test.dart to _4. The
// second list (deskWalkMorePages) is cut into deskWalkMoreParts slices:
// desk_guard_more_pages_test.dart, _2 and _3.
//
// A test process grows with every page it walks (about six megabytes per
// test, measured), and the guarded runner holds three such processes at once
// under its memory limit: each part keeps to about nine pages, so a whole
// test/ux run fits. Every page of a list is in exactly one part.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'desk_walk_kit.dart';
import 'experience_guards.dart';
import 'walked_routes.dart';

/// The parts of [deskWalkPages]: the module a page's sheet is filed under,
/// then one slice of that module's pages.
enum DeskGuardPart {
  money1({'money'}, 0, 6),
  money2({'money'}, 1, 6),
  money3({'money'}, 2, 6),
  money4({'money'}, 3, 6),
  money5({'money'}, 4, 6),
  money6({'money'}, 5, 6),
  settings1({'settings'}, 0, 3),
  settings2({'settings'}, 1, 3),
  settings3({'settings'}, 2, 3),

  /// Every module the parts above leave, slice 1 of 4.
  rest1({}, 0, 4),

  /// Every module the parts above leave, slice 2 of 4.
  rest2({}, 1, 4),

  /// Every module the parts above leave, slice 3 of 4.
  rest3({}, 2, 4),

  /// Every module the parts above leave, slice 4 of 4.
  rest4({}, 3, 4);

  const DeskGuardPart(this.modules, this.slice, this.slices);

  /// The modules this part's pages are filed under; empty for the modules no
  /// other part names.
  final Set<String> modules;

  /// Which slice of its modules' pages this part walks, from 0.
  final int slice;

  /// How many slices its modules' pages are cut into.
  final int slices;

  /// The pages of [deskWalkPages] this part walks.
  List<DeskWalkPage> get pages => deskWalkSlice(
    [
      for (final page in deskWalkPages)
        if (_covers(page.$3)) page,
    ],
    slice,
    slices,
  );

  /// Whether [module] belongs to this part's modules; a part without modules
  /// takes every module no other part names.
  bool _covers(String module) {
    if (modules.isNotEmpty) return modules.contains(module);
    return !values.any((p) => p.modules.contains(module));
  }
}

/// How many slices [deskWalkMorePages] is cut into, one test file each.
const deskWalkMoreParts = 3;

/// The [slice]-th of [slices] contiguous runs of [pages], from 0: the runs
/// differ by at most one page, and together they are [pages] in order.
List<DeskWalkPage> deskWalkSlice(
  List<DeskWalkPage> pages,
  int slice,
  int slices,
) {
  final start = pages.length * slice ~/ slices;
  final end = pages.length * (slice + 1) ~/ slices;
  return pages.sublist(start, end);
}

/// The desk walk of [part]'s pages, with their sheets (SHEET=1).
void runDeskGuardPart(DeskGuardPart part) {
  setUpAll(() => loadSheetFonts(always: true));
  // A sheet runs on the real clock, where the records table's read of its
  // saved columns needs a store to answer.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  runDeskWalk(part.pages, pictures: true);
}

/// The desk walk of the [slice]-th part of [deskWalkMorePages], without
/// sheets: the pictures are those of the first list.
void runDeskGuardMorePart(int slice) {
  setUpAll(() => loadSheetFonts(always: true));
  setUp(() => SharedPreferences.setMockInitialValues({}));

  runDeskWalk(
    deskWalkSlice(deskWalkMorePages, slice, deskWalkMoreParts),
    pictures: false,
  );
}

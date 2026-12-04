// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The first list of the desk walk (deskWalkPages of walked_routes.dart) in
// parts by module, one test file each: desk_guard_pages_test.dart (the
// checks that hold for every list, and the modules the other parts leave),
// desk_guard_money_pages_test.dart and desk_guard_settings_pages_test.dart.
// One process holding the whole list ran out of memory; each part stays well
// under it. Every page of the list is in exactly one part.
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'desk_walk_kit.dart';
import 'experience_guards.dart';
import 'walked_routes.dart';

/// The parts of [deskWalkPages], by the module a page's sheet is filed under.
enum DeskGuardPart {
  money({'money'}),
  settings({'settings'}),

  /// Every module the parts above leave.
  rest({});

  const DeskGuardPart(this.modules);

  final Set<String> modules;

  /// The pages of [deskWalkPages] this part walks.
  List<DeskWalkPage> get pages => [
    for (final page in deskWalkPages)
      if (_partOf(page.$3) == this) page,
  ];

  static DeskGuardPart _partOf(String module) =>
      values.firstWhere((p) => p.modules.contains(module), orElse: () => rest);
}

/// The desk walk of [part]'s pages, with their sheets (SHEET=1).
void runDeskGuardPart(DeskGuardPart part) {
  setUpAll(() => loadSheetFonts(always: true));
  // A sheet runs on the real clock, where the records table's read of its
  // saved columns needs a store to answer.
  setUp(() => SharedPreferences.setMockInitialValues({}));

  runDeskWalk(part.pages, pictures: true);
}

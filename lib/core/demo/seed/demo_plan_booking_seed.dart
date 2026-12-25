// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3964 — what the plan and booking features of the reference business show
// instead of being switches that are merely on: three members have a photo
// (the wall tablet's member among them), the ground floor carries a couch and
// a table drawn under its seats, the working day runs eight to six and the
// workspace's booking rules are its own (two places at once, nothing longer
// than ten hours, walk-up only outside the day). The photo is a drawn head
// and shoulders: the Demo invents no face.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/workspace/domain/booking_policies.dart';

import '../data/floor_plan_repository.dart';
import '../data/profile_repository.dart';
import '../data/workspace_repository.dart';
import '../demo_dataset.dart';

/// A drawn head and shoulders for each of the three, in a colour of their own.
final List<Uint8List> _photos = [
  for (final drawn in const [
    'iVBORw0KGgoAAAANSUhEUgAAAGAAAABgBAMAAAAQtmoLAAAAJFBMVEXW6OTQ4+DP49/O49/N4d2tzchIjYQwfnQwfXMvfXMufXMo'
        'eG6qrNBWAAACmklEQVR42u3WQW/aMBQA4MeS9Awt3bkl0c4soJ0NhPWKNEQ1cWES0APXrm6SH1DRnaeQ7lyxwnnJhv/csq0ptmNi'
        'Z2Kn1ed8eu859nuGWsEFz+AZ/H/AtAsBq1OpNNvqwDoBx4FSWxVYJ8fTi6tpXyhEAB3PyGZNone6GrCMWYyvb7Af9dpKAL2P3TBZ'
        'gf9NVwGWsfn9fSK+CEJkARouw8eFBSEywNQ9NwXBKhsiA6yDOHxa/siWAjR0tyDI5pQFMxpEmgwkJYTU8nu2BFhGzIK2DBywYCSL'
        'YL5kwKfxkQScvmXA7aUmAa/PvtIg/Lx/wKX0Udt30YW3lf9xI9mPMw2v2J+u1dnDd7j/420yF+iDwhU1tld04Stc0SQnnJORsM38'
        'SNuM4EoLG9nwTyNbeJFmK7bKJZ4vsBf3GorNuOuThzsSj3XVdl/uTt2gQLuvNctat49KHfWR1WyVodopNBQbjX89dotFsBy7UjEd'
        '5aKdMrxwnDqUHFsFmC3oDqYXeDrpQ1XlaLT0wYyQ1YqQaIJ0+UBJviff8a+xiz0yQVUZaGrnBKfHG5Mr1MkHVnmwwdsritcT/kBx'
        'AL0h13SbuVnzRxb4q4CZXhxi/v3AAnQeh9zy7/XdwDJWLg+CNRsCdrwatstlWwcInyVMCLY5AVOBIAAfggJmdeaKQLBEthBws4Qe'
        'EuIITN9mQtA5gfChxK07qmyQZ8ROOpBnxOYE4lnFgaiVBdz45HLaFgHCUZUB48MMyCmBKQKEb71sERoPzKo33w2SP2FzILdmumpQ'
        'qZke2Cmonz3kgfBe40DuJtHbBCqbRG9TCk7zwSJq2QxIzvY8t4anfQWlXaX29a/BgQyMCgOuaClID3i6ra8k4PbyiAHco14EHv/c'
        'T5tZ1bmveUvsAAAAAElFTkSuQmCC',
    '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',
  ])
    base64Decode(drawn),
];

/// Gives Ada, Bruno and Chiara their photo.
FakeProfileRepository seedDemoPhotos(FakeProfileRepository profiles) {
  for (final (photo, person) in demoCast.take(_photos.length).indexed) {
    final i = profiles.profiles.indexWhere((p) => p.id == person.userId);
    if (i < 0) continue;
    final path = '${person.userId}/avatar';
    profiles.profiles[i] = profiles.profiles[i].copyWith(avatarPath: path);
    profiles.avatarBytes[path] = _photos[photo];
  }
  return profiles;
}

/// Draws the ground floor's decor and sets the working day and the rules.
void seedDemoPlanAndRules(
  FakeWorkspaceRepository workspaces,
  FakeFloorPlanRepository floorPlan,
) {
  floorPlan.planImages.addAll(const [
    PlanImage(
      id: 'demo-decor-couch',
      levelId: 'level-1',
      rect: GridRect(x: 1, y: 1, w: 6, h: 3),
      kind: PlanDecorKind.couch,
    ),
    PlanImage(
      id: 'demo-decor-table',
      levelId: 'level-1',
      rect: GridRect(x: 9, y: 1, w: 4, h: 3),
      kind: PlanDecorKind.table,
    ),
  ]);
  workspaces
    ..openWeekdays['ws-1'] = [DateTime.monday, DateTime.tuesday,
      DateTime.wednesday, DateTime.thursday, DateTime.friday]
    ..workHours['ws-1'] = const WorkHours(
      startMinutes: 8 * 60,
      halfBoundaryMinutes: 12 * 60,
      endMinutes: 18 * 60,
      halfDayHours: 4,
      fullDayHours: 8,
    )
    ..bookingPolicies['ws-1'] = const BookingPolicies(
      simultaneousReservations: 2,
      maxDurationMinutes: 600,
      outsideHoursMode: OutsideHoursMode.walkupOnly,
    );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3964 — what the plan and booking features of the reference business show
// instead of being switches that are merely on: three members have a photo
// (the wall tablet's member among them), the ground floor carries a couch and
// a table drawn under its seats, the working day runs eight to six and the
// workspace's booking rules are its own (two places at once, nothing longer
// than ten hours, walk-up only outside the day). The photos are small
// drawings of a landscape: the Demo invents no faces.
import 'dart:convert';

import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/workspace/domain/booking_policies.dart';

import '../data/floor_plan_repository.dart';
import '../data/profile_repository.dart';
import '../data/workspace_repository.dart';
import '../demo_dataset.dart';

/// Hills, a sea and dunes, 96 by 96 (PNG, sixteen colours).
const _photos = [
  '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'
    'AAAAAElFTkSuQmCC',
  'iVBORw0KGgoAAAANSUhEUgAAAGAAAABgBAMAAAAQtmoLAAAAMFBMVEX96vD75ez74+r74un63ub0w9DwrL7vqbzspLfjcIXpZXvmX3aTQmSOPF'
    '+OO16JNFib9540AAADD0lEQVR42u2WS2sUQRDHqxIFF5Lp7skDBHEfEaII2VfEgxdJchAvYhK8CkryCfSkF/0IHkMOOcoifgBNQvRmyBPBW7Ju'
    '1ngQM92bEZ2IM+1h3N2ZibM9DV6EzG1q5tdV3dX/qsIc6D1dcAKcAP8LcCr0xgAAeGIAyToAYIknBYzNO2XK116UOxHYVhzbfliiAN7a46KIB7'
    'pZC92/e/OH4zhHQ8PPaRKAXLznL+zkDo8c9bFifaoZyOHMdgIPZPhGa9lfR/EuWh7kWHuncrqmDAk/5APWAaEMiYxcClh/phqOwoMshcxFZUiN'
    'TNAqL2wrAPxEwpGqNx1OLlIVENGFGKEqD5E7qa04+s81LSN2kUzTrYfUVB7csFkqAfIxZPZUe5DnGiHzrvqUNkNp+JpWAfbL4JreG3XieoLb7H'
    'krlJoe+H6xHdFWQ61pu9KOqfeZUIckLy80CXyHScq9Xan5BH55kk5S+eD8wrWzDiDbr7BgRCx1xuGOk0KWcsLFGHv3HzDKD169JwHlWQLAzIKs'
    'cgDMShEAAN3aODtY7kuLVsOowhCjvl45cHcLs0EAkO4KlpXN/5klyoyZ1DcglVVubWAuIv7W70CrQzmWDTUXZlUxboRDY6+UyxzLB4sD0LPHcj'
    'K5ptGzx4syeRFAw54qCA1NG/VpIjTKDK1PkPiqwYABgBTt88TaRD6+zNCdP9/MHOF+hrxyIf56Y9e4WQQAWLeWoK/ABQD5NtlpEpgv+r1HbriL'
    'r1f6ClVsTJNOgOR+8pFRWF+trIy6g4VOtRV3mr2DA5h0dfHR6aeiI2AFXjiYvfPLjCYGADhmV5dqNDkAUpjuXCcimmlkVvdsWiT3AACyy51r6P'
    'Q49OwpqdUU0RicFFpNEb2rsbcpRkC7M2m9tsvaA13CPm0M5vUAtGal3iTA6reF3uhgXEnrAVgfE3rDiTFK9QCs39Icf4yy0APwc15zwCJ/uYMd'
    'Admf0QOwTjRnPuO+0BwS7YwegDbR9HD8nBSA7Nf0gHtpzckYr2sCxBR6gMzqhhTNhHK6j2biNxOE+kfnTvDYAAAAAElFTkSuQmCC',
];

/// Gives Ada, Bruno and Chiara their photo.
FakeProfileRepository seedDemoPhotos(FakeProfileRepository profiles) {
  for (final (n, person) in demoCast.take(_photos.length).indexed) {
    final i = profiles.profiles.indexWhere((p) => p.id == person.userId);
    if (i < 0) continue;
    final path = '${person.userId}/avatar';
    profiles.profiles[i] = profiles.profiles[i].copyWith(avatarPath: path);
    profiles.avatarBytes[path] = base64Decode(_photos[n]);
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

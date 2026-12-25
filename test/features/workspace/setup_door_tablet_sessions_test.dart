// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The setup assistant offers the door tablet to a business with sessions on, places or not: sessions stand in for
// bookings at "simple" in the app's planner as in setup_levels_plan, which reads the same catalogue entry. A business
// with neither still sees what it needs first, and a level change that switches sessions off brings that back.
import 'dart:convert';

import 'package:deskilo/features/workspace/domain/setup_level_catalogue.dart';
import 'package:deskilo/features/workspace/domain/setup_level_change.dart';
import 'package:deskilo/features/workspace/domain/setup_levels.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

/// The plan of asking for the door tablet over the stored [stored], with [chosen] levels over [stored]'s own and the
/// [other] additions switched beside it.
SetupLevelChange _askDoor(
  Set<WorkspaceFeature> stored, {
  Map<SetupProcess, String> chosen = const {},
  Map<String, bool> other = const {},
}) {
  final current = currentSetupLevels(stored);
  return planSetupLevels(
    stored: stored,
    current: current,
    chosen: {...current, ...chosen},
    additions: {'door_tablet': true, ...other},
  );
}

void main() {
  const sessions = {WorkspaceFeature.services, WorkspaceFeature.sessions};

  test('a pure studio, sessions on and places off, is offered the door tablet without places', () {
    final change = _askDoor(sessions);
    expect(change.conflicts, isEmpty);
    expect(change.additions, {'door_tablet': true});
    expect(change.switchOn, contains(WorkspaceFeature.kioskMode));
    expect(change.switchOn, isNot(contains(WorkspaceFeature.placeBooking)));
  });

  test('a business with places and sessions is offered the door tablet', () {
    final change = _askDoor({...sessions, WorkspaceFeature.placeBooking});
    expect(change.conflicts, isEmpty);
    expect(change.switchOn, contains(WorkspaceFeature.kioskMode));
  });

  test('with neither places nor sessions the door tablet needs bookings at simple first', () {
    final change = _askDoor(const {WorkspaceFeature.services});
    expect(change.conflicts['door_tablet'], contains(WorkspaceFeature.placeBooking));
    expect(change.additions, isEmpty);
    expect(change.switchOn, isNot(contains(WorkspaceFeature.kioskMode)));
  });

  test('classes asked for with it stand in, as classes already on do', () {
    final change = _askDoor(const {}, chosen: const {SetupProcess.money: 'statements'}, other: const {'sessions': true});
    expect(change.conflicts, isEmpty);
    expect(change.switchOn, containsAll([WorkspaceFeature.kioskMode, WorkspaceFeature.sessions]));
  });

  test('classes switched off in the same change bring the need back, off winning as on the server', () {
    final change = _askDoor(sessions, other: const {'sessions': false});
    expect(change.switchOff, contains(WorkspaceFeature.sessions));
    expect(change.conflicts['door_tablet'], contains(WorkspaceFeature.placeBooking));
  });

  test('the server reads the same rule: the catalogue names sessions as the door tablet\'s stand-in', () {
    final sql = setupLevelCatalogueSql();
    final json = sql.substring(sql.indexOf(r'$json$') + 6, sql.lastIndexOf(r'$json$'));
    final additions = (jsonDecode(json) as Map<String, dynamic>)['additions'] as List;
    final door = additions.cast<Map<String, dynamic>>().firstWhere((a) => a['addition'] == 'door_tablet');
    expect(door['or_feature'], WorkspaceFeature.sessions.dbKey);
    expect(door['needs'], 'simple');
    // only the door tablet has a stand-in: every other addition still needs its level
    expect([for (final a in additions.cast<Map<String, dynamic>>()) if (a.containsKey('or_feature')) a['addition']],
        ['door_tablet']);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's list of the places a person belongs to follows what is done during the visit: a house that is added, one that
// is joined or asked, and one that is left.
import 'package:deskilo/core/demo/data/me/demo_me_account.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_house_join.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// How the persona of [fixture] stands to each place, by its id.
  Future<Map<String, RefStatus?>> places(DemoFixture fixture) async => {
    for (final ref in (await demoMe(fixture).myWorkspaceRefs()).refs) ref.networkId.split(':').last: ref.status,
  };

  test('a house the owner adds is one of her places, beside those she had', () async {
    final fixture = DemoFixture.build()..becomePersona(DemoPersona.owner);
    final before = await places(fixture);
    expect(before.keys, isNot(contains(demoHouseSpaceId)));
    fixture.revealHouse();
    expect(await places(fixture), {...before, demoHouseSpaceId: RefStatus.active});
  });

  for (final (welcome, status) in [(true, RefStatus.active), (false, RefStatus.pending)]) {
    test('a member who asks a house that welcomes: $welcome, finds it ${status.name} among his places', () async {
      final fixture = DemoFixture.build()
        ..becomePersona(DemoPersona.owner)
        ..revealHouse()
        ..becomePersona(DemoPersona.member);
      final before = await places(fixture);
      expect(before.keys, isNot(contains(demoHouseSpaceId)), reason: 'the house of the owner is none of his');
      await demoJoinHouse(fixture, demoHouseSpaceId, welcome: welcome);
      expect(await places(fixture), {...before, demoHouseSpaceId: status});
    });
  }

  test('a house that was joined and left stands among the past ones', () async {
    final fixture = DemoFixture.build()
      ..becomePersona(DemoPersona.owner)
      ..revealHouse()
      ..becomePersona(DemoPersona.member);
    await demoJoinHouse(fixture, demoHouseSpaceId, welcome: true);
    final me = demoMe(fixture);
    await me.leaveSpace(demoHouseSpaceId);
    final house = (await me.myWorkspaceRefs()).refs.singleWhere((ref) => ref.networkId.endsWith(demoHouseSpaceId));
    expect(house.status, RefStatus.exited);
  });
}

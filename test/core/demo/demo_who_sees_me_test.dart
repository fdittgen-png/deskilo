// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Who can see my data" in the Demo: the people it names are the ones whose rows and roles in the business let them, as
// on a server, and a line that does not concern the person is not there.
import 'dart:async';

import 'package:deskilo/core/demo/demo_dataset.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_newcomers_seed.dart';
import 'package:deskilo/features/calendar/domain/calendar_repository.dart';
import 'package:deskilo/features/calendar/providers/calendar_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Given the role of the accountant by [_withBookkeeper]: a member whom a role of the business lets read the money, and
/// nothing else.
const _accountant = demoFaridHaddad;

/// The bookkeeping of the reference business is also in the hands of [_accountant].
void _withBookkeeper(DemoFixture fixture) =>
    fixture.space(DemoSpaceKey.home).roles.assignments['demo-role-accountant'] = ['member-5', _accountant];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// What the panel is told as [persona] in the business [space], after [before] has prepared the Demo.
  Future<AccessMap> asked(
    DemoPersona persona, {
    String space = demoFirstSpaceId,
    void Function(DemoFixture fixture)? before,
  }) async {
    final fixture = DemoFixture.build()..becomePersona(persona);
    before?.call(fixture);
    final container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);
    container.listen(currentWorkspaceProvider, (_, _) {});
    await container.read(currentWorkspaceProvider.future);
    container.listen(whoCanAccessMeProvider(space), (_, _) {});
    return container.read(whoCanAccessMeProvider(space).future);
  }

  test('a member reads who is let in by a role, and the owner', () async {
    final access = await asked(DemoPersona.member, before: _withBookkeeper);
    expect(access.finances, containsAll([DemoPersona.owner.memberId, _accountant]));
    expect(access.finances, isNot(contains(DemoPersona.member.memberId)));
    expect(access.personal, contains(DemoPersona.owner.memberId));
    expect(access.personal, contains(_accountant), reason: 'whoever issues invoices reads the address');
    expect(access.finances, isNot(contains('member-5')), reason: 'she has the role and is paused');
    expect(access.pay, isNull, reason: 'Bruno is not employed here');
    expect(access.clientRecords, isNull);
    expect(access.billingDocuments, isNull);
  });

  test('somebody employed here reads who sees the pay', () async {
    final access = await asked(DemoPersona.admin, before: _withBookkeeper);
    expect(access.pay, unorderedEquals([DemoPersona.owner.memberId, _accountant]));
  });

  test('whoever was given access to the billing documents is named, until it is taken back', () async {
    final holder = demoCast.last;
    void given(DemoFixture fixture) => fixture.stores.home.billingAccess.seedAccepted(
      demoFirstSpaceId,
      DemoPersona.member.memberId,
      'TEST-TEST-TEST',
      principal: holder.userId,
    );
    expect((await asked(DemoPersona.member, before: given)).billingDocuments, [holder.name]);
    final ended = await asked(
      DemoPersona.member,
      before: (fixture) {
        given(fixture);
        final access = fixture.stores.home.billingAccess;
        unawaited(access.revoke(access.openGrantIds(demoFirstSpaceId, DemoPersona.member.memberId).single));
      },
    );
    expect(ended.billingDocuments, isNull);
  });

  test('a client of the practice reads who can open their record', () async {
    final access = await asked(
      DemoPersona.member,
      space: demoPracticeSpaceId,
      before: (fixture) {
        final people = fixture.space(DemoSpaceKey.practice).workspaces;
        final client = people.otherMembers.singleWhere((m) => m.id == 'practice-member-1');
        people.otherMembers
          ..remove(client)
          ..add(people.myMember);
        people.myMember = client;
      },
    );
    expect(access.clientRecords, contains(DemoPersona.admin.memberId), reason: 'she wrote it');
    expect(access.clientRecords, isNot(contains('practice-member-1')));
  });
}

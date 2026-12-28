// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WhatsApp groups each kind of person of the Demo is given, read through the app's own provider in the whole Demo.
import 'package:deskilo/app/desk_members/demo_whatsapp_groups.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/seed/demo_class_bookings.dart' show demoYogaFlowId;
import 'package:deskilo/core/links/link_launcher.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/members/application/whatsapp_group_commands.dart';
import 'package:deskilo/features/members/domain/whatsapp_group.dart';
import 'package:deskilo/features/members/providers/whatsapp_group_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// The names of the groups [persona] is given in the reference business.
  Future<List<String>> seen(DemoPersona persona, {List<Override> besides = const []}) async {
    final fixture = DemoFixture.build()..becomePersona(persona);
    final container = ProviderContainer(overrides: [...demoOverrides(fixture), ...besides]);
    addTearDown(container.dispose);
    container
      ..listen(myWhatsappGroupsProvider('ws-1'), (_, _) {})
      ..listen(authStateProvider, (_, _) {});
    await container.read(authStateProvider.future);
    return [for (final group in await container.read(myWhatsappGroupsProvider('ws-1').future)) group.name];
  }

  test('a member with a place in the class sees its group and not the one of the team', () async {
    expect(await seen(DemoPersona.member), ['Community', 'Yoga']);
  });

  test('the teacher of the class, who is an administrator too, sees all three', () async {
    expect(await seen(DemoPersona.admin), ['Community', 'Team', 'Yoga']);
  });

  test('the owner sees the group of the team and not the one of the class', () async {
    expect(await seen(DemoPersona.owner), ['Community', 'Team']);
  });

  test('a guest, who is no member, sees none', () async {
    expect(await seen(DemoPersona.member, besides: [myMemberProvider.overrideWith((ref) async => null)]), isEmpty);
  });

  test('with the function off nobody sees any', () async {
    expect(await seen(DemoPersona.member, besides: [enabledFeaturesSyncProvider.overrideWithValue(const {})]), isEmpty);
  });

  test('somebody whose membership waits or is paused sees none', () async {
    for (final status in [MemberStatus.pending, MemberStatus.paused]) {
      final member = Member(id: 'member-2', workspaceId: 'ws-1', userId: 'user-2', isAdmin: false, isOwner: false, status: status);
      expect(await seen(DemoPersona.member, besides: [myMemberProvider.overrideWith((ref) async => member)]), isEmpty, reason: status.name);
    }
  });

  test('a member goes into a group and says what they can say of it; the link stays in the Demo', () async {
    final fixture = DemoFixture.build()..becomePersona(DemoPersona.member);
    final container = ProviderContainer(overrides: demoOverrides(fixture));
    addTearDown(container.dispose);
    container
      ..listen(myWhatsappGroupsProvider('ws-1'), (_, _) {})
      ..listen(authStateProvider, (_, _) {});
    await container.read(authStateProvider.future);
    final group = (await container.read(myWhatsappGroupsProvider('ws-1').future)).first;
    final commands = container.read(whatsappGroupCommandsProvider);
    final invitation = await commands.invitation('ws-1', group.id);
    expect(await container.read(linkLauncherProvider)(invitation!), isTrue);
    expect(fixture.outward.openedLinks, [invitation]);

    await commands.sayJoined('ws-1', group.id, joined: true);
    final opened = await container.read(whatsappGroupRepositoryProvider).open('ws-1', group.id);
    expect(await commands.sayBroken('ws-1', group.id, broken: true, linkVersion: opened.linkVersion), isTrue);
    container.invalidate(myWhatsappGroupsProvider('ws-1'));
    final after = (await container.read(myWhatsappGroupsProvider('ws-1').future)).first;
    expect((after.joined, after.broken), (true, true));
  });

  test('the class of the group is one the Demo gives', () {
    expect(demoWhatsappGroups.singleWhere((group) => group.audience.kind == WhatsappAudienceKind.classOf).audience.id, demoYogaFlowId);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's business lists the kinds of room it uses, its services' kinds among them, and links a practitioner to a
// member as the server does: one practitioner to a member, active members only, over the revision that was read.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/features/auth/providers/auth_providers.dart';
import 'package:deskilo/features/money/providers/service_room_kinds_provider.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

/// The Demo's business the visitor manages, and the visitor's own member in it.
Future<({ProviderContainer container, String workspaceId, String me})> _open() async {
  final container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()));
  addTearDown(container.dispose);
  container.listen(authStateProvider, (_, _) {});
  await container.read(authStateProvider.future);
  final workspace = (await container.read(currentWorkspaceProvider.future))!;
  final member = (await container.read(myMemberProvider.future))!;
  return (container: container, workspaceId: workspace.id, me: member.id);
}

/// Expects [write] refused with the server's [details].
Future<void> _refused(Future<Object?> write, String details) =>
    expectLater(write, throwsA(isA<PostgrestException>().having((e) => e.details, 'details', details)));

void main() {
  test('a member is linked to one practitioner, over the revision read, and the link is taken back', () async {
    final demo = await _open();
    final repo = demo.container.read(sessionResourceRepositoryProvider);
    Future<SessionPractitioner> added(String name) async {
      final id = await repo.savePractitioner(demo.workspaceId, PractitionerDraft(displayName: name));
      return (await repo.practitioners(demo.workspaceId)).singleWhere((p) => p.id == id);
    }

    final one = await added('Rosa Lind');
    final other = await added('Jon Eck');
    Future<PractitionerAccount> link(SessionPractitioner p, String? member, int revision) =>
        repo.setPractitionerAccount(demo.workspaceId, p.id, memberId: member, expectedRevision: revision);

    await _refused(link(one, 'nobody-here', one.revision), 'account_unknown');
    final linked = await link(one, demo.me, one.revision);
    expect((linked.memberId, linked.revision), (demo.me, one.revision + 1));
    await _refused(link(other, demo.me, other.revision), 'account_taken');
    await expectLater(link(one, null, one.revision), throwsA(isA<PostgrestException>()), reason: 'an old revision');

    final ended = await link(one, null, linked.revision);
    expect(ended.memberId, isNull);
    expect((await link(other, demo.me, other.revision)).memberId, demo.me, reason: 'the member is free again');
  });

  test('the kinds are those of its rooms and services, each once, and a new room takes the spelling in use', () async {
    final demo = await _open();
    final repo = demo.container.read(sessionResourceRepositoryProvider);
    await repo.saveRoom(demo.workspaceId, (name: 'Loft', kind: 'Dance floor', capacity: 8, place: null));
    final room = await repo.saveRoom(demo.workspaceId, (name: 'Cellar', kind: ' dance FLOOR ', capacity: 4, place: null));
    expect(room.kind, 'Dance floor');
    final kinds = await repo.roomKinds(demo.workspaceId);
    expect(kinds.where((k) => k.trim().toLowerCase() == 'dance floor'), ['Dance floor']);
    final sub = demo.container.listen(serviceRoomKindsProvider(demo.workspaceId), (_, _) {});
    await demo.container.pump();
    for (var i = 0; i < 20 && !sub.read().hasValue; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    expect(sub.read().value?.inUse, contains('Dance floor'), reason: 'the services read the same list');
  });
}

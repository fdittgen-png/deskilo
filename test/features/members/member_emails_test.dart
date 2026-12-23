// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Member emails in the members lists (#410, migration 0078): an ADMIN
// surface. No list shows an address, in Members & plans or in the
// directory; an administrator finds a person by it and reads it on the
// person's own page. Plain members get the empty set from the server
// (mirrored by the fake), and contact info in the directory stays the
// opt-in WhatsApp channel.

import 'package:flutter/widgets.dart' show Size, ValueKey;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/directory_screen.dart' as directory;
import '../../helpers/screens/members_screen.dart' show pumpMembers;

void main() {
  test('fake mirrors the RPC gate: empty set for a plain member', () async {
    final repo = FakeWorkspaceRepository.withWorkspace()
      ..memberEmails = {'member-1': 'flo@example.com'};
    expect(await repo.fetchMemberEmails('ws-1'), isNotEmpty);
    repo.myMember = repo.myMember.copyWith(isOwner: false, isAdmin: false);
    expect(await repo.fetchMemberEmails('ws-1'), isEmpty,
        reason: 'emails are an admin surface — 0078 returns [] otherwise');
  });

  testWidgets('Members & plans: the owner sees no address in the list, and '
      'the search finds a person by it',
      (tester) async {
    final workspace = await pumpMembers(tester, size: const Size(390, 2200));    workspace.memberEmails = {
      'member-1': 'flo@example.com',
      'member-2': 'ana@example.com',
    };
    // Seeded after the pump on purpose — the provider fetched {} first;
    // prove a rebuild path exists by invalidating via fresh navigation.
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Members & plans'));
    await tester.pumpAndSettle();

    expect(find.textContaining('@'), findsNothing);
    expect(find.byKey(const ValueKey('records-card-member-2')), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('records-filter')),
      'flo@',
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('records-card-member-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('records-card-member-2')), findsNothing);
  });

  testWidgets('directory: an administrator sees no address either', (
    tester,
  ) async {
    final seeded = directory.seedDirectory();
    seeded.workspace
      ..myMember = seeded.workspace.myMember
          .copyWith(isAdmin: true, isOwner: false)
      ..memberEmails = {'member-2': 'anna@example.com'};
    await directory.pumpDirectory(tester, workspace: seeded.workspace);
    expect(find.text('Anna'), findsOneWidget);
    expect(find.textContaining('@'), findsNothing);
  });

  testWidgets('directory: a plain member sees NO emails', (tester) async {
    final seeded = directory.seedDirectory();
    // The canonical seed keeps me a plain member; emails seeded anyway —
    // the gate, not the data, must hide them.
    seeded.workspace.memberEmails = {'member-2': 'anna@example.com'};
    await directory.pumpDirectory(tester, workspace: seeded.workspace);
    expect(find.text('anna@example.com'), findsNothing);
  });
}

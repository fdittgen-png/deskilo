// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #937 — the platform owner's overview on the Profiles list: every
// workspace they are NOT in, greyed out, and its owners on tap.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/profile/presentation/screens/profiles_screen.dart';
import 'package:deskilo/features/workspace/domain/workspace_overview.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../me/me_app.dart' show tapIn;

Future<FakeWorkspaceRepository> pumpProfiles(
  WidgetTester tester, {
  required bool platformOwner,
  bool expand = true,
}) async {
  final workspace = FakeWorkspaceRepository.withWorkspace()
    ..platformOwner = platformOwner
    ..allWorkspaces.addAll(const [
      WorkspaceOverview(id: 'ws-1', name: 'Test Space', isMember: true),
      WorkspaceOverview(
        id: 'ws-9',
        name: 'Foreign Hub',
        environment: 'prod',
        memberCount: 4,
        ownerCount: 1,
      ),
    ])
    ..ownersByWorkspace['ws-9'] = const [
      WorkspaceOwner(memberId: 'o-1', name: 'Mathieu', email: 'm@x.fr'),
    ];
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(
        workspace: workspace,
        activeWorkspace: InMemoryActiveWorkspaceStore(),
      ),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.settings_outlined));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Back to Me'));
  await tester.pumpAndSettle();
  // The list is longer and lazy: scroll to the link, then tap it.
  await tapIn(tester, 'me-home-list', find.byKey(const ValueKey('me-home-manage')));
  if (platformOwner && expand) {
    await tester.tap(find.byKey(const ValueKey('profiles-platform-section')));
    await tester.pumpAndSettle();
  }
  return workspace;
}

final _section = find.byKey(const ValueKey('profiles-platform-section'));
final _foreign = find.byKey(const ValueKey('platform-workspace-ws-9'));

/// Asks who owns the greyed-out workspace.
Future<void> _askOwners(WidgetTester tester) async {
  // the platform's section stands under the person's own workspaces
  await tester.ensureVisible(_foreign);
  await tester.pumpAndSettle();
  await tester.tap(_foreign);
  await tester.pumpAndSettle();
}

void main() {
  _pairing();

  testWidgets('nothing changes for anyone who is not the platform owner',
      (tester) async {
    await pumpProfiles(tester, platformOwner: false);
    expect(_section, findsNothing);
    expect(_foreign, findsNothing);
  });

  testWidgets('platform spaces stay separate until their section is opened',
      (tester) async {
    await pumpProfiles(tester, platformOwner: true, expand: false);
    expect(_foreign, findsNothing);
    await tester.tap(_section);
    await tester.pumpAndSettle();
    expect(_foreign, findsOneWidget);
    await _askOwners(tester);
    expect(find.text('Owners of Foreign Hub'), findsOneWidget);
  });

  testWidgets('every other workspace is listed greyed out; one\'s own is not '
      'duplicated', (tester) async {
    await pumpProfiles(tester, platformOwner: true);
    expect(_section, findsOneWidget);
    expect(_foreign, findsOneWidget);
    expect(find.byKey(const ValueKey('platform-workspace-ws-1')), findsNothing,
        reason: 'a workspace one is a member of is already in the list above');
    expect(find.text('Foreign Hub'), findsOneWidget);
    expect(find.textContaining('4 members'), findsOneWidget);
  });

  testWidgets('tapping a greyed-out workspace names its owners with their '
      'e-mail, and the read is logged', (tester) async {
    final workspace = await pumpProfiles(tester, platformOwner: true);
    await _askOwners(tester);
    expect(find.text('Owners of Foreign Hub'), findsOneWidget);
    expect(find.text('Mathieu'), findsOneWidget);
    expect(find.text('m@x.fr'), findsOneWidget);
    expect(workspace.ownerReads, ['ws-9']);
  });

  testWidgets('an owner\'s e-mail is copied from the sheet, which is put away '
      'with its own close', (tester) async {
    String? copied;
    final messenger = tester.binding.defaultBinaryMessenger
      ..setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await pumpProfiles(tester, platformOwner: true);
    await _askOwners(tester);
    await tester.tap(
      find.byKey(const ValueKey('workspace-owner-copy-email-o-1')),
    );
    await tester.pump();
    expect(copied, 'm@x.fr');
    expect(find.text('E-mail copied.'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('workspace-owners-close')));
    await tester.pumpAndSettle();
    expect(find.text('Owners of Foreign Hub'), findsNothing);
  });

  testWidgets('owners that could not be read are never said to be none, and '
      'are read again when asked', (tester) async {
    final workspace = await pumpProfiles(tester, platformOwner: true);
    workspace.platformOwner = false; // the server refuses this read
    await _askOwners(tester);
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(find.text('No owner.'), findsNothing);

    workspace.platformOwner = true;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('read-failure')), findsNothing);
    expect(find.text('Mathieu'), findsOneWidget);
  });
}

// #987 — a dev and its prod are ONE space with two sides.
//
// The list of workspaces you belong to has rendered a pair as a single
// row with a DEV/PROD toggle since that issue. This list emitted a card
// per workspace ROW, so the same space appeared twice — once
// "Development", once "Production" — as though the two were unrelated
// and belonged to different people. It could not do otherwise:
// `list_all_workspaces` did not return `pair_id`, so the screen had no
// way to know.
void _pairing() {
  group('a twin pair is one entry (#987)', () {
    test('the two sides collapse, dev first', () {
      final groups = groupedOverviews(const [
        WorkspaceOverview(
            id: 'p', name: 'zemare', environment: 'prod', pairId: 'pair-1'),
        WorkspaceOverview(
            id: 'd', name: 'zemare', pairId: 'pair-1'),
      ]);
      expect(groups, hasLength(1), reason: 'one space, not two');
      expect(groups.single.map((w) => w.id), ['d', 'p'],
          reason: 'the dev side leads — it is the one that always exists');
    });

    test('a workspace with no twin stands alone', () {
      final groups = groupedOverviews(const [
        WorkspaceOverview(id: 'a', name: 'Alone'),
        WorkspaceOverview(id: 'b', name: 'Also alone'),
      ]);
      expect(groups, hasLength(2));
    });

    test('two different pairs do not merge', () {
      final groups = groupedOverviews(const [
        WorkspaceOverview(
            id: 'a1', name: 'A', pairId: 'pair-a'),
        WorkspaceOverview(
            id: 'b1', name: 'B', pairId: 'pair-b'),
        WorkspaceOverview(
            id: 'a2', name: 'A', environment: 'prod', pairId: 'pair-a'),
      ]);
      expect(groups, hasLength(2));
      expect(groups.firstWhere((g) => g.first.pairId == 'pair-a'), hasLength(2));
    });

    test('a half pair — the twin not returned — still shows once', () {
      // The prod side can be absent from this list (deleted, or filtered
      // out as one the caller is a member of). One card, named for the
      // side that is there.
      final groups = groupedOverviews(const [
        WorkspaceOverview(
            id: 'd', name: 'zemare', pairId: 'pair-1'),
      ]);
      expect(groups, hasLength(1));
      expect(groups.single, hasLength(1));
    });
  });
}

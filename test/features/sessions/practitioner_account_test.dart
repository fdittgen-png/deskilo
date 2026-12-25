// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The account of a practitioner in their sheet: linked to an active member who is no other practitioner, taken back after a
// question that says what it does, each written at once and followed by a Save that still goes through; what the server
// refuses is said; without both rights, and while the app is filmed, nobody is linked.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/features/sessions/presentation/practitioner_account_field.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';

Member _member(String id, {MemberStatus status = MemberStatus.active}) =>
    Member(id: id, workspaceId: 'ws-1', userId: 'user-$id', isAdmin: false, isOwner: false, status: status);

const _names = {'m-mila': 'Mila Soler', 'm-ben': 'Ben Haddad', 'm-ana': 'Ana Ruiz', 'm-old': 'Otto Old'};

/// The practitioners' page with Mila, who has no account, and Ben, who has his.
Future<InMemorySessionResources> _pump(WidgetTester tester,
    {double width = 800,
    Set<WorkspacePermission> rights = const {WorkspacePermission.manageServices, WorkspacePermission.manageMembers},
    Set<String> active = const {'m-mila', 'm-ben', 'm-ana'},
    String? milaIs,
    bool retry = true,
    Future<Map<String, String>> Function()? names}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final resources = InMemorySessionResources(
    offered: (_, _) async => true,
    activeMembers: (_) async => active,
    practitioners: {
      'ws-1': [
        SessionPractitioner(id: 'p-mila', displayName: 'Mila', memberId: milaIs, linkedToMember: milaIs != null),
        const SessionPractitioner(id: 'p-ben', displayName: 'Ben', memberId: 'm-ben', linkedToMember: true),
      ],
    },
  );
  await tester.pumpWidget(ProviderScope(
    // a read that fails stays failed until Try again, when a test asks so
    retry: retry ? null : (_, _) => null,
    overrides: [
      ...standardTestOverrides(sessionResources: resources),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
      myPermissionsProvider.overrideWithValue(rights),
      workspaceMembersProvider.overrideWith((ref) async =>
          [for (final id in _names.keys) _member(id, status: id == 'm-old' ? MemberStatus.paused : MemberStatus.active)]),
      memberNamesProvider.overrideWith((ref) => names == null ? Future.value(_names) : names()),
    ],
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/sessions/practitioners'));
  await tester.pumpAndSettle();
  await _tap(tester, _key('session-practitioner-open-p-mila'));
  return resources;
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<SessionPractitioner> _mila(InMemorySessionResources resources) async =>
    (await resources.practitioners('ws-1')).singleWhere((p) => p.id == 'p-mila');

String _shown(WidgetTester tester) => tester.widget<Text>(_key('practitioner-account-name')).data!;

void main() {
  test('the Demo refuses what the server refuses: an old revision, and an account for a retired practitioner', () async {
    final resources = InMemorySessionResources(offered: (_, _) async => true, practitioners: const {
      'ws-1': [
        SessionPractitioner(id: 'p-1', displayName: 'Mila', publicConsent: true),
        SessionPractitioner(id: 'p-2', displayName: 'Ben', memberId: 'm-ben', linkedToMember: true, retired: true),
      ],
    });
    Future<String> refused(String id, String? member, int revision) async {
      try {
        await resources.setPractitionerAccount('ws-1', id, memberId: member, expectedRevision: revision);
        return '';
      } on PostgrestException catch (e) {
        return '${e.details}';
      }
    }

    expect(await refused('p-1', 'm-mila', 9), 'practitioner_changed');
    expect(await refused('p-2', 'm-ana', 1), 'practitioner_unknown');
    expect(await refused('p-2', null, 1), '', reason: 'the link of a retired one is taken back');
    expect(await refused('p-1', 'm-mila', 1), '');
    final mila = (await resources.practitioners('ws-1')).singleWhere((p) => p.id == 'p-1');
    expect((mila.memberId, mila.publicConsent, mila.revision), ('m-mila', false, 2));
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('an account is linked at once, and the sheet still saves, at ${width.toInt()} px', (tester) async {
      final resources = await _pump(tester, width: width);
      expect(_shown(tester), 'No account');
      expect(tester.getSize(_key('practitioner-account-change')).height, greaterThanOrEqualTo(44));
      await _tap(tester, _key('practitioner-account-change'));
      expect(find.text('Ben Haddad'), findsNothing, reason: 'he is a practitioner already');
      expect(find.text('Otto Old'), findsNothing, reason: 'he is not active');
      expect(find.text('Ana Ruiz'), findsOneWidget);
      await tester.tap(find.text('Mila Soler'));
      await tester.pumpAndSettle();
      expect((await _mila(resources)).memberId, 'm-mila');
      expect(_shown(tester), 'Mila Soler');
      await tester.enterText(_key('session-practitioner-name'), 'Mila S.');
      await _tap(tester, _key('session-practitioner-save'));
      expect(tester.takeException(), isNull);
      final saved = await _mila(resources);
      expect((saved.displayName, saved.memberId), ('Mila S.', 'm-mila'));
    });
  }

  testWidgets('the link is taken back after a question that says what it does', (tester) async {
    final resources = await _pump(tester, milaIs: 'm-mila');
    await _tap(tester, _key('practitioner-account-take-back'));
    expect(find.byType(TakeAccountBackDialog), findsOneWidget);
    expect(find.text('Mila Soler no longer sees these classes under their own. Statements confirmed for them stay theirs.'),
        findsOneWidget);
    await tester.tap(_key('practitioner-account-keep'));
    await tester.pumpAndSettle();
    expect((await _mila(resources)).memberId, 'm-mila');
    await _tap(tester, _key('practitioner-account-take-back'));
    await tester.tap(_key('practitioner-account-take-back-confirm'));
    await tester.pumpAndSettle();
    expect((await _mila(resources)).memberId, isNull);
    expect(_shown(tester), 'No account');
  });

  testWidgets('a member who left meanwhile is refused in words, and nothing changes', (tester) async {
    final resources = await _pump(tester, active: {'m-ben'});
    await _tap(tester, _key('practitioner-account-change'));
    await tester.tap(find.text('Mila Soler'));
    await tester.pumpAndSettle();
    expect(find.text('This person is no longer an active member. Choose somebody else.'), findsOneWidget);
    expect((await _mila(resources)).memberId, isNull);
    expect(_shown(tester), 'No account');
  });

  testWidgets('a member who became another practitioner meanwhile is refused in words', (tester) async {
    final resources = await _pump(tester);
    await _tap(tester, _key('practitioner-account-change'));
    resources.addPractitionerOf('ws-1', memberId: 'm-mila', name: 'Somebody');
    await tester.tap(find.text('Mila Soler'));
    await tester.pumpAndSettle();
    expect(find.text('This member is already a practitioner of the studio.'), findsOneWidget);
    expect((await _mila(resources)).memberId, isNull);
  });

  // whoever does not manage the services does not reach the page at all
  testWidgets('without the right to manage the members the name stands without a button', (tester) async {
    await _pump(tester, rights: {WorkspacePermission.manageServices}, milaIs: 'm-mila');
    expect(_shown(tester), 'Mila Soler');
    expect(_key('practitioner-account-change'), findsNothing);
    expect(_key('practitioner-account-take-back'), findsNothing);
  });

  testWidgets('names that could not be read are said with Try again', (tester) async {
    var fail = true;
    await _pump(tester, retry: false, milaIs: 'm-mila', names: () async => fail ? throw StateError('unreachable') : _names);
    expect(_key('practitioner-account-name'), findsNothing);
    fail = false;
    await _tap(tester, _key('practitioner-account-retry'));
    expect(_shown(tester), 'Mila Soler');
  });
}

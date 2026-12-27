// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of a new member shows who is here already, and taking them opens their record instead of making a second one.
import 'dart:async';

import 'package:deskilo/core/people/same_person.dart';
import 'package:deskilo/core/people/same_person_port_provider.dart';
import 'package:deskilo/features/members/presentation/screens/managed_profile_screen.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/already_here_port.dart';
import '../../helpers/mock_providers.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

const _customer = PersonHit(kind: PersonHitKind.customer, id: 'c-1', name: 'Sophie Martin', reason: 'email');

void main() {
  late RecordedSamePerson port;
  late FakeWorkspaceRepository space;

  /// The form of a new member, between the pages it can lead to, each of which says its own address.
  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(390, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    port = RecordedSamePerson();
    space = FakeWorkspaceRepository.withWorkspace();
    Widget page(BuildContext _, GoRouterState state) => Scaffold(body: Text('at ${state.uri}'));
    final router = GoRouter(
      initialLocation: '/new',
      routes: [
        GoRoute(path: '/new', builder: (_, _) => const ManagedProfileScreen()),
        GoRoute(path: '/member/:id', builder: page),
        GoRoute(path: '/money/customers', builder: page),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [...standardTestOverrides(workspace: space), samePersonPortProvider.overrideWithValue(port)],
        child: MaterialApp.router(
          routerConfig: router,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final (hit, at) in [
    (_customer, '/money/customers?customer=c-1'),
    (const PersonHit(kind: PersonHitKind.member, id: 'm-1', name: 'Sophie Martin', reason: 'email'), '/member/m-1'),
    (const PersonHit(kind: PersonHitKind.formerMember, id: 'm-2', name: 'Sophie Martin', reason: 'email'), '/member/m-2'),
  ]) {
    testWidgets('${hit.kind.name}: the record that is here opens, and no second one is made', (tester) async {
      await open(tester);
      final before = space.managedIdentities.length;
      port.hits = [hit];
      await leaveField(tester, 'personal-info-email', 'sophie@example.org');
      // the form makes a person, whatever company their invoices name
      expect(port.asked.single.toWire(), containsPair('party', 'person'));
      await pressKey(tester, 'already-here-take-${hit.id}');
      expect(find.text('at $at'), findsOneWidget);
      expect(space.managedIdentities.length, before);
    });
  }

  testWidgets('"It is somebody else" is written for the new member, again with the same request id', (tester) async {
    await open(tester);
    port
      ..hits = const [_customer]
      ..tellFailures = 1;
    await leaveField(tester, 'personal-info-email', 'sophie@example.org');
    await pressKey(tester, 'already-here-other-c-1');
    await leaveField(tester, 'personal-info-last-name', 'Martin');
    expect(_key('already-here-c-1'), findsNothing);
    await pressKey(tester, 'personal-info-save');
    expect(port.told, hasLength(2));
    expect(port.told.map((t) => t.requestId).toSet(), hasLength(1));
    expect((port.told.last.kind, port.told.last.others.single), (PersonHitKind.member, 'c-1'));
    expect(find.text('at /member/${port.told.last.id}'), findsOneWidget);
  });

  testWidgets('a teacher and a company they may work for are only named', (tester) async {
    await open(tester);
    port.hits = const [
      PersonHit(kind: PersonHitKind.teacher, id: 't-1', name: 'Sophie Martin', reason: 'name', strength: PersonHitStrength.nameOnly),
      PersonHit(kind: PersonHitKind.customer, id: 'c-9', name: 'Martin SARL', reason: 'email', relation: PersonHitRelation.worksFor),
    ];
    await leaveField(tester, 'personal-info-last-name', 'Martin');
    for (final id in ['t-1', 'c-9']) {
      expect(_key('already-here-$id'), findsOneWidget);
      expect(_key('already-here-take-$id'), findsNothing);
      expect(_key('already-here-other-$id'), findsNothing);
    }
  });

  testWidgets('no hit, a failed question and a late answer say nothing, and saving goes on', (tester) async {
    await open(tester);
    await leaveField(tester, 'personal-info-last-name', 'Berg');
    expect(port.asked, hasLength(1));
    port
      ..fails = true
      ..hits = const [_customer];
    await leaveField(tester, 'personal-info-last-name', 'Berger');
    expect(tester.takeException(), isNull);
    port.fails = false;
    final late = port.holdNext = Completer<SamePersonAnswer>();
    await leaveField(tester, 'personal-info-email', 'a@example.org');
    port.hits = const [];
    await leaveField(tester, 'personal-info-email', 'b@example.org');
    late.complete((hits: const [_customer], more: false));
    await tester.pumpAndSettle();
    expect(_key('already-here-c-1'), findsNothing);
    await pressKey(tester, 'personal-info-save');
    expect(find.textContaining('at /member/'), findsOneWidget);
  });
}

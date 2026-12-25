// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A business opens on the page of its kind: whoever enters it and names no page lands on the first of their own main
// activities, whichever way they come. The profiles are the ones the kinds switch on (the Demo's generated file), the
// app is the whole app with its real router. A page the person asked for and the place they left win over it.
import 'package:deskilo/app/resume_places.dart';
import 'package:deskilo/app/route_env.dart';
import 'package:deskilo/app/shell/main_activities.dart';
import 'package:deskilo/app/start_page.dart';
import 'package:deskilo/core/demo/data/business_kind_profiles.g.dart';
import 'package:deskilo/core/storage/resume_place_store.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../features/me/me_app.dart';
import '../helpers/mock_providers.dart';
import '../helpers/screens/onboarding_flow.dart';
import '../helpers/which_me.dart';

Finder _k(String key) => find.byKey(ValueKey(key));

/// The person's two businesses: the coworking space they are in, and one of [kind] with the profile that kind gives,
/// changed by [flags]. They own the second one, or are a member of it.
FakeWorkspaceRepository _besides(
  String kind, {
  bool owner = true,
  Map<String, bool> flags = const {},
  String enteredLast = 'ws-1',
}) {
  final repo = twoSpaces(serverDefault: enteredLast);
  repo.workspaces[1] = repo.workspaces[1].copyWith(
    featureFlags: {...repo.workspaces.first.featureFlags, ...businessKindProfiles[kind]!, ...flags},
  );
  repo.extraMyMemberships[0] = repo.extraMyMemberships[0].copyWith(isOwner: owner);
  return repo;
}

/// The address the app shows.
String _at(GoRouter router) => router.state.uri.toString();

/// Ends the app that is running, as a restart does.
Future<void> _end(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpAndSettle();
}

/// The person's own list of places, which names the second business too.
FakeMeRepository _placesOfMine() => FakeMeRepository(spaceLabels: {'ws-2': 'Second Space'});

/// Enters the second business from My places, as a tap on its button does.
Future<String> _enterFromMe(WidgetTester tester, GoRouter router) async {
  await goTo(tester, router, '/me/spaces');
  await tester.tap(placeButton('ws-2'));
  await tester.pumpAndSettle();
  return _at(router);
}

void main() {
  testWidgets('from Me, a shop opens on Overview', (tester) async {
    final router = await pumpMeApp(tester, workspace: _besides('shop'), me: _placesOfMine(), extraOverrides: [newMe()]);
    expect(await _enterFromMe(tester, router), '/workspace-overview');
    expect(tester.takeException(), isNull);
  });

  // What the owner opens on, and what a member of the same business opens on.
  for (final (kind, owner, member) in const [
    ('studio', '/workspace-overview', '/calendar'),
    ('practice', '/workspace-overview', '/calendar'),
    ('salon', '/workspace-overview', '/calendar'),
    ('service', '/workspace-overview', '/calendar'),
    ('freelancer', '/workspace-overview', '/calendar'),
    ('association', '/workspace-overview', '/calendar'),
    ('coworking', '/workspace-overview', '/reserve'),
  ]) {
    testWidgets('from Me, the kind $kind opens on the page its profile gives', (tester) async {
      var router = await pumpMeApp(tester, workspace: _besides(kind), me: _placesOfMine(), extraOverrides: [newMe()]);
      expect(await _enterFromMe(tester, router), owner, reason: 'its owner');
      await _end(tester);
      router = await pumpMeApp(tester, workspace: _besides(kind, owner: false), me: _placesOfMine(), extraOverrides: [newMe()]);
      expect(await _enterFromMe(tester, router), member, reason: 'a member');
      expect(tester.takeException(), isNull);
    });
  }

  for (final (off, page) in const [
    (<String>[], '/calendar'),
    (['calendarTab'], '/till'),
    (['calendarTab', 'counterReceipts'], '/messages'),
  ]) {
    testWidgets('without the overview, a shop opens on the first page it has: $page', (tester) async {
      final router = await pumpMeApp(
        tester,
        workspace: _besides('shop', flags: {'workspaceOverview': false, for (final f in off) f: false}),
        me: _placesOfMine(), extraOverrides: [newMe()],
      );
      expect(await _enterFromMe(tester, router), page);
      expect(tester.takeException(), isNull);
    });
  }

  test('the start page is always open to the person and never a function that is off', () {
    final all = WorkspaceFeature.values.toSet();
    const everyday = {
      WorkspacePermission.useMessages,
      WorkspacePermission.makeReservations,
      WorkspacePermission.viewMyMoney,
      WorkspacePermission.viewDirectory,
    };
    final noPlaces = all.difference({
      WorkspaceFeature.placeBooking,
      WorkspaceFeature.workspaceOverview,
      WorkspaceFeature.sessions,
    });
    expect(startPageFor(noPlaces, everyday), '/money', reason: 'the messages open in a calendar they may not see');
    expect(startPageFor(noPlaces.difference({WorkspaceFeature.eventsTab}), everyday), '/messages');
    expect(startPageFor(noPlaces, {WorkspacePermission.makeReservations}), '/settings');
  });

  testWidgets('a start of the app opens the start page of the business entered last', (tester) async {
    final router = await pumpMeApp(tester, workspace: _besides('shop', enteredLast: 'ws-2'), opensOnPlan: false, me: _placesOfMine(), extraOverrides: [newMe()]);
    expect(_at(router), '/workspace-overview');
    expect(tester.takeException(), isNull);
  });

  for (final place in ['/calendar', '/reserve']) {
    testWidgets('a restart opens the place left, $place, not the start page', (tester) async {
      final store = InMemoryResumePlaceStore();
      final overrides = [newMe()];
      final repo = _besides('coworking', enteredLast: 'ws-2');
      // Whoever runs several businesses starts on their summary: this person runs one of the two.
      repo.myMember = repo.myMember.copyWith(isOwner: false, isAdmin: false);
      var router = await pumpMeApp(tester, workspace: repo, resumePlaces: store, extraOverrides: overrides, opensOnPlan: false);
      expect(_at(router), '/workspace-overview', reason: 'nothing left yet');
      await goTo(tester, router, place);
      await _end(tester);
      router = await pumpMeApp(tester, workspace: repo, resumePlaces: store, extraOverrides: overrides, opensOnPlan: false);
      expect(_at(router), place);
    });
  }

  test('whoever waits on the plan goes on to their start page, whoever went there themselves stays', () {
    String? page;
    final container = ProviderContainer(
      overrides: [
        startPageProvider.overrideWith((ref) => page),
        startPlaceProvider.overrideWithValue(StartPlace.none),
      ],
    );
    addTearDown(container.dispose);
    final env = container.read(Provider(RouteEnv.new));
    final keeper = container.read(resumeKeeperProvider);
    final plan = Uri(path: '/reserve');

    /// The router asks again about the open page once the business is read.
    String? readNow() {
      page = '/workspace-overview';
      container.invalidate(startPageProvider);
      keeper.reasking = true;
      final to = env.homeFrom(plan);
      keeper.reasking = false;
      page = null;
      container.invalidate(startPageProvider);
      return to;
    }

    env.sentHome('/reserve');
    expect(env.homeFrom(plan), isNull, reason: 'they arrive, and nothing is read yet');
    expect(readNow(), '/workspace-overview');

    env.sentHome('/reserve');
    expect(env.homeFrom(plan), isNull);
    expect(env.homeFrom(plan), isNull, reason: 'they chose the plan meanwhile');
    expect(readNow(), isNull);
  });

  for (final link in ['/calendar', '/reserve']) {
    testWidgets('a link to $link wins over the start page, signed in or not yet', (tester) async {
      tester.binding.platformDispatcher.defaultRouteNameTestValue = link;
      addTearDown(tester.binding.platformDispatcher.clearDefaultRouteNameTestValue);
      final repo = _besides('coworking', enteredLast: 'ws-2');
      var router = await pumpMeApp(tester, workspace: repo, me: _placesOfMine(), extraOverrides: [newMe()]);
      expect(_at(router), link);
      await _end(tester);
      final auth = FakeAuthRepository();
      router = await pumpMeApp(tester, workspace: repo, auth: auth, me: _placesOfMine(), extraOverrides: [newMe()]);
      expect(_at(router), '/auth');
      auth.signInAs('user-1');
      await tester.pumpAndSettle();
      expect(_at(router), link);
    });
  }

  testWidgets('a sign-in without a page asked for opens the start page', (tester) async {
    final auth = FakeAuthRepository();
    final router = await pumpMeApp(tester, workspace: _besides('shop', enteredLast: 'ws-2'), auth: auth, opensOnPlan: false, me: _placesOfMine(), extraOverrides: [newMe()]);
    expect(_at(router), '/auth');
    auth.signInAs('user-1');
    await tester.pumpAndSettle();
    expect(_at(router), '/workspace-overview');
  });

  testWidgets('a business just created opens on its start page, below its setup guide', (tester) async {
    final repo = FakeWorkspaceRepository.withWorkspace();
    final router = await pumpMeApp(tester, workspace: repo, opensOnPlan: false, extraOverrides: [newMe(), kindsOfServer]);
    await pushTo(tester, router, '/onboarding');
    await tester.enterText(_k('onboarding-name'), 'Corner shop');
    await tester.pump();
    await tester.tap(_k('onboarding-use-suggested'));
    await tester.pumpAndSettle();
    await goToConfirm(tester);
    await tester.ensureVisible(_k('onboarding-create'));
    await tester.tap(_k('onboarding-create'));
    await tester.pumpAndSettle();
    expect(_at(router), '/setup');
    router.pop();
    await tester.pumpAndSettle();
    expect(_at(router), '/workspace-overview', reason: 'the kind chosen brings the overview, where its owner starts');
  });

  testWidgets('the way back from an unknown address leads to the start page', (tester) async {
    final router = await pumpMeApp(tester, workspace: _besides('shop', enteredLast: 'ws-2'), opensOnPlan: false, me: _placesOfMine(), extraOverrides: [newMe()]);
    router.go('/no-such-page');
    await tester.pumpAndSettle();
    await tester.tap(_k('not-found-home'));
    await tester.pumpAndSettle();
    expect(_at(router), '/workspace-overview');
  });

  testWidgets('the plan of a business without places opens its start page without a word', (tester) async {
    final router = await pumpMeApp(tester, workspace: _besides('shop', enteredLast: 'ws-2'), opensOnPlan: false, me: _placesOfMine(), extraOverrides: [newMe()]);
    expect(await goTo(tester, router, '/reserve'), '/workspace-overview');
    expect(find.byType(SnackBar), findsNothing);
  });
}

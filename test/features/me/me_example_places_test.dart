// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the made-up businesses a server shows stand under my places, each with a way in through its owner's eyes or a member's;
// they are never counted among mine, and where they cannot be read nothing is missing.
import 'dart:async';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/demo_loader.dart' show loadLookLibrary;
import 'package:deskilo/core/looking_around/data/look_door.dart';
import 'package:deskilo/core/looking_around/data/look_scenario.dart';
import 'package:deskilo/core/looking_around/data/look_visit.dart';
import 'package:deskilo/core/looking_around/look_providers.dart';
import 'package:deskilo/core/storage/space_prefs_store.dart';
import 'package:deskilo/core/ui/kit/progress_mark.dart';
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/presentation/me_example_places.dart';
import 'package:deskilo/features/me/presentation/personal_spaces_view.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../core/looking_around/look_samples.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/replacing_overrides.dart';
import 'me_app.dart';

const _home = '0ea54888-a3d7-441f-a025-ee4576cf2fa9';
const _mine = '00000000-0000-4000-8000-00005760c001';

Finder _key(String key) => find.byKey(ValueKey(key));

class _Door implements LookDoor {
  /// Why no visit begins; null while one does.
  PostgrestException? refuses;

  /// What it waits for before it answers.
  Completer<void>? waits;
  int begun = 0;

  @override
  Future<LookOffer> offer() async => throw StateError('who is signed in does not ask at the door');

  @override
  Future<({String id, DateTime endsAt})> enter() async {
    await waits?.future;
    if (refuses case final why?) throw why;
    return (id: 'visit-${++begun}', endsAt: DateTime.utc(2099));
  }
}

void main() {
  // the library of a visit is loaded when one begins; a test does not wait for the first time
  setUpAll(loadLookLibrary);

  final door = _Door();
  setUp(() => door
    ..refuses = null
    ..waits = null
    ..begun = 0);

  /// My places on their own, with one of mine unless [none]; [offer] is what the server shows.
  Future<ProviderContainer> pump(
    WidgetTester tester, {
    Future<LookOffer> Function()? offer,
    bool none = false,
    Size size = const Size(1200, 1600),
    double? textScale,
    Locale locale = const Locale('en'),
    SpacePrefsStore? prefs,
    GoRouter? router,
  }) async {
    final workspaces = none ? FakeWorkspaceRepository() : twoSpaces(serverDefault: null);
    if (!none) workspaces.workspaces[0] = workspaces.workspaces[0].copyWith(networkId: '$_home:$_mine');
    await pumpApp(
      tester,
      router == null ? const PersonalSpacesView() : null,
      router: router,
      overrides: replacingOverrides(
        standardTestOverrides(
          workspace: workspaces,
          me: FakeMeRepository()
            ..workspaceRefs = PersonalWorkspaceRefs.fromJson({
              'home': {'installation_id': _home},
              'refs': [
                if (!none)
                  {
                    'network_id': '$_home:$_mine',
                    'hosted_here': true,
                    'label': 'Pézenas',
                    'status': 'active',
                    'freshness': 'local',
                    'is_default': false,
                    'is_favorite': false,
                    'audience_fields': <String>[],
                  },
              ],
            }),
        ),
        [
          personalShellEnabledProvider.overrideWithValue(true),
          lookDoorProvider.overrideWithValue(door),
          if (prefs != null) spacePrefsStoreProvider.overrideWithValue(prefs),
          lookPlacesProvider.overrideWith((_) => offer == null ? Future.value(LookOffer.fromJson(sampleOffer())) : offer()),
        ],
      ),
      size: size,
      textScale: textScale,
      locale: locale,
    );
    await tester.pumpAndSettle();
    return ProviderScope.containerOf(tester.element(find.byType(PersonalSpacesView)));
  }

  Future<void> tapOn(WidgetTester tester, Finder what) async {
    await tester.tap(what);
    await tester.pumpAndSettle();
  }

  testWidgets('they stand under my places and say what they are; my places are counted without them', (tester) async {
    await pump(tester);
    expect(find.text('Example businesses'), findsOneWidget);
    expect(find.text('Mill'), findsOneWidget);
    expect(find.textContaining('Example, look only · Jun 30, 2027 · The valley'), findsNWidgets(2));
    expect(tester.widget<Text>(_key('my-spaces-count')).data, '1 place');
    expect(tester.getTopLeft(find.text('Mill')).dy, greaterThan(tester.getTopLeft(find.text('Pézenas')).dy));
  });

  testWidgets('each opens through the eyes it lends, and the visit leads back here', (tester) async {
    final person = await pump(tester);
    expect(find.byKey(MeExamplePlaces.openKey(sampleForge, LookSight.member)), findsNothing);
    await tapOn(tester, find.byKey(MeExamplePlaces.openKey(sampleMill, LookSight.member)));
    final visit = person.read(lookVisitProvider)!;
    expect((visit.business.id, visit.sight, visit.from), (sampleMill, LookSight.member, LookFrom.places));
    await tapOn(tester, find.byKey(MeExamplePlaces.openKey(sampleForge, LookSight.owner)));
    expect(person.read(lookVisitProvider)!.business.id, sampleForge);
  });

  testWidgets('a visit that is not given says why at its business, and may be asked for again', (tester) async {
    door.refuses = const PostgrestException(message: 'no', code: DkCode.dkr38, details: '{"reason" : "visits_used"}');
    final person = await pump(tester);
    final open = find.byKey(MeExamplePlaces.openKey(sampleMill, LookSight.owner));
    await tapOn(tester, open);
    expect(find.descendant(of: find.byKey(MeExamplePlaces.placeKey(sampleMill)), matching: _key('me-example-refused')), findsOneWidget);
    expect(find.text('No more visits today. Come back tomorrow.'), findsOneWidget);
    expect(person.read(lookVisitProvider), isNull);
    door.refuses = null;
    await tapOn(tester, open);
    expect(_key('me-example-refused'), findsNothing);
    expect(person.read(lookVisitProvider), isNotNull);
  });

  testWidgets('the search finds them by name, and a view of my own places leaves them out', (tester) async {
    await pump(tester);
    await tester.enterText(_key('my-spaces-search'), 'forg');
    await tester.pumpAndSettle();
    expect((find.text('Mill').evaluate().length, find.text('Forge').evaluate().length), (0, 1));
    expect(_key('my-spaces-no-match-discover'), findsOneWidget, reason: 'none of mine has the name, and the way to Discover stays');
    await tapOn(tester, _key('my-spaces-search-clear'));
    if (_key('my-spaces-filter-active').evaluate().isEmpty) {
      await tapOn(tester, _key('me-choice-menu')); // the views stand behind the chosen one where not all have room
    }
    await tapOn(tester, _key('my-spaces-filter-active'));
    expect(_key('me-examples'), findsNothing);
  });

  testWidgets('folded away they stay away', (tester) async {
    final prefs = InMemorySpacePrefsStore();
    await pump(tester, prefs: prefs);
    await tapOn(tester, _key('me-group-${MeExamplePlaces.groupId}'));
    await tester.pumpWidget(const SizedBox());
    await pump(tester, prefs: prefs);
    expect((find.text('Mill').evaluate().length, find.text('Example businesses').evaluate().length), (0, 1));
  });

  testWidgets('the search finds a name however its letters are written', (tester) async {
    expect(examplePlaces(LookOffer.fromJson(sampleOffer()), query: ' MÍLL ').single.business.name, 'Mill');
  });

  testWidgets('each way in says for the ear which business it opens', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    for (final said in ['Mill, Look as owner', 'Mill, Look as member', 'Forge, Look as owner']) {
      expect(find.semantics.byLabel(said), findsOne, reason: said);
    }
    semantics.dispose();
  });

  testWidgets('while a visit begins its business shows it, and who goes elsewhere meanwhile stays there', (tester) async {
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Scaffold(body: PersonalSpacesView())),
        GoRoute(path: '/elsewhere', builder: (_, _) => const Text('elsewhere')),
      ],
    );
    addTearDown(router.dispose);
    final person = await pump(tester, router: router);
    final waits = door.waits = Completer<void>();
    await tester.tap(find.byKey(MeExamplePlaces.openKey(sampleMill, LookSight.owner)));
    await tester.pump();
    Finder mark(String id) => find.descendant(of: find.byKey(MeExamplePlaces.placeKey(id)), matching: find.byType(ProgressMark));
    expect((mark(sampleMill).evaluate().length, mark(sampleForge).evaluate().length), (1, 0));
    unawaited(router.push('/elsewhere')); // the places stay alive behind it, as behind another tab of Me
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    waits.complete();
    await tester.pumpAndSettle();
    expect(find.text('elsewhere'), findsOneWidget);
    expect((door.begun, person.read(lookVisitProvider)), (1, null));
  });

  testWidgets('somebody without a place finds them too', (tester) async {
    await pump(tester, none: true);
    expect(_key('my-spaces-empty'), findsOneWidget);
    expect(find.text('Mill'), findsOneWidget);
  });

  testWidgets('a server that shows none, or does not answer, leaves the page as it is', (tester) async {
    for (final offer in [
      () async => const LookOffer(scenarios: []),
      () async => throw const PostgrestException(message: 'no such function', code: PgCode.pgrstFunctionNotFound),
    ]) {
      await pump(tester, offer: offer);
      expect(_key('me-examples'), findsNothing);
      expect(find.text('Pézenas'), findsOneWidget);
      expect(find.byType(ErrorWidget), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(minutes: 5)); // the read asks again by itself, and gives up
    }
  });

  for (final language in ['en', 'de', 'fr', 'es', 'it']) {
    testWidgets('a narrow telephone with large letters holds them in $language', (tester) async {
      await pump(tester, size: const Size(320, 3000), textScale: 2, locale: Locale(language));
      expect(tester.takeException(), isNull);
      expect(find.text('Forge'), findsOneWidget);
    });
  }
}

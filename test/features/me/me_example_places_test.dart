// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the made-up businesses a server shows stand under my places, each with a way in through its owner's eyes or a member's;
// they are never counted among mine, and where they cannot be read nothing is missing.
import 'package:deskilo/core/demo/demo_loader.dart' show loadLookLibrary;
import 'package:deskilo/core/looking_around/data/look_door.dart';
import 'package:deskilo/core/looking_around/data/look_scenario.dart';
import 'package:deskilo/core/looking_around/data/look_visit.dart';
import 'package:deskilo/core/looking_around/look_providers.dart';
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/presentation/me_example_places.dart';
import 'package:deskilo/features/me/presentation/personal_spaces_view.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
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
  Object? refuses;
  int begun = 0;

  @override
  Future<LookOffer> offer() async => throw StateError('who is signed in does not ask at the door');

  @override
  Future<({String id, DateTime endsAt})> enter() async {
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
    ..begun = 0);

  /// My places on their own, with one of mine unless [none]; [offer] is what the server shows.
  Future<ProviderContainer> pump(
    WidgetTester tester, {
    Future<LookOffer> Function()? offer,
    bool none = false,
    Size size = const Size(1200, 1600),
    double? textScale,
    Locale locale = const Locale('en'),
  }) async {
    final workspaces = none ? FakeWorkspaceRepository() : twoSpaces(serverDefault: null);
    if (!none) workspaces.workspaces[0] = workspaces.workspaces[0].copyWith(networkId: '$_home:$_mine');
    await pumpApp(
      tester,
      const PersonalSpacesView(),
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
    await tester.tap(find.byKey(MeExamplePlaces.openKey(sampleMill, LookSight.member)));
    await tester.pumpAndSettle();
    final visit = person.read(lookVisitProvider)!;
    expect((visit.business.id, visit.sight, visit.from), (sampleMill, LookSight.member, LookFrom.places));
    await tester.tap(find.byKey(MeExamplePlaces.openKey(sampleForge, LookSight.owner)));
    await tester.pumpAndSettle();
    expect(person.read(lookVisitProvider)!.business.id, sampleForge);
  });

  testWidgets('a visit that is not given says why at its business, and may be asked for again', (tester) async {
    door.refuses = const PostgrestException(message: 'no', code: 'DKR38', details: '{"reason" : "visits_used"}');
    final person = await pump(tester);
    final open = find.byKey(MeExamplePlaces.openKey(sampleMill, LookSight.owner));
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(MeExamplePlaces.placeKey(sampleMill)), matching: _key('me-example-refused')), findsOneWidget);
    expect(find.text('No more visits today. Come back tomorrow.'), findsOneWidget);
    expect(person.read(lookVisitProvider), isNull);
    door.refuses = null;
    await tester.tap(open);
    await tester.pumpAndSettle();
    expect(_key('me-example-refused'), findsNothing);
    expect(person.read(lookVisitProvider), isNotNull);
  });

  testWidgets('the search finds them by name, and a view of my own places leaves them out', (tester) async {
    await pump(tester);
    await tester.enterText(_key('my-spaces-search'), 'forg');
    await tester.pumpAndSettle();
    expect((find.text('Mill').evaluate().length, find.text('Forge').evaluate().length), (0, 1));
    expect(_key('my-spaces-no-match'), findsNothing);
    await tester.tap(_key('my-spaces-search-clear'));
    await tester.pumpAndSettle();
    if (_key('my-spaces-filter-active').evaluate().isEmpty) {
      await tester.tap(_key('me-choice-menu')); // the views stand behind the chosen one where not all have room
      await tester.pumpAndSettle();
    }
    await tester.tap(_key('my-spaces-filter-active'));
    await tester.pumpAndSettle();
    expect(_key('me-examples'), findsNothing);
  });

  testWidgets('folded away they stay away', (tester) async {
    await pump(tester);
    await tester.tap(_key('me-group-${MeExamplePlaces.groupId}'));
    await tester.pumpAndSettle();
    expect((find.text('Mill').evaluate().length, find.text('Example businesses').evaluate().length), (0, 1));
  });

  testWidgets('somebody without a place finds them too', (tester) async {
    await pump(tester, none: true);
    expect(_key('my-spaces-empty'), findsOneWidget);
    expect(find.text('Mill'), findsOneWidget);
  });

  testWidgets('a server that shows none, or does not answer, leaves the page as it is', (tester) async {
    for (final offer in [
      () async => const LookOffer(scenarios: []),
      () async => throw const PostgrestException(message: 'no such function', code: 'PGRST202'),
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

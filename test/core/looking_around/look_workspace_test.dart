// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The app of a visit: a container of its own, whose calls leave as the visitor's and whose settings stay out of the person's; and the
// way back to the page the visitor came from.
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/backend/context_client_providers.dart';
import 'package:deskilo/core/demo/look_workspace.dart';
import 'package:deskilo/core/looking_around/data/look_door.dart';
import 'package:deskilo/core/looking_around/data/look_scenario.dart';
import 'package:deskilo/core/looking_around/data/look_visit.dart';
import 'package:deskilo/core/looking_around/look_environment.dart';
import 'package:deskilo/core/looking_around/look_providers.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'look_samples.dart';

class _Door implements LookDoor {
  int begun = 0;

  @override
  Future<LookOffer> offer() async => LookOffer(scenarios: [sampleScenario()]);

  @override
  Future<({String id, DateTime endsAt})> enter() async => (id: 'visit-${++begun}', endsAt: DateTime.utc(2099));
}

void main() {
  final said = <String?>[];
  late GoRouter router;

  Future<(ProviderContainer, LookVisits)> enter(WidgetTester tester, {int status = 200, String body = '[]', LookFrom from = LookFrom.page}) async {
    said.clear();
    router = GoRouter(
      routes: [
        for (final at in ['/', Routes.look, Routes.meSpaces]) GoRoute(path: at, builder: (_, _) => Text('own $at', textDirection: TextDirection.ltr)),
      ],
    );
    addTearDown(router.dispose);
    final person = ProviderContainer(
      overrides: [
        routerProvider.overrideWithValue(router),
        lookDoorProvider.overrideWithValue(_Door()),
        lookServerProvider.overrideWithValue((server: 'https://one.example', publicKey: 'public-key')),
        lookTransportProvider.overrideWithValue(
          () => MockClient((r) async {
            said.add(r.headers[lookHeader]);
            return http.Response(body, status, request: r, headers: const {'content-type': 'application/json'});
          }),
        ),
      ],
    );
    addTearDown(person.dispose);
    final visits = person.read(lookVisitProvider.notifier);
    final scenario = sampleScenario();
    await visits.enter(scenario, scenario.businesses.first, LookSight.owner, from: from);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: person,
        child: Consumer(
          builder: (context, ref, _) => ref.watch(lookVisitProvider) == null
              ? MaterialApp.router(routerConfig: router)
              : const LookWorkspace(child: SizedBox(key: Key('app'))),
        ),
      ),
    );
    return (person, visits);
  }

  ProviderContainer app(WidgetTester tester) => ProviderScope.containerOf(tester.element(find.byKey(const Key('app'))), listen: false);

  Future<Object?> ask(WidgetTester tester) => tester.runAsync<Object?>(() async {
    try {
      return await app(tester).read(personalClientProvider).from('members').select();
    } on PostgrestException catch (e) {
      return e;
    }
  });

  testWidgets('the app inside is the visitor\'s: its calls say what they look at, and it is told that somebody visits', (tester) async {
    final (person, _) = await enter(tester);
    expect(app(tester), isNot(same(person)));
    expect((person.read(lookingAroundProvider), app(tester).read(lookingAroundProvider)), (false, true));
    await ask(tester);
    expect(said, ['$sampleMill/owner/visit-1']);
    expect(app(tester).read(personalClientProvider).auth.currentUser?.id, sampleOwner);
  });

  testWidgets('other eyes and another business begin the app anew, in the same visit', (tester) async {
    await enter(tester);
    final first = app(tester);
    LookEnvironment.maybeOf(tester.element(find.byKey(const Key('app'))))!.onLook(business: sampleScenario().businesses.last);
    await tester.pump();
    expect(app(tester), isNot(same(first)));
    await ask(tester);
    expect(said, ['$sampleForge/owner/visit-1']);
  });

  testWidgets('a visit the server ends stays on the page, and another one may begin there', (tester) async {
    final (person, _) = await enter(tester, status: 401, body: '{"code":"DKR38","details":"{\\"reason\\" : \\"visit_over\\"}","message":"over"}');
    expect(await ask(tester), isA<PostgrestException>());
    await tester.pump();
    expect(person.read(lookVisitProvider)?.ended, LookEnd.over);
    await LookEnvironment.maybeOf(tester.element(find.byKey(const Key('app'))))!.onAgain();
    await tester.pump();
    final visit = person.read(lookVisitProvider)!;
    expect((visit.id, visit.ended, visit.business.id), ('visit-2', null, sampleMill));
  });

  testWidgets('leaving gives the person their own app back, at the page in front of the businesses', (tester) async {
    final (person, _) = await enter(tester);
    LookEnvironment.maybeOf(tester.element(find.byKey(const Key('app'))))!.onLeave();
    await tester.pumpAndSettle();
    expect(person.read(lookVisitProvider), isNull);
    expect(find.text('own ${Routes.look}'), findsOneWidget);
  });

  testWidgets('a visit begun among the places of somebody who is signed in leads back there, from another business too', (tester) async {
    await enter(tester, from: LookFrom.places);
    LookEnvironment.maybeOf(tester.element(find.byKey(const Key('app'))))!.onLook(business: sampleScenario().businesses.last);
    await tester.pump();
    LookEnvironment.maybeOf(tester.element(find.byKey(const Key('app'))))!.onLeave();
    await tester.pumpAndSettle();
    expect(find.text('own ${Routes.meSpaces}'), findsOneWidget);
  });
}

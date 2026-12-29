// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The people of a business that moved, from the code on the old server to the business on the new one, and the owner's list there. The
// code is read only when the person asks, every refusal is a sentence, and the list tells a proof from a place taken without one.
import 'dart:convert';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/demo_business_move.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/backend/backend_endpoint.dart';
import 'package:deskilo/core/backend/backend_uri.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/mcp/presentation/business_move_screen.dart';
import 'package:deskilo/features/mcp/presentation/business_moved_screen.dart';
import 'package:deskilo/features/mcp/presentation/member_before_screen.dart';
import 'package:deskilo/features/mcp/providers/business_move_providers.dart';
import 'package:deskilo/features/workspace/application/pending_invitation.dart';
import 'package:deskilo/features/workspace/domain/business_move.dart';
import 'package:deskilo/features/workspace/domain/business_move_people.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/demo_journey.dart';
import '../../helpers/in_memory_fakes.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The business of the tests, on a new server that the app can open.
final _moved = BusinessMoved(
  name: 'Nordlicht Server',
  address: 'https://new-server.example.com',
  country: 'DE',
  movedAt: DateTime.utc(2026, 12, 1, 10),
  key: 'sb_publishable_demo0new0server0only000',
  server: demoNewServer,
);

Finder _key(String key) => find.byKey(ValueKey(key));


/// Shows [page] over a server that answers as [server] does.
Future<void> _open(WidgetTester tester, Widget page, FakeBusinessMoveRepository server, {Size size = const Size(390, 844), Locale? locale, double? textScale}) async {
  await pumpApp(tester, page, size: size, locale: locale, textScale: textScale, overrides: [
    ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), businessMove: server),
    installationAtProvider.overrideWithValue((_) async => 'another server'),
  ]);
  await tester.pumpAndSettle();
}

/// Brings [target] into sight and presses it.
Future<void> _press(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

/// Types [code] and confirms it.
Future<void> _give(WidgetTester tester, String code) async {
  await tester.enterText(_key('member-before-code'), code);
  await _press(tester, _key('member-before-confirm'));
}

void main() {
  test('a yes, a refusal and the list are read as the server writes them', () {
    final yes = MoveAnswer.fromJson(jsonDecode('{"confirmed": true, "workspace_id": "w", "name": "Nord", "status": "pending"}'));
    expect(yes, isA<MoveConfirmed>().having((c) => c.waits, 'waits', true));
    expect(MoveAnswer.fromJson(jsonDecode('{"refused": "${DkCode.dkr28}", "reason": "unknown"}')), isA<MoveRefused>());
    expect(movedPeopleFromJson(jsonDecode('{"arrived": false, "people": []}')), isNull);
    final people = movedPeopleFromJson(jsonDecode('{"arrived": true, "people": [{"member_id": "m", "name": "Anna", "how": "without_code", "rooms": ["test"], "status": "active"}]}'));
    expect(people!.people.single.room, MoveRoom.test);
    expect(MoveArrival.fromWire('else'), MoveArrival.withoutCode, reason: 'an unknown word proves nothing');
  });

  test('the way to the new server is kept for that server alone, and is no invitation', () async {
    final kept = PendingInvitations(InMemoryPendingInvitationStore(), FixedClock(DateTime.utc(2026, 12, 2)));
    final there = BackendEndpoint(_moved.address, _moved.key);
    await kept.keepMoved(there);
    expect(await kept.movedTo(there), isTrue);
    expect(await kept.offeredOn(there), isNull);
    expect(await kept.movedTo(const BackendEndpoint('https://old.example.com', 'k')), isFalse);
    await kept.clear();
    expect(await kept.movedTo(there), isFalse);
  });

  testWidgets('the code is asked for with the press and not before, and stands in groups of four', (tester) async {
    final server = FakeBusinessMoveRepository()..gone = _moved;
    await _open(tester, const BusinessMovedScreen(), server);
    expect(server.codesRead, 0);
    await _press(tester, _key('business-moved-code-show'));
    expect(server.codesRead, 1);
    expect(tester.widget<SelectableText>(_key('business-moved-code')).data, '7f3a 09c2 5be1 48d6 a190 2c4b e87d 53f0');
    expect(find.textContaining('I was a member before'), findsOneWidget);
  });

  testWidgets('a paused person and one without a code read why, and can ask again', (tester) async {
    final server = FakeBusinessMoveRepository()
      ..gone = _moved
      ..noCode = const PostgrestException(message: 'no', code: DkCode.dkr34, details: '{"reason": "paused"}');
    await _open(tester, const BusinessMovedScreen(), server);
    await _press(tester, _key('business-moved-code-show'));
    expect(find.textContaining('paused'), findsOneWidget);
    server.noCode = const PostgrestException(message: 'no', code: DkCode.dkr33, details: '{"reason": "no_code"}');
    await _press(tester, _key('business-moved-code-show'));
    expect(find.textContaining('no code for you'), findsOneWidget);
    server.noCode = null;
    await _press(tester, _key('business-moved-code-show'));
    expect(_key('business-moved-code'), findsOneWidget);
  });

  testWidgets('nobody is sent to an address where another server answers', (tester) async {
    await _open(tester, const BusinessMovedScreen(), FakeBusinessMoveRepository()..gone = _moved);
    await _press(tester, _key('business-moved-go'));
    expect(find.textContaining('another server answers'), findsOneWidget);
  });

  testWidgets('the page for a further server opens filled in, and the way there is kept without the code', (tester) async {
    final kept = InMemoryPendingInvitationStore();
    Object? given;
    final router = GoRouter(initialLocation: Routes.businessMoved, routes: [
      GoRoute(path: Routes.businessMoved, builder: (_, _) => const BusinessMovedScreen()),
      GoRoute(path: Routes.server, builder: (_, state) {
        given = state.extra;
        return const SizedBox();
      }),
    ]);
    addTearDown(router.dispose);
    final server = FakeBusinessMoveRepository()..gone = _moved;
    await pumpApp(tester, null, router: router, size: const Size(390, 844), overrides: [
      ...standardTestOverrides(workspace: FakeWorkspaceRepository.withWorkspace(), businessMove: server, pendingInvitation: kept),
      installationAtProvider.overrideWithValue((_) async => demoNewServer),
    ]);
    await tester.pumpAndSettle();
    await _press(tester, _key('business-moved-code-show'));
    await _press(tester, _key('business-moved-go'));
    expect(given, isA<BackendDescriptor>().having((d) => d.endpoint.url, 'address', _moved.address).having((d) => d.endpoint.key, 'key', _moved.key));
    final written = await kept.read();
    expect(written, contains('new-server.example.com'));
    expect(written, isNot(contains(server.ownCode)));
  });

  testWidgets('each refusal of a code is a sentence, a wrong one with how they are counted, and the next try goes through', (tester) async {
    final server = FakeBusinessMoveRepository()
      ..answers = {
        'used': const MoveRefused(DkCode.dkr29, '{"reason": "used", "day": "2026-12-03"}'),
        'rests': const MoveRefused(DkCode.dkr31, '{"reason": "arrived"}'),
        'member': const MoveRefused(DkCode.dkr30, '{"reason": "member_already"}'),
        'mine': const MoveConfirmed(workspaceId: 'w', name: 'Nord', waits: true),
      };
    await _open(tester, const MemberBeforeScreen(), server);
    await _press(tester, _key('member-before-confirm'));
    expect(server.confirmed, isEmpty, reason: 'an empty field is not sent');
    await _give(tester, 'wrong');
    expect(find.textContaining('After ten wrong codes'), findsOneWidget);
    await _give(tester, 'used');
    expect(find.textContaining('Dec 3, 2026'), findsOneWidget);
    expect(find.textContaining('After ten wrong codes'), findsNothing);
    await _give(tester, 'rests');
    expect(find.textContaining('does not work here'), findsOneWidget);
    await _give(tester, 'member');
    expect(find.textContaining('a member of the business already'), findsOneWidget);
    await _give(tester, 'mine');
    expect(find.textContaining('Nord'), findsOneWidget);
    expect(_key('member-before-waits'), findsOneWidget);
    expect(_key('member-before-problem'), findsNothing);
  });

  testWidgets('the owner reads who came with a code, who without, and who has not come', (tester) async {
    await _open(tester, const BusinessMoveScreen(), FakeBusinessMoveRepository());
    expect(tester.widget<Text>(_key('move-people-count')).data, '1 of 4 people came with their code');
    expect(tester.widget<Text>(_key('move-people-without')).data, '1 person without a code');
    expect(find.textContaining('without a code, in the live room'), findsOneWidget);
    expect(find.text('Has not come yet'), findsNWidgets(2));
    await tester.enterText(_key('move-people-search'), 'marta');
    await tester.pumpAndSettle();
    expect(_key('move-person-demo-moved-3'), findsOneWidget);
    expect(_key('move-person-demo-moved-1'), findsNothing);
    await tester.enterText(_key('move-people-search'), 'zz');
    await tester.pumpAndSettle();
    expect(_key('move-people-none'), findsOneWidget);
  });

  testWidgets('a business that did not come from another server has no list', (tester) async {
    await _open(tester, const BusinessMoveScreen(), FakeBusinessMoveRepository()..come = null);
    expect(_key('move-people'), findsNothing);
  });

  testWidgets('in the app: from the old page to the server page, and with the code into the business', (tester) async {
    tester.view
      ..physicalSize = const Size(1280, 900)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    // the Demo has clocks that never stand still
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    await settle();
    final scope = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    final router = scope.read(routerProvider);
    final server = scope.read(businessMoveRepositoryProvider) as FakeBusinessMoveRepository;
    final business = scope.read(currentWorkspaceProvider).value!;

    router.go(Routes.onboardingJoin);
    await settle();
    await tester.ensureVisible(_key('onboarding-member-before'));
    await tester.tap(_key('onboarding-member-before'));
    await settle();
    expect(router.state.uri.path, Routes.memberBefore);
    await tester.tap(_key('member-before-back'));
    await settle();
    expect(router.state.uri.path, '/onboarding', reason: 'back to where an invitation is entered');
    await tester.ensureVisible(_key('onboarding-member-before'));
    await tester.tap(_key('onboarding-member-before'));
    await settle();
    server.answers = {'mine': MoveConfirmed(workspaceId: business.id, name: business.name, waits: false)};
    await tester.enterText(_key('member-before-code'), 'mine');
    await tester.tap(_key('member-before-confirm'));
    await settle();
    await tester.tap(_key('member-before-open'));
    await settle();
    expect(router.state.uri.path, isNot(Routes.memberBefore), reason: 'the business opens without a new start of the app');
    expect(scope.read(currentWorkspaceProvider).value?.id, business.id);
  });

  for (final width in [390.0, 1440.0]) {
    for (final (name, page) in [('the old page', const BusinessMovedScreen()), ('the page for the code', const MemberBeforeScreen()), ('the owner\'s list', const BusinessMoveScreen())]) {
      testWidgets('$name holds German and large text at ${width.toInt()} px', (tester) async {
        await _open(tester, page, FakeBusinessMoveRepository()..gone = _moved, size: Size(width, 900), locale: const Locale('de'), textScale: 2);
        if (page is BusinessMovedScreen) await _press(tester, _key('business-moved-code-show'));
        if (page is MemberBeforeScreen) await _give(tester, 'falsch');
        expect(tester.takeException(), isNull);
      });
    }
  }
}

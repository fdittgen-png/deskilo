// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A server takes a set number of businesses. The first step of creating one asks once whether there is room: when there is
// none, it says so before anything is typed and shows the way to another server; a question that fails counts as room. When
// the server fills up in between, its refusal (DKR05) gives the same words, keeps what was typed, and the same creation can be
// sent again. Joining by an invitation, and a creation whose answer never arrived, are not held up.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/workspace/application/creation_intent.dart';
import 'package:deskilo/features/workspace/data/supabase_workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/business_start_draft.dart';
import 'package:deskilo/features/workspace/domain/creation_room.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/new_workspace.dart';
import 'package:deskilo/features/workspace/presentation/screens/onboarding_screen.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/onboarding_flow.dart';

const _full = PostgrestException(message: 'this server is full', code: DkCode.dkr05, details: '{"reason": "full"}');

/// A server that says whether it has room, or fails to; and that refuses a creation as long as [refuse] is set.
class _Server extends FakeWorkspaceRepository {
  bool refuse = false, silent = false;
  final sent = <NewWorkspace>[];

  @override
  Future<CreationRoom> creationRoom() async {
    final answer = await super.creationRoom();
    if (silent) throw const PostgrestException(message: 'no answer', code: '500');
    return answer;
  }

  @override
  Future<String> createWorkspace(NewWorkspace creation) async {
    sent.add(creation);
    if (refuse) throw _full;
    return super.createWorkspace(creation);
  }
}

/// Opens the creation on [server] at [size]; the page of the other servers is only a word.
Future<void> _open(WidgetTester tester, _Server server, {Size size = const Size(390, 844), Locale locale = const Locale('en'),
    InMemoryCreationDraftStore? drafts}) async {
  tester.view
    ..physicalSize = size
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    routes: [
      GoRoute(path: '/', builder: (_, _) => const OnboardingScreen()),
      for (final path in ['/setup', '/reserve']) GoRoute(path: path, builder: (_, _) => const SizedBox()),
      GoRoute(path: '/connections', builder: (_, _) => const Text('the other servers')),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...standardTestOverrides(workspace: server, creationDraft: drafts), kindsOfServer],
      child: MaterialApp.router(
        locale: locale,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

final _name = find.byKey(const ValueKey('onboarding-name'));
final _noRoom = find.byKey(const ValueKey('onboarding-no-room'));

/// A client whose server answers every call with [status] and [body].
SupabaseClient _client(int status, String body) => SupabaseClient(
  'http://localhost',
  'key',
  authOptions: const AuthClientOptions(autoRefreshToken: false),
  httpClient: MockClient((request) async => http.Response(body, status, request: request, headers: {'content-type': 'application/json'})),
);

void main() {
  final en = lookupAppLocalizations(const Locale('en'));

  for (final room in [CreationRoom.full, CreationRoom.closed]) {
    testWidgets('a server that is ${room.name} says so instead of the form', (tester) async {
      final server = _Server()..room = room;
      await _open(tester, server);
      expect(_noRoom, findsOneWidget);
      expect(find.text(en.refusalServerTakesNoBusiness), findsOneWidget);
      expect(_name, findsNothing, reason: 'nothing is typed in vain');
      expect(find.byKey(const ValueKey('wizard-next')), findsNothing);
      expect(server.roomReads, 1, reason: 'asked once');

      await tester.tap(find.byKey(const ValueKey('onboarding-no-room-connect')));
      await tester.pumpAndSettle();
      expect(find.text('the other servers'), findsOneWidget);
    });
  }

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the sentence and the way on fit at ${width.toInt()} px, in German too', (tester) async {
      await _open(tester, _Server()..room = CreationRoom.full, size: Size(width, 844), locale: const Locale('de'));
      expect(find.text(lookupAppLocalizations(const Locale('de')).refusalServerTakesNoBusiness), findsOneWidget);
      expect(find.byKey(const ValueKey('onboarding-no-room-connect')).hitTestable(), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('with room the form is shown, and the question is not asked again on the way back', (tester) async {
    final server = _Server();
    await _open(tester, server);
    expect(_noRoom, findsNothing);
    await tester.enterText(_name, 'Lev house');
    await tester.pumpAndSettle();
    await pressKey(tester, 'wizard-next');
    await pressKey(tester, 'wizard-back');
    expect(_name, findsOneWidget);
    expect(server.roomReads, 1);
  });

  testWidgets('a question that fails counts as room', (tester) async {
    final server = _Server()..silent = true;
    await _open(tester, server);
    expect(_name, findsOneWidget);
    expect(_noRoom, findsNothing);
    expect(server.roomReads, 1);
  });

  testWidgets('a creation whose answer never arrived is still repeated on a full server', (tester) async {
    final server = _Server()..room = CreationRoom.full;
    const sent = CreationIntent(
      requestId: '6b1d3f0e-0000-4000-8000-000000000001', name: 'Kraftwerk', countryCode: 'DE', currencyCode: 'EUR',
      timezone: 'Europe/Berlin', shape: CreationShape.test, templateId: null, start: BusinessStartDraft(kind: KnownBusinessKind.coworking));
    final drafts = InMemoryCreationDraftStore(CreationDraft(userId: 'user-1', savedAt: kTestNow, intent: sent).encode());
    await _open(tester, server, drafts: drafts);
    expect(_noRoom, findsNothing);
    await pressKey(tester, 'onboarding-create');
    expect(server.sent.single.requestId, sent.requestId);
  });

  testWidgets('who has an invitation still joins', (tester) async {
    await _open(tester, _Server()..room = CreationRoom.full);
    await tester.tap(find.text(en.onboardingJoinTab));
    await tester.pumpAndSettle();
    expect(_noRoom, findsNothing);
  });

  testWidgets('filled up in between: the same words, everything typed stays, and the same creation is sent again', (tester) async {
    final server = _Server()..refuse = true;
    await _open(tester, server);
    await tester.enterText(_name, 'Lev house');
    await tester.pump();
    await goToConfirm(tester);
    await pressKey(tester, 'onboarding-create');

    final banner = find.byKey(const ValueKey('onboarding-error'));
    expect(find.descendant(of: banner, matching: find.text(en.refusalServerTakesNoBusiness)), findsOneWidget);
    expect(find.textContaining('could not be confirmed'), findsNothing, reason: 'nothing was created');
    expect(find.text('Lev house'), findsWidgets);
    expect(find.byKey(const ValueKey('onboarding-confirm')), findsOneWidget);

    server.refuse = false;
    await pressKey(tester, 'onboarding-create');
    expect(server.sent, hasLength(2));
    expect(server.sent.last.requestId, server.sent.first.requestId);
    expect(server.workspaces.single.name, 'Lev house');
  });

  test('DKR05 is read by its code: nothing was made, and it is no refusal of the template or the currency', () {
    expect(isServerFullRefusal(_full), isTrue);
    expect(isCurrencyWithdrawnRefusal(_full), isFalse);
    expect(creationFailureOf(_full, earlier: false), CreationFailure.nothingMadeAsSaid);
    expect(isServerFullRefusal(const PostgrestException(message: 'this server is full', code: DkCode.dkr01)), isFalse);
  });

  test('the server answers in one word; one that does not know the question, and an unknown word, keep nobody out', () async {
    Future<CreationRoom> ask(int status, String body) => SupabaseWorkspaceRepository(_client(status, body)).creationRoom();
    expect(await ask(200, '"full"'), CreationRoom.full);
    expect(await ask(200, '"closed"'), CreationRoom.closed);
    expect(await ask(200, '"open"'), CreationRoom.open);
    expect(await ask(200, '"resting"'), CreationRoom.unknown);
    await expectLater(ask(404, '{"code": "PGRST202", "message": "Could not find the function"}'), throwsA(isA<PostgrestException>()));
    expect([for (final room in CreationRoom.values) if (room.isShut) room], [CreationRoom.full, CreationRoom.closed]);
  });
}

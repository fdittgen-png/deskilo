// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1636 — a creation is an intent frozen when it is sent. One test
// workspace is the default and the confirm step says how many workspaces,
// on which server and whether any bills for real. A country change keeps
// the owner's own currency and zone, and only the catalogue's codes pass.
// After a response that never came, the payload may not change until a
// retry of the SAME request has found out what happened, and a restart
// resumes that request for the account that sent it, and no other.
// After an answer that says nothing was made, the page says so, every entry
// may change, also after a restart, and a start from a template offers the
// one without.
import 'dart:async';
import 'dart:io';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/workspace/application/creation_intent.dart';
import 'package:deskilo/features/workspace/application/start_workspace.dart';
import 'package:deskilo/features/workspace/domain/business_start.dart';
import 'package:deskilo/features/workspace/domain/business_start_draft.dart';
import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/country_lookup.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/ready_made_templates.dart';
import '../../helpers/screens/onboarding_flow.dart';

Future<FakeWorkspaceRepository> pump(
  WidgetTester tester, {
  InMemoryCreationDraftStore? drafts,
  FakeWorkspaceRepository? workspace,
}) async {
  final repo = workspace ?? FakeWorkspaceRepository();
  tester.view.physicalSize = const Size(800, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    // A seeded failure must stay a failure, not be retried away.
    retry: workspace == null ? null : (_, _) => null,
    overrides: [...standardTestOverrides(workspace: repo, creationDraft: drafts), kindsOfServer],
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey('me-home-create')));
  await tester.pumpAndSettle();
  return repo;
}

Future<void> goTo(WidgetTester tester, String label) async {
  await tester.pump();
  if (label == 'Confirm') {
    await goToConfirm(tester);
    return;
  }
  // the steps ahead are not listed before the kind is chosen
  await tester.tap(find.text(label).evaluate().isEmpty ? find.byKey(const ValueKey('wizard-next')) : find.text(label));
  await tester.pumpAndSettle();
}

Future<void> tapKey(WidgetTester tester, String key) async {
  final target = find.byKey(ValueKey(key));
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> pressCreate(WidgetTester tester) async {
  await tapKey(tester, 'onboarding-create');
  ScaffoldMessenger.of(tester.element(find.byType(Scaffold).first))
      .hideCurrentSnackBar();
  await tester.pumpAndSettle();
}

/// Presses [button], which makes the business, and waits for the answer: a dialog then says what is still to be done.
Future<void> sends(WidgetTester tester, Finder button) async {
  await tester.ensureVisible(button);
  await tester.tap(button);
  for (var i = 0; i < 5; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const intent = CreationIntent(
  requestId: '6b1d3f0e-0000-4000-8000-000000000001',
  name: 'Kraftwerk',
  countryCode: 'DE',
  currencyCode: 'EUR',
  timezone: 'Europe/Berlin',
  shape: CreationShape.test,
  templateId: null,
    start: BusinessStartDraft(kind: KnownBusinessKind.coworking),
);

/// The server's answer with [code]; 504 is the gateway's.
PostgrestException answered(String code, [String message = 'a sentence of the server']) =>
    PostgrestException(message: message, code: code);

final _nothingMade = find.textContaining('Nothing was created');
final _withoutTemplate = find.byKey(const ValueKey('onboarding-create-without-template'));
final _pending = find.byKey(const ValueKey('onboarding-intent-pending'));

/// Fills in a coworking space from the plan the app ships, and sends it to a server that answers with [failure].
Future<FakeWorkspaceRepository> refusedStart(WidgetTester tester, Exception failure, InMemoryCreationDraftStore drafts) async {
  final repo = await pump(tester, drafts: drafts)..createFailure = failure;
  await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
  await goToConfirm(tester, plan: 'tiny');
  await pressCreate(tester);
  expect(repo.workspaces, isEmpty);
  return repo;
}

/// Closes the app and opens it again on the same device.
Future<FakeWorkspaceRepository> reload(WidgetTester tester, InMemoryCreationDraftStore drafts) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
  return pump(tester, drafts: drafts);
}

/// #1660 — a library that could not be read, or the one that [answers].
class _NoTemplates extends FakeWorkspaceRepository {
  Future<List<WorkspaceTemplate>>? answers;

  @override
  Future<List<WorkspaceTemplate>> fetchWorkspaceTemplates() async =>
      await (answers ?? (throw Exception('offline')));
}

/// The start of a business of services from the template 'tpl-own' of its owner, kept with what the server answered.
InMemoryCreationDraftStore keptOwnStart(CreationFailure failure) => InMemoryCreationDraftStore(CreationDraft(
  userId: 'user-1',
  savedAt: kTestNow,
  failure: failure,
  intent: const CreationIntent(
    requestId: '6b1d3f0e-0000-4000-8000-000000000002',
    name: 'Second studio',
    countryCode: 'FR',
    currencyCode: 'EUR',
    timezone: 'Europe/Paris',
    shape: CreationShape.test,
    templateId: 'tpl-own',
    start: BusinessStartDraft(kind: KnownBusinessKind.service),
    language: 'en',
  ),
).encode());

final _unreadStart = find.byKey(const ValueKey('onboarding-confirm-start-unread'));
final _chosenStart = find.byKey(const ValueKey('onboarding-confirm-template'));

void main() {
  group('the pure contract', () {
    test('each shape says how many it makes and whether one bills', () {
      expect(CreationShape.test.workspaceCount, 1);
      expect(CreationShape.test.realBilling, isFalse);
      expect(CreationShape.test.withTwin, isFalse);
      expect(CreationShape.real.workspaceCount, 1);
      expect(CreationShape.real.realBilling, isTrue);
      expect(CreationShape.pair.workspaceCount, 2);
      expect(CreationShape.pair.withTwin, isTrue);
    });

    test('only catalogue currencies and installable zones are placeable', () {
      expect(isPlaceable(currencyCode: 'eur', timezone: 'Europe/Paris'), isTrue);
      expect(isPlaceable(currencyCode: 'EURO', timezone: 'Europe/Paris'), isFalse);
      expect(isPlaceable(currencyCode: 'XYZ', timezone: 'Europe/Paris'), isFalse);
      expect(isPlaceable(currencyCode: 'EUR', timezone: 'Europe/Pairs'), isFalse);
    });

    test('what the answer to a creation says of the business', () {
      CreationFailure of(Object error, {bool earlier = false}) => creationFailureOf(error, earlier: earlier);
      const open = CreationFailure.open, nothing = CreationFailure.nothingMade, said = CreationFailure.nothingMadeAsSaid;

      // the server refused with a code, or stopped and undid everything
      for (final code in [PgCode.raiseException, PgCode.serializationFailure, PgCode.uniqueViolation, DkCode.dkn02, DkCode.dkx11, PgCode.pgrstJwtExpired]) {
        expect(of(answered(code)), nothing, reason: code);
      }
      for (final code in PgCode.undidEverything) {
        expect(of(answered(code)), nothing, reason: code);
        expect(of(answered(code), earlier: true), open, reason: '$code undid this attempt, not the one whose answer was lost');
      }
      // a refusal of the same request says that the one whose answer was lost made nothing either ...
      expect(of(answered(PgCode.raiseException), earlier: true), nothing);
      // ... but not when the server did not look at the request
      expect(of(answered(PgCode.pgrstJwtExpired, 'JWT expired'), earlier: true), open);

      // the refusals with a sentence of their own
      expect(of(answered(DkCode.dkr04)), said);
      expect(of(answered(DkCode.dkr05)), said);
      expect(of(const BusinessStartProfileChanged()), said);

      // nobody knows
      for (final code in ['502', '504', '08006', PgCode.adminShutdown, PgCode.crashShutdown, PgCode.cannotConnectNow]) {
        expect(of(answered(code)), open, reason: code);
      }
      expect(of(const PostgrestException(message: 'an answer without a code')), open);
      expect(of(const Refusal(message: 'a sentence', code: '')), open);
      expect(of(TimeoutException('the time of the app')), open);
      expect(of(const SocketException('reset')), open);
      expect(of(StateError('the response was lost')), open);
      expect(of(Exception('not supported: said by nobody')), open);
      expect(of(answered(PgCode.raiseException, creationRunningSentence)), open, reason: 'the first one is still at it');
    });

    test('the server says that a creation still runs in the words this app knows', () {
      expect(File('supabase/schema/functions/create_workspace_once.sql').readAsStringSync(),
          contains("raise exception '$creationRunningSentence'"));
    });

    test('a draft keeps what its answer said, and one of an earlier version is open', () {
      final now = DateTime.utc(2026, 9, 26, 12);
      CreationFailure back(String raw) => CreationDraft.decodeFor(raw, userId: 'user-1', now: now)!.failure;
      for (final failure in CreationFailure.values) {
        expect(back(CreationDraft(userId: 'user-1', savedAt: now, intent: intent, failure: failure).encode()), failure);
      }
      final plain = CreationDraft(userId: 'user-1', savedAt: now, intent: intent).encode();
      expect(plain, isNot(contains('failure')));
      expect(back(plain.replaceFirst('"v":2', '"v":2,"failure":"nobody knows it"')), CreationFailure.open);
    });

    test('a draft resumes for its own account while fresh, never another', () {
      final now = DateTime.utc(2026, 9, 26, 12);
      final raw = CreationDraft(userId: 'user-1', savedAt: now, intent: intent)
          .encode();
      expect(raw, isNot(contains('password')));
      final back = CreationDraft.decodeFor(raw, userId: 'user-1', now: now);
      expect(back?.intent.requestId, intent.requestId);
      expect(back?.intent.sameMaterial(intent), isTrue);
      expect(CreationDraft.decodeFor(raw, userId: 'user-2', now: now), isNull);
      expect(CreationDraft.decodeFor(raw, userId: null, now: now), isNull);
      expect(
        CreationDraft.decodeFor(raw,
            userId: 'user-1', now: now.add(const Duration(days: 8))),
        isNull,
      );
      expect(CreationDraft.decodeFor('{nope', userId: 'user-1', now: now),
          isNull);
    });
  });

  testWidgets('one test workspace is the default, and the confirm step '
      'says how many, where and whether it bills', (tester) async {
    final repo = await pump(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
    await goTo(tester, 'Confirm');
    expect(find.text('One test workspace'), findsOneWidget);
    expect(find.textContaining('No real billing'), findsOneWidget);
    expect(find.byKey(const ValueKey('onboarding-summary-server')), findsNothing,
        reason: 'the usual server is not named');
    await pressCreate(tester);
    expect(repo.createRequests.single.withTwin, isFalse);
    expect(repo.workspaces.single.environment, 'dev');
  });

  testWidgets('plans that failed to load: the business is created with the empty plan', (tester) async {
    final repo = _NoTemplates();
    await pump(tester, workspace: repo);
    await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
    await goTo(tester, 'Confirm');
    expect(find.byKey(const ValueKey('onboarding-confirm-template')), findsNothing);
    await pressCreate(tester);
    expect(repo.createRequests.single.templateId, isNull);
  });

  testWidgets('a real workspace is chosen, not defaulted, and says it bills',
      (tester) async {
    final repo = await pump(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
    await goTo(tester, 'Where');
    await tapKey(tester, 'onboarding-shape-real');
    await goTo(tester, 'Confirm');
    expect(find.textContaining('Real billing is possible'), findsOneWidget);
    await pressCreate(tester);
    expect(repo.workspaces.single.environment, 'prod');
    expect(repo.createRequests.single.withTwin, isFalse);
  });

  testWidgets('a country change keeps a currency the owner chose, and '
      'follows the one they did not touch', (tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
    await goTo(tester, 'Where');
    await tester.enterText(
        find.byKey(const ValueKey('onboarding-currency')), 'CHF');
    await pickInCountryLookup(
        tester, const ValueKey('onboarding-workspace-country-label'), 'Fran', 'FR');
    expect(
        tester
            .widget<TextField>(find.descendant(of: find.descendant(
                of: find.byKey(const ValueKey('onboarding-currency')),
                matching: find.byType(TextField),
              ), matching: find.byType(TextField), matchRoot: true))
            .controller!
            .text,
        'CHF',
        reason: 'the owner typed it');
    expect(
        tester
            .widget<TextField>(find.descendant(of: find.byKey(const ValueKey('onboarding-timezone')), matching: find.byType(TextField), matchRoot: true))
            .controller!
            .text,
        'Europe/Paris',
        reason: 'the zone was still the derived one');
  });

  testWidgets('an unknown currency or zone is refused on the field',
      (tester) async {
    final repo = await pump(tester);
    await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
    await goTo(tester, 'Where');
    await tester.enterText(
        find.byKey(const ValueKey('onboarding-currency')), 'EURO');
    // The zone is picked, never typed: its field is read-only and opens the
    // picker (#3563), so there is no wrong zone to refuse.
    expect(
      tester
          .widget<TextField>(find.descendant(of: find.descendant(
              of: find.byKey(const ValueKey('onboarding-timezone')),
              matching: find.byType(TextField),
            ), matching: find.byType(TextField), matchRoot: true))
          .readOnly,
      isTrue,
    );
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    expect(find.textContaining('currency code the app supports'), findsOneWidget);
    expect(repo.createRequests, isEmpty);
  });

  testWidgets('after a lost response the form is frozen: an edit is held '
      'back, and Retry as sent sends the same request unchanged',
      (tester) async {
    final repo = await pump(tester)
      ..createFailure = Exception('the response was lost');
    await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
    await goTo(tester, 'Confirm');
    await pressCreate(tester);
    expect(repo.workspaces, isEmpty);
    expect(find.byKey(const ValueKey('onboarding-create-without-template')),
        findsNothing, reason: 'a lost response is not a template refusal');
    expect(find.byKey(const ValueKey('onboarding-intent-pending')),
        findsOneWidget);

    // The owner changes the shape and presses Create: nothing is sent.
    await goTo(tester, 'Where');
    await tapKey(tester, 'onboarding-shape-pair');
    await goTo(tester, 'Confirm');
    await pressCreate(tester);
    expect(repo.createRequests, hasLength(1), reason: 'held back');
    expect(find.textContaining('Retry it exactly as it was sent'),
        findsOneWidget);

    await tapKey(tester, 'onboarding-intent-pending');
    await tester.tap(find.text('Retry as sent'));
    await tester.pumpAndSettle();
    expect(repo.createRequests, hasLength(2));
    expect(repo.createRequests.last.withTwin, isFalse,
        reason: 'sent as it was, not as edited');
    expect({for (final r in repo.createRequests) r.requestId}, hasLength(1));
    expect(repo.workspaces, hasLength(1));
  });

  testWidgets('a restart resumes the pending request for the same account',
      (tester) async {
    final drafts = InMemoryCreationDraftStore(CreationDraft(
      userId: 'user-1',
      savedAt: kTestNow,
      intent: intent,
    ).encode());
    final repo = await pump(tester, drafts: drafts);
    expect(find.byKey(const ValueKey('onboarding-confirm')), findsOneWidget);
    expect(find.textContaining('An earlier creation may have gone through'),
        findsOneWidget);
    await pressCreate(tester);
    expect(repo.createRequests.single.requestId, intent.requestId);
    expect(drafts.value, isNull, reason: 'confirmed, so forgotten');
  });

  testWidgets('a creation filled in in German goes on in German after a restart in English',
      (tester) async {
    final json = {...intent.toJson(), 'language': 'de'};
    final drafts = InMemoryCreationDraftStore(CreationDraft(
      userId: 'user-1',
      savedAt: kTestNow,
      intent: CreationIntent.fromJson(json)!,
    ).encode());
    final repo = await pump(tester, drafts: drafts);
    await pressCreate(tester);
    expect(repo.createRequests.single.requestId, intent.requestId);
    expect(repo.businessStarts.values.single.kindJson()['language'], 'de');
    expect(drafts.value, isNull, reason: 'confirmed, so forgotten');
  });

  testWidgets('another account\'s draft is neither resumed nor shown',
      (tester) async {
    final drafts = InMemoryCreationDraftStore(CreationDraft(
      userId: 'someone-else',
      savedAt: kTestNow,
      intent: intent,
    ).encode());
    await pump(tester, drafts: drafts);
    expect(find.byKey(const ValueKey('onboarding-confirm')), findsNothing);
    expect(find.byKey(const ValueKey('onboarding-intent-pending')),
        findsNothing);
  });

  testWidgets('a refusal with a code: nothing was made, and the business is created without the template',
      (tester) async {
    final drafts = InMemoryCreationDraftStore();
    final repo = await refusedStart(tester, answered(PgCode.serializationFailure), drafts);
    expect(_nothingMade, findsOneWidget);
    expect(find.textContaining('could not be confirmed'), findsNothing);
    expect(_pending, findsNothing, reason: 'nothing is open that a retry could find out');

    await tapKey(tester, 'onboarding-create-without-template');
    expect(repo.workspaces.single.name, 'Kraftwerk');
    expect(repo.createRequests.map((r) => r.templateId), ['tpl-tiny', null]);
    expect({for (final r in repo.createRequests) r.requestId}, hasLength(1));
    expect(drafts.value, isNull, reason: 'confirmed, so forgotten');
  });

  testWidgets('a refusal with a code: every entry may change, and the changed creation is sent', (tester) async {
    final repo = await refusedStart(tester, answered(PgCode.uniqueViolation), InMemoryCreationDraftStore());
    await goTo(tester, 'Where');
    await tapKey(tester, 'onboarding-shape-pair');
    await goToConfirm(tester);
    expect(_pending, findsNothing);
    expect(_withoutTemplate, findsOneWidget, reason: 'it still starts from the template that was refused');
    await pressCreate(tester);
    expect(repo.createRequests.map((r) => r.withTwin), [false, true]);
    expect(repo.workspaces, hasLength(1));
  });

  testWidgets('after a refusal with a code and a restart, the entries come back and may change', (tester) async {
    final drafts = InMemoryCreationDraftStore();
    final before = await refusedStart(tester, answered(PgCode.raiseException, 'not supported: a field'), drafts);
    final repo = await reload(tester, drafts);
    expect(find.byKey(const ValueKey('onboarding-confirm')), findsOneWidget);
    expect(find.text('Kraftwerk'), findsOneWidget);
    expect(_nothingMade, findsOneWidget);
    expect(_pending, findsNothing);
    expect(_withoutTemplate, findsOneWidget);

    await goTo(tester, 'Where');
    await tapKey(tester, 'onboarding-shape-real');
    await goToConfirm(tester);
    await tapKey(tester, 'onboarding-create-without-template');
    expect(repo.createRequests.single, (requestId: before.createRequests.single.requestId, templateId: null, withTwin: false));
    expect(repo.workspaces.single.environment, 'prod');
    expect(drafts.value, isNull);
  });

  for (final (what, failure) in [
    ('a 504', answered('504', 'upstream request timeout')),
    ('a lost answer', TimeoutException('no answer')),
    ('a creation that still runs', answered(PgCode.raiseException, creationRunningSentence)),
  ]) {
    testWidgets('$what offers only the retry, also after a restart', (tester) async {
      final drafts = InMemoryCreationDraftStore();
      await refusedStart(tester, failure, drafts);
      for (final restarted in [false, true]) {
        final repo = restarted ? await reload(tester, drafts) : null;
        expect(find.textContaining('could not be confirmed'), restarted ? findsNothing : findsOneWidget);
        expect(_nothingMade, findsNothing);
        expect(_withoutTemplate, findsNothing);
        expect(_pending, findsOneWidget);
        if (repo == null) continue;
        await tester.tap(find.text('Retry as sent'));
        await tester.pumpAndSettle();
        expect(repo.createRequests.single.templateId, 'tpl-tiny');
      }
    });
  }

  testWidgets('a lost answer and then a refusal with a code: the retry found out, and the entries are free',
      (tester) async {
    final repo = await refusedStart(tester, TimeoutException('no answer'), InMemoryCreationDraftStore());
    expect(_pending, findsOneWidget);
    repo.createFailure = answered(PgCode.queryCanceled);
    await pressCreate(tester);
    expect(_pending, findsOneWidget, reason: 'the server undid the retry, not the attempt before it');
    repo.createFailure = answered(PgCode.serializationFailure);
    await pressCreate(tester);
    expect(_nothingMade, findsOneWidget);
    expect(_pending, findsNothing);
    expect(_withoutTemplate, findsOneWidget);
  });

  testWidgets('a refusal with a sentence of its own keeps it, and offers no other start', (tester) async {
    final drafts = InMemoryCreationDraftStore();
    await refusedStart(tester, answered(DkCode.dkr04), drafts);
    expect(_nothingMade, findsNothing);
    expect(find.byKey(const ValueKey('onboarding-error')), findsOneWidget);
    expect(_withoutTemplate, findsNothing);
    await reload(tester, drafts);
    expect(_nothingMade, findsOneWidget, reason: 'the entries come back free to change');
    expect(_pending, findsNothing);
    expect(_withoutTemplate, findsNothing);
  });

  // The list of the configurations is what asks a business of services where it starts: unread, it says nothing of the start
  // that was chosen from it.
  for (final (what, library) in [
    ('cannot be read', _NoTemplates.new),
    ('has not come yet', () => _NoTemplates()..answers = Completer<List<WorkspaceTemplate>>().future),
  ]) {
    testWidgets('after a refusal and a restart, the chosen template is sent while the list $what', (tester) async {
      final repo = await pump(tester, drafts: keptOwnStart(CreationFailure.nothingMade), workspace: library());
      expect(_nothingMade, findsOneWidget);
      expect(_unreadStart, findsOneWidget, reason: 'the page says that the start stands, and that its name is not read');
      expect(_withoutTemplate, findsOneWidget);
      await sends(tester, find.byKey(const ValueKey('onboarding-create')));
      expect(repo.createRequests.map((r) => r.templateId), ['tpl-own']);
    });

    testWidgets('only the person gives the template up while the list $what', (tester) async {
      final drafts = keptOwnStart(CreationFailure.nothingMade);
      final repo = await pump(tester, drafts: drafts, workspace: library());
      await tapKey(tester, 'onboarding-create-without-template');
      expect(repo.createRequests.map((r) => r.templateId), [null]);
      expect(drafts.value, isNull, reason: 'confirmed, so forgotten');
    });

    testWidgets('a creation that may have been made is repeated with its template while the list $what', (tester) async {
      final repo = await pump(tester, drafts: keptOwnStart(CreationFailure.open), workspace: library());
      expect(_pending, findsOneWidget);
      expect(_withoutTemplate, findsNothing);
      await sends(tester, find.text('Retry as sent'));
      expect(repo.createRequests.map((r) => r.templateId), ['tpl-own']);
    });
  }

  testWidgets('the list is read again from the last page, and the chosen template stands there by its name', (tester) async {
    final library = _NoTemplates();
    await pump(tester, drafts: keptOwnStart(CreationFailure.nothingMade), workspace: library);
    expect(_chosenStart, findsNothing);
    library.answers = Future.value([readyMade('service'), const WorkspaceTemplate(id: 'tpl-own', key: 'own', name: 'My studio')]);
    await tapKey(tester, 'inline-banner-action');
    expect(_unreadStart, findsNothing);
    expect(find.descendant(of: _chosenStart, matching: find.text('My studio')), findsOneWidget);
  });

  testWidgets('the empty start is chosen on the page of the starts while the list cannot be read', (tester) async {
    final repo = await pump(tester, drafts: keptOwnStart(CreationFailure.nothingMade), workspace: _NoTemplates());
    await tapKey(tester, 'onboarding-change-plan');
    await tapKey(tester, 'template-empty');
    expect(find.byKey(const ValueKey('onboarding-template-picker')), findsOneWidget, reason: 'the page stays under the person');
    await tapKey(tester, 'wizard-next');
    expect(_unreadStart, findsNothing);
    expect(_withoutTemplate, findsNothing);
    await pressCreate(tester);
    expect(repo.createRequests.map((r) => r.templateId), [null]);
  });
}

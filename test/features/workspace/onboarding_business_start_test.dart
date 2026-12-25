// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The creation of a business from its first screen to its last, for the kinds that are asked differently. Every case goes
// through the page and looks at what the server received.
import 'dart:convert';

import 'package:deskilo/core/demo/data/business_kind_profiles.g.dart';
import 'package:deskilo/features/workspace/application/creation_intent.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:deskilo/features/workspace/domain/business_start.dart';
import 'package:deskilo/features/workspace/domain/setup_journey.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart' show VatRegime;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/screens/onboarding_flow.dart';

/// Opens the creation in a window [width] wide, in the country of [device], and names the business.
Future<FakeWorkspaceRepository> _open(
  WidgetTester tester, {
  double width = 390,
  Locale device = const Locale('fr', 'FR'),
  Override? kinds,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final repo = await pumpWithoutWorkspace(tester, deviceLocale: device, kinds: kinds);
  expect(_hasFocus(tester, 'onboarding-name'), isTrue, reason: 'the first field has the focus');
  await tester.enterText(_key('onboarding-name'), 'Atelier');
  await tester.pumpAndSettle();
  return repo;
}

/// The widget keyed [key].
Finder _key(String key) => find.byKey(ValueKey(key));

/// Presses "Next".
Future<void> _next(WidgetTester tester) => pressKey(tester, 'wizard-next');

/// Presses "Back".
Future<void> _back(WidgetTester tester) => pressKey(tester, 'wizard-back');

/// From the name to the questions of [kind].
Future<void> _toWork(WidgetTester tester, String kind) async {
  await _next(tester);
  await _next(tester);
  await pressKey(tester, 'business-kind-$kind');
  await _next(tester);
}

/// Presses the question [id].
Future<void> _answer(WidgetTester tester, String id) => pressKey(tester, 'setup-question-$id');

/// Whether the question [id] shows a yes.
bool _isYes(WidgetTester tester, String id) => switch (tester.widget(_key('setup-question-$id'))) {
  CheckboxListTile(:final value) => value!,
  SwitchListTile(:final value) => value,
  final other => fail('$id is a ${other.runtimeType}'),
};

/// Presses "Create" and returns what the server received for the one business it made.
Future<BusinessStart> _create(WidgetTester tester, FakeWorkspaceRepository repo) async {
  await pressKey(tester, 'onboarding-create');
  expect(repo.createRequests, hasLength(1));
  return repo.businessStarts[repo.workspaces.single.id]!;
}

/// Whether the focus is on the widget keyed [key], or inside it.
bool _hasFocus(WidgetTester tester, String key) {
  final focused = FocusManager.instance.primaryFocus?.context;
  if (focused == null) return false;
  final target = tester.element(_key(key));
  var found = focused == target;
  focused.visitAncestorElements((element) => !(found = found || element == target));
  return found;
}

/// Presses [key] on the keyboard.
Future<void> _type(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('a studio is created in five counted screens at ${width.toInt()} px', (tester) async {
      final repo = await _open(tester, width: width);
      for (final step in ['Step 1', 'Step 2']) {
        expect(find.text(step), findsWidgets);
        await _next(tester);
      }
      expect(find.text('Step 3'), findsWidgets);
      expect(find.textContaining('Step 3 of'), findsNothing);
      await pressKey(tester, 'business-kind-studio');
      expect(find.text('Step 3 of 5'), findsWidgets);
      await _next(tester);
      expect(find.text('Step 4 of 5'), findsWidgets);
      await _next(tester);
      expect(find.text('Step 5 of 5'), findsWidgets);
      expect(tester.takeException(), isNull);

      final start = await _create(tester, repo);
      expect(repo.workspaces.single.name, 'Atelier');
      expect(start.kind.kind, 'studio');
      expect(start.flags['sessions'], isTrue);
      expect(start.flags['placeBooking'], isNot(true));
      expect(start.tax!.regime, VatRegime.vatRegistered);
      expect(repo.createRequests.single.templateId, isNull);
    });
  }

  testWidgets('a freelancer registered for VAT in France starts with 20 % as the usual rate', (tester) async {
    final repo = await _open(tester);
    await _toWork(tester, 'freelancer');
    expect(_key('onboarding-vat-rate'), findsNothing);
    await _answer(tester, 'vat_registered');
    expect(find.descendant(of: _key('onboarding-work'), matching: find.textContaining('20')), findsOneWidget);
    await _next(tester);
    expect(find.descendant(of: _key('onboarding-confirm-vat'), matching: find.textContaining('20')), findsOneWidget);

    final tax = (await _create(tester, repo)).tax!;
    expect(tax.regime, VatRegime.vatRegistered);
    expect(tax.rates.singleWhere((r) => r.isDefault).percent, 20);
  });

  testWidgets('a freelancer who is not registered has no rate, and the last screen says so', (tester) async {
    final repo = await _open(tester);
    await _toWork(tester, 'freelancer');
    await _next(tester);
    expect(
      find.descendant(of: _key('onboarding-confirm-vat'), matching: find.text('You charge no VAT')),
      findsOneWidget,
    );

    final tax = (await _create(tester, repo)).tax!;
    expect(tax.regime, VatRegime.exempt, reason: 'the scheme of small businesses, whose sentence the invoices print');
    expect(tax.rates, isEmpty);
  });

  testWidgets('a practice in a country without VAT is not asked about it', (tester) async {
    final repo = await _open(tester, device: const Locale('en', 'US'));
    // VAT is the only question of a practice: without it there is no screen of questions
    expect(await goToConfirm(tester, kind: 'practice'), ['name', 'where', 'kind', 'confirm']);
    expect(find.text('Step 4 of 4'), findsWidgets);
    expect(_key('onboarding-confirm-vat'), findsNothing);

    final start = await _create(tester, repo);
    expect(start.kind.kind, 'practice');
    expect(start.tax, isNull);
  });

  testWidgets('a coworking space starts from the plan it chose', (tester) async {
    final repo = await _open(tester);
    expect(await goToConfirm(tester, plan: 'tiny'), ['name', 'where', 'kind', 'work', 'plan', 'confirm']);
    expect(_key('onboarding-confirm-template'), findsOneWidget);

    final start = await _create(tester, repo);
    expect(start.flags['placeBooking'], isTrue);
    expect(repo.createRequests.single.templateId, isNotNull);
  });

  testWidgets('a studio with places is offered the plans; without them no plan is sent', (tester) async {
    final repo = await _open(tester);
    await _toWork(tester, 'studio');
    await _answer(tester, 'books_places');
    expect(find.text('Step 4 of 6'), findsWidgets);
    await _next(tester);
    await pressKey(tester, 'template-tiny');
    await _back(tester);
    await _answer(tester, 'books_places');
    expect(find.text('Step 4 of 5'), findsWidgets);
    await _next(tester);
    expect(_key('onboarding-confirm'), findsOneWidget);
    expect(_key('onboarding-confirm-template'), findsNothing);

    final start = await _create(tester, repo);
    expect(start.flags['placeBooking'], isNot(true));
    expect(repo.createRequests.single.templateId, isNull);
  });

  testWidgets('a shop says what type of shop it is', (tester) async {
    final repo = await _open(tester);
    await _next(tester);
    await _next(tester);
    expect(_key('business-kind-shop-type'), findsNothing);
    await pressKey(tester, 'business-kind-shop');
    await pressKey(tester, 'business-kind-shop-type');
    await tester.tap(find.text('Bakery').last);
    await tester.pumpAndSettle();
    await goToConfirm(tester, kind: 'shop');

    final start = await _create(tester, repo);
    expect(start.kind.kind, 'shop');
    expect(start.shopType, 'bakery');
    expect(start.flags['stockManagement'], isTrue);
  });

  testWidgets('an association asks what its members owe, and nothing about quotes, orders and stock', (tester) async {
    final repo = await _open(tester);
    await _toWork(tester, 'association');
    expect(_isYes(tester, 'members_owe_money'), isTrue);
    for (final id in ['makes_quotes', 'takes_orders', 'runs_projects', 'keeps_stock']) {
      expect(_key('setup-question-$id'), findsNothing, reason: id);
    }
    await _next(tester);

    final start = await _create(tester, repo);
    expect(start.kind.kind, 'association');
    expect(start.setup!.answers['members_owe_money'], isTrue);
    expect(start.setup!.answers['makes_quotes'], isFalse);
  });

  testWidgets('a further kind brings its questions', (tester) async {
    final repo = await _open(tester);
    await _toWork(tester, 'studio');
    expect(_key('setup-question-makes_quotes'), findsNothing);
    await _back(tester);
    await pressKey(tester, 'onboarding-more-kinds');
    await pressKey(tester, 'business-kind-more-freelancer');
    await _next(tester);
    expect(_isYes(tester, 'makes_quotes'), isTrue);
    await _answer(tester, 'takes_orders');
    await _next(tester);

    final start = await _create(tester, repo);
    expect(start.kind.kind, 'studio');
    expect(start.kind.moreKinds, ['freelancer']);
    expect(start.flags['customerQuotes'], isTrue);
    expect(start.setup!.provenance.answerSource('takes_orders'), SetupAnswerSource.owner);
  });

  testWidgets('back and forward keep the answers; another kind keeps those it asks too', (tester) async {
    final repo = await _open(tester);
    await _toWork(tester, 'shop');
    await _answer(tester, 'vat_registered');
    await _answer(tester, 'makes_quotes');
    await _back(tester);
    await _next(tester);
    expect((_isYes(tester, 'vat_registered'), _isYes(tester, 'makes_quotes')), (false, true));

    await _back(tester);
    await pressKey(tester, 'business-kind-salon');
    await _next(tester);
    expect(_isYes(tester, 'vat_registered'), isFalse, reason: 'given by hand');
    expect(_isYes(tester, 'keeps_stock'), isFalse, reason: 'usual for a salon, not for a shop');
    await _next(tester);

    final setup = (await _create(tester, repo)).setup!;
    expect(setup.answers['makes_quotes'], isFalse, reason: 'a salon is not asked');
    expect(setup.answers['sells_at_counter'], isFalse);
    expect(setup.provenance.answerSource('vat_registered'), SetupAnswerSource.owner);
    expect(setup.provenance.answerSource('keeps_stock'), SetupAnswerSource.kind);
  });

  testWidgets('"Change" of the name, the place and the kind leads back to the last screen with "Next"', (tester) async {
    final repo = await _open(tester);
    await goToConfirm(tester, kind: 'freelancer');
    await pressKey(tester, 'onboarding-change-name');
    await tester.enterText(_key('onboarding-name'), 'Studio Nord');
    await _next(tester);
    expect(find.descendant(of: _key('onboarding-confirm'), matching: find.text('Studio Nord')), findsOneWidget);
    await pressKey(tester, 'onboarding-change-where');
    await tester.enterText(_key('onboarding-currency'), 'CHF');
    await _next(tester);
    expect(find.descendant(of: _key('onboarding-confirm'), matching: find.textContaining('CHF')), findsOneWidget);
    await pressKey(tester, 'onboarding-change-kind');
    await pressKey(tester, 'business-kind-service');
    await _next(tester);
    expect(_key('onboarding-confirm'), findsOneWidget);

    final start = await _create(tester, repo);
    expect(start.kind.kind, 'service');
    expect((repo.workspaces.single.name, repo.workspaces.single.currencyCode), ('Studio Nord', 'CHF'));
  });

  testWidgets('kinds that changed meanwhile are read again: nothing was made, and the next press makes one business', (
    tester,
  ) async {
    var read = 0;
    final repo = await _open(
      tester,
      kinds: businessKindsProvider.overrideWith((ref) async {
        read++;
        return [
          for (final (i, e) in businessKindProfiles.entries.indexed)
            BusinessKind(code: e.key, sortOrder: i, profile: e.value, profileVersion: read, profileDigest: 'read-$read'),
        ];
      }),
    );
    await _toWork(tester, 'shop');
    await _answer(tester, 'makes_quotes');
    await _next(tester);
    final before = read;
    repo.kindProfileMoved = true;
    await pressKey(tester, 'onboarding-create');
    expect(find.textContaining('have been read again'), findsOneWidget);
    expect(read, before + 1);
    expect(repo.workspaces, isEmpty);
    expect(_key('onboarding-confirm'), findsOneWidget);
    expect(_key('onboarding-intent-pending'), findsNothing, reason: 'nothing can have gone through');
    expect(_key('onboarding-functions-on-customerQuotes'), findsOneWidget);

    final start = await _create(tester, repo);
    expect((start.kind.kind, start.kind.version, start.kind.digest), ('shop', read, 'read-$read'));
    expect(start.flags['customerQuotes'], isTrue);
  });

  testWidgets('a draft from before the kinds goes on where the kind is asked, and makes one business', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    const requestId = '6b1d3f0e-0000-4000-8000-000000000001';
    final draft = InMemoryCreationDraftStore(
      jsonEncode({
        'v': 1,
        'userId': 'user-1',
        'savedAt': kTestNow.toUtc().toIso8601String(),
        'intent': {
          'requestId': requestId,
          'name': 'Kraftwerk',
          'countryCode': 'DE',
          'currencyCode': 'EUR',
          'timezone': 'Europe/Berlin',
          'shape': 'test',
          'templateId': null,
        },
      }),
    );
    final repo = await pumpWithoutWorkspace(tester, draft: draft);
    expect(_key('onboarding-kind'), findsOneWidget);
    expect(await goToConfirm(tester, kind: 'studio'), ['kind', 'work', 'confirm']);
    expect(_key('onboarding-intent-pending'), findsNothing);

    final start = await _create(tester, repo);
    expect(start.kind.kind, 'studio');
    expect(repo.createRequests.single.requestId, requestId);
    expect((repo.workspaces.single.name, repo.workspaces.single.countryCode), ('Kraftwerk', 'DE'));
    expect(draft.value, isNull);
  });

  testWidgets('each screen starts on its first field or choice, and Enter goes on', (tester) async {
    final repo = await _open(tester);
    await _type(tester, LogicalKeyboardKey.enter);
    expect(_hasFocus(tester, 'onboarding-workspace-country-label'), isTrue);
    await _next(tester);
    expect(_hasFocus(tester, 'business-kind-coworking'), isTrue);
    await _type(tester, LogicalKeyboardKey.space);
    await _type(tester, LogicalKeyboardKey.enter);
    expect(_key('onboarding-work'), findsOneWidget);
    expect(_hasFocus(tester, 'setup-question-gives_sessions'), isTrue);
    await _type(tester, LogicalKeyboardKey.enter);
    expect(_key('onboarding-template-picker'), findsOneWidget);
    expect(_hasFocus(tester, 'template-empty'), isTrue);
    await _next(tester);

    final start = await _create(tester, repo);
    expect(start.kind.kind, 'coworking');
    expect(start.setup!.answers['gives_sessions'], isFalse, reason: 'Enter goes on and answers nothing');
  });

  testWidgets('a screen opens at its top, however far the one before was scrolled', (tester) async {
    await _open(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    await _toWork(tester, 'shop');
    double scrolled() => Scrollable.of(tester.element(find.byType(Form))).position.pixels;
    expect(scrolled(), 0);
    await _next(tester);
    expect(_key('onboarding-confirm'), findsOneWidget);
    expect(scrolled(), 0);
  });

  testWidgets('Enter on a chosen kind unfolds nothing; on "We also do" and on "Back" it does what they say', (
    tester,
  ) async {
    await _open(tester);
    await _next(tester);
    await _next(tester);
    await _type(tester, LogicalKeyboardKey.space);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pump();
    expect(_key('business-kind-more-studio'), findsNothing);
    await tester.pumpAndSettle();
    expect(_key('onboarding-work'), findsOneWidget);

    Focus.of(tester.element(find.descendant(of: _key('wizard-back'), matching: find.byType(Row)).first)).requestFocus();
    await tester.pump();
    await _type(tester, LogicalKeyboardKey.enter);
    expect(_key('onboarding-kind'), findsOneWidget);

    final unfold = find.descendant(of: _key('onboarding-more-kinds'), matching: find.byType(Text)).first;
    Focus.of(tester.element(unfold)).requestFocus();
    await tester.pump();
    await _type(tester, LogicalKeyboardKey.enter);
    expect(_key('business-kind-more-studio'), findsOneWidget);
    expect(_key('onboarding-kind'), findsOneWidget);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The ready-made configurations in the creation of a business: who is offered which, in which words.
import 'dart:convert';
import 'dart:io';

import 'package:deskilo/features/workspace/domain/known_business_kind.dart';
import 'package:deskilo/features/workspace/domain/ready_made.dart';
import 'package:deskilo/features/workspace/domain/workspace_template.dart';
import 'package:deskilo/features/workspace/presentation/template_words.dart';
import 'package:deskilo/features/workspace/presentation/widgets/start_plan_card.dart';
import 'package:deskilo/features/workspace/presentation/widgets/template_card.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/country_lookup.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/ready_made_templates.dart';
import '../../helpers/screens/onboarding_flow.dart';

/// The keys of the configurations on the page, in their order; '' is the empty start.
List<String> _offered(WidgetTester tester) =>
    [for (final c in tester.widgetList<StartPlanCard>(find.byType(StartPlanCard))) c.template?.key ?? ''];

/// Goes through the creation with [kind] chosen, in [country] where one is named, to the screen after the questions.
Future<void> _toStart(WidgetTester tester, String kind, {String? country}) async {
  await tester.enterText(find.byType(TextFormField).first, 'Kraftwerk');
  await tester.pump();
  await pressKey(tester, 'wizard-next');
  if (country != null) {
    await pickInCountryLookup(tester, const ValueKey('onboarding-workspace-country-label'), country, country);
    await tester.pumpAndSettle();
  }
  await pressKey(tester, 'wizard-next');
  await pressKey(tester, 'business-kind-$kind');
  await pressKey(tester, 'wizard-next');
  if (find.byType(StartPlanCard).evaluate().isEmpty) await pressKey(tester, 'wizard-next');
}

void main() {
  testWidgets('a studio is offered the studio first, empty stays chosen', (tester) async {
    final repo = await pumpWithoutWorkspace(tester, templates: [readyMade('salon'), readyMade('studio')]);
    await _toStart(tester, 'studio');

    expect(_offered(tester), ['', 'ready_studio']);
    expect(tester.widgetList<StartPlanCard>(find.byType(StartPlanCard)).first.selected, isTrue);
    expect(find.text('3 classes, 1 course, 1 appointment, 2 passes'), findsOneWidget);
    await pressKey(tester, 'template-picker-show-all');
    expect(_offered(tester).take(2), ['', 'ready_studio']);
    expect(_offered(tester), containsAll(['ready_salon', 'tiny']));

    await pressKey(tester, 'template-ready_studio');
    await pressKey(tester, 'wizard-next');
    await tester.tap(find.text('Create workspace'));
    // behind the list of what is left the page still shows that it is busy, so nothing settles
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('configurationRefusals')), findsOneWidget);
    await tester.tap(find.byKey(const Key('configurationRefusalsOk')));
    await tester.pumpAndSettle();
    final sent = repo.createRequests.single;
    expect(sent.templateId, 'tpl-ready_studio');
    expect(repo.businessStarts.values.single.kindJson()['language'], 'en', reason: 'the language it was filled in');
  });

  testWidgets('a freelancer reaches the page too', (tester) async {
    await pumpWithoutWorkspace(tester, templates: [readyMade('freelancer')]);
    await _toStart(tester, 'freelancer');
    expect(_offered(tester), ['', 'ready_freelancer']);
  });

  final association = WorkspaceTemplate.fromRow(builtinTemplate('association_fr'));

  testWidgets('an association in France is offered the French configuration', (tester) async {
    await pumpWithoutWorkspace(tester, templates: [association, readyMade('studio')]);
    await _toStart(tester, 'association', country: 'FR');
    expect(_offered(tester), ['', 'association_fr']);
  });

  testWidgets('one elsewhere starts empty and finds it behind "all"', (tester) async {
    await pumpWithoutWorkspace(tester, templates: [association, readyMade('studio')]);
    await _toStart(tester, 'association', country: 'DE');
    expect(_offered(tester), [''], reason: 'neither the French one nor whatever comes first');
    await pressKey(tester, 'template-picker-show-all');
    expect(_offered(tester), containsAll(['association_fr', 'ready_studio']));
  });

  test('a ready-made configuration changes neither the language nor the place in VAT; one of a country says which', () {
    bool hasAmount(Object? v) => switch (v) {
      final Map<Object?, Object?> m => m.entries.any((e) => '${e.key}'.endsWith('_cents') && e.value != 0 && e.value != null || hasAmount(e.value)),
      final List<Object?> l => l.any(hasAmount),
      _ => false,
    };
    final files = Directory('supabase/templates').listSync().whereType<File>().where((f) => f.path.endsWith('.json'));
    expect(files, isNotEmpty);
    for (final f in files) {
      final t = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
      final workspace = (t['configuration'] as Map)['workspace'] as Map;
      expect(workspace.keys.toSet().intersection({'default_locale', 'vat_regime', 'vat_id', 'legal_id', 'tax_exemption_reason'}), isEmpty, reason: f.path);
      expect(t['entities'], isNot(contains('identity')), reason: f.path);
      // the plan of the tiny space is in English and read in the language of the reader
      final oneLanguage = (t['words'] as Map? ?? const {}).isEmpty && t['key'] != 'tiny';
      if (oneLanguage || hasAmount(t['configuration'])) {
        expect((t['regional'] as Map?)?.keys, containsAll(['country_code', 'currency_code', 'locale']), reason: f.path);
      }
    }
  });

  testWidgets('without one for the kind the page is left out', (tester) async {
    await pumpWithoutWorkspace(tester, templates: [readyMade('studio')]);
    await _toStart(tester, 'freelancer');
    expect(find.byType(StartPlanCard), findsNothing);
  });

  test('the names come from the words of the configuration; an older server sends none', () {
    final studio = readyMade('studio');
    expect(templateName(lookupAppLocalizations(const Locale('de')), studio), 'Yoga- und Bewegungsstudio');
    expect(templateName(lookupAppLocalizations(const Locale('en')), studio), 'Yoga and movement studio');
    expect(templateDescription(lookupAppLocalizations(const Locale('fr')), studio), startsWith('Pour un petit studio'));

    final searched = WorkspaceTemplate.fromRow(const {
      'id': 'x', 'key': 'ready_x', 'name': 'Studio', 'visibility': 'builtin', 'kinds': ['studio'],
      'words': {'name': {'it': 'Lo studio'}, 'description': <String, Object?>{}},
    });
    expect(templateName(lookupAppLocalizations(const Locale('it')), searched), 'Lo studio');

    final older = WorkspaceTemplate.fromRow(const {'id': 'x', 'key': 'ready_x', 'name': 'Studio', 'visibility': 'builtin'});
    expect(older.kinds, isEmpty);
    expect(templateName(lookupAppLocalizations(const Locale('de')), older), 'Studio');
  });

  test('a card counts what a configuration without a plan holds', () {
    final en = lookupAppLocalizations(const Locale('en'));
    expect(templateCounts(en, readyMade('shop')), '5 articles');
    expect(templateCounts(en, readyMade('salon')), '5 appointments');
    expect(templateCounts(en, readyMade('service')), '4 services');
  });

  test('the counts a search states give the same words as the configuration itself', () {
    final en = lookupAppLocalizations(const Locale('en'));
    WorkspaceTemplate searched([Map<String, Object?>? holds]) => WorkspaceTemplate.fromRow({
      'id': 'x', 'key': 'ready_x', 'name': 'Studio', 'visibility': 'builtin', 'holds': ?holds,
    });
    expect(
      templateCounts(en, searched(const {'classes': 3, 'courses': 1, 'appointments': 1, 'passes': 2})),
      templateCounts(en, readyMade('studio')),
    );
    expect(templateCounts(en, searched(const {'levels': 2, 'desks': 4, 'seats': 8})), en.libraryCounts(2, 4, 8));
    expect(templateCounts(en, searched()), en.libraryNoFloorPlan, reason: 'an older server sends nothing');
  });

  test('a configuration chosen for another kind is let go when the kind changes', () {
    final all = [readyMade('studio'), readyMade('shop')];
    expect(choiceAfterKind(all, 'tpl-ready_studio', KnownBusinessKind.shop), isNull);
    expect(choiceAfterKind(all, 'tpl-ready_studio', KnownBusinessKind.studio), 'tpl-ready_studio');
    expect(choiceAfterKind(all, 'tpl-mine', KnownBusinessKind.shop), 'tpl-mine');
  });

  for (final (width, scale) in [(390.0, 1.0), (390.0, 2.0), (768.0, 2.0), (1440.0, 1.0)]) {
    testWidgets('the card of the library at ${width.toInt()} px, text ${scale.toInt()}x: nothing cut', (tester) async {
      tester.view
        ..physicalSize = Size(width, 1600)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpApp(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            child: TemplateCard(
              template: readyMade('studio'),
              trailing: const FilledButton(onPressed: null, child: Text('Preview changes')),
            ),
          ),
        ),
        overrides: standardTestOverrides(),
      );
      expect(tester.takeException(), isNull);
      final words = tester.getRect(find.textContaining('For a small studio'));
      final action = tester.getRect(find.byType(FilledButton));
      if (width == 390) {
        expect(action.top, greaterThanOrEqualTo(words.bottom), reason: 'the action stands below the words');
        expect(words.width, greaterThan(300), reason: 'the words have the whole width');
      } else {
        expect(action.left, greaterThan(words.left), reason: 'the action stands beside the words');
      }
    });
  }
}

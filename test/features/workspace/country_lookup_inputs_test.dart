// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The business's own country is given in the country lookup, over the
// countries a business may be based in: the creation wizard, the setup step
// "name, country and time zone" and the workspace settings. Each one opens
// the lookup, names its options in the reader's language ("France · FR"),
// and saves the code that was picked; a country already stored that the
// lookup does not list stays shown and is saved unchanged until another one
// is picked.
import 'package:deskilo/core/demo/data/local_setup_repository.dart';
import 'package:deskilo/features/workspace/presentation/screens/onboarding/onboarding_country_field.dart';
import 'package:deskilo/features/workspace/presentation/screens/setup_step_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/country_lookup.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/workspace_settings_screen.dart';
import '../../helpers/workspace_settings_groups.dart';

const _wizard = ValueKey('onboarding-workspace-country-label');
const _settings = Key('workspaceSettingsCountry');

/// The setup step's country field, keyed by the code it holds.
ValueKey<String> _setup(String code) => ValueKey('setup-basics-country-$code');

/// A workspace whose stored country the catalogue does not list.
FakeWorkspaceRepository _storedUnknown() {
  final repository = FakeWorkspaceRepository.withWorkspace();
  repository.workspaces[0] = repository.workspaces[0].copyWith(countryCode: 'ZZ');
  return repository;
}

/// The wizard's field alone, in German, with the codes it reported.
Future<List<String>> _pumpWizard(WidgetTester tester, {String suggested = 'DE'}) async {
  final reported = <String>[];
  await pumpApp(
    tester,
    Scaffold(
      body: OnboardingCountryField(countryCode: suggested, onChanged: reported.add),
    ),
    locale: const Locale('de'),
  );
  return reported;
}

/// The setup step, with no draft left by another visit.
Future<void> _pumpSetup(WidgetTester tester, FakeWorkspaceRepository workspace, {Locale? locale}) async {
  await pumpApp(
    tester,
    SetupStepScreen(stepId: 'basics', moneyRecorded: (_, _) => false),
    size: const Size(360, 2400),
    locale: locale,
    overrides: standardTestOverrides(workspace: workspace, localSetup: FakeLocalSetupRepository()),
  );
  await tester.pumpAndSettle();
}

/// Answers the question a change of country may ask, then Save and the
/// lock's question when they come.
Future<void> _confirmAll(WidgetTester tester) async {
  for (final key in const ['country-change-confirm', 'lock-confirm-save']) {
    final button = find.byKey(ValueKey(key));
    if (button.evaluate().isNotEmpty) {
      await tester.tap(button);
      await tester.pumpAndSettle();
    }
  }
}

Future<void> _saveSetup(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('setup-basics-save')));
  await tester.tap(find.byKey(const ValueKey('setup-basics-save')));
  await tester.pumpAndSettle();
  await _confirmAll(tester);
}

/// Presses the settings' Save, once the page has seen what was typed.
Future<void> _saveSettings(WidgetTester tester) async {
  await tester.pump();
  await tester.tap(find.byKey(const Key('workspaceSettingsSave')));
  await tester.pumpAndSettle();
}

/// Changes a field of another section, so there is something to save.
Future<void> _changeAnotherField(WidgetTester tester) async {
  await openWorkspaceSettingsGroups(tester, ids: const ['community']);
  await tester.enterText(
    find.byKey(const Key('workspaceSettingsInvitationTemplate')),
    'https://chat.whatsapp.com/AbcdEfgh1234',
  );
}

void main() {
  group('the creation wizard', () {
    testWidgets('names the countries in the reader\'s language and reports '
        'the code picked', (tester) async {
      final reported = await _pumpWizard(tester);
      expect(countryLookupShown(tester, _wizard), 'Deutschland · DE');

      final label = await pickInCountryLookup(tester, _wizard, 'Frank', 'FR');

      expect(label, 'Frankreich · FR');
      expect(reported, ['FR']);
      expect(countryLookupShown(tester, _wizard), 'Frankreich · FR');
    });

    testWidgets('a suggestion the catalogue does not list is no choice: the '
        'field is empty until a country is picked', (tester) async {
      final reported = await _pumpWizard(tester, suggested: 'ZZ');
      expect(countryLookupShown(tester, _wizard), isEmpty);
      expect(reported, isEmpty);
    });

    testWidgets('typing a code on the way to a name chooses nothing until '
        'the field settles', (tester) async {
      final reported = await _pumpWizard(tester, suggested: 'FR');
      await searchCountryLookup(tester, _wizard, 'de', 'DE');
      expect(reported, isEmpty, reason: 'still typing: "de" may become "Dänemark"');
      await pickCountryOption(tester, 'DE');
      expect(reported, ['DE']);
    });
  });

  group('the setup step', () {
    testWidgets('opens the lookup in the reader\'s language and saves the '
        'code picked', (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace();
      await _pumpSetup(tester, workspace, locale: const Locale('de'));

      final label = await pickInCountryLookup(tester, _setup('DE'), 'Frank', 'FR');
      await _confirmAll(tester);

      expect(label, 'Frankreich · FR');
      expect(countryLookupShown(tester, _setup('FR')), 'Frankreich · FR');
      await _saveSetup(tester);
      expect(workspace.lastLocaleUpdate?[1], 'FR');
    });

    testWidgets('a country typed and not yet left is saved when Save is '
        'pressed', (tester) async {
      final workspace = FakeWorkspaceRepository.withWorkspace();
      await _pumpSetup(tester, workspace);

      await tester.enterText(countryLookupText(_setup('DE')), 'fr');
      await _saveSetup(tester);
      expect(workspace.lastLocaleUpdate?[1], 'FR');
    });

    testWidgets('a stored country the lookup does not list stays shown and is '
        'saved unchanged', (tester) async {
      final workspace = _storedUnknown();
      await _pumpSetup(tester, workspace);

      expect(countryLookupShown(tester, _setup('ZZ')), 'ZZ');
      await _saveSetup(tester);
      expect(workspace.lastLocaleUpdate?[1], 'ZZ');
    });
  });

  group('the workspace settings', () {
    testWidgets('open the lookup, name the countries and save the code '
        'picked', (tester) async {
      final workspace = await pumpWorkspaceSettings(tester);
      expect(countryLookupShown(tester, _settings), 'Germany · DE');

      final label = await pickInCountryLookup(tester, _settings, 'Fran', 'FR');
      await _confirmAll(tester);

      expect(label, 'France · FR');
      await _saveSettings(tester);
      expect(workspace.lastLocaleUpdate?[1], 'FR');
    });

    testWidgets('a country typed and not yet left is saved when Save is '
        'pressed', (tester) async {
      final workspace = await pumpWorkspaceSettings(tester);

      await tester.enterText(countryLookupText(_settings), 'fr');
      await _saveSettings(tester);
      await _confirmAll(tester);
      expect(workspace.lastLocaleUpdate?[1], 'FR');
    });

    testWidgets('a typed country whose change is declined at Save saves '
        'nothing and shows the stored country again', (tester) async {
      final workspace = await pumpWorkspaceSettings(tester);

      await tester.enterText(countryLookupText(_settings), 'ch');
      await _saveSettings(tester);
      final decline = find.byKey(const ValueKey('country-change-cancel'));
      expect(decline, findsOneWidget, reason: 'Switzerland does not offer a feature that is on');
      await tester.tap(decline);
      await tester.pumpAndSettle();

      expect(find.byKey(const ValueKey('country-change-cancel')), findsNothing, reason: 'asked once');
      expect(workspace.lastLocaleUpdate, isNull);
      expect(countryLookupShown(tester, _settings), 'Germany · DE');
    });

    testWidgets('a declined change shows the stored country again and saves '
        'it', (tester) async {
      final workspace = await pumpWorkspaceSettings(tester);

      await pickInCountryLookup(tester, _settings, 'Switz', 'CH');
      final decline = find.byKey(const ValueKey('country-change-cancel'));
      expect(decline, findsOneWidget, reason: 'Switzerland does not offer a feature that is on');
      await tester.tap(decline);
      await tester.pumpAndSettle();

      expect(countryLookupShown(tester, _settings), 'Germany · DE');
      await _changeAnotherField(tester);
      await _saveSettings(tester);
      expect(workspace.lastLocaleUpdate?[1], 'DE');
    });

    testWidgets('a stored country the lookup does not list stays shown and is '
        'saved unchanged', (tester) async {
      final workspace = await pumpWorkspaceSettings(tester, repository: _storedUnknown());

      expect(countryLookupShown(tester, _settings), 'ZZ');
      await _changeAnotherField(tester);
      await _saveSettings(tester);
      expect(workspace.lastLocaleUpdate?[1], 'ZZ');
    });
  });
}

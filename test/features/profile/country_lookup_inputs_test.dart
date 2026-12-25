// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A person's address names its country in the country lookup, over every
// country an address may name (not only where a business may be based): the
// identity form and the invoice address dialog. Each one opens the lookup,
// names its options in the reader's language ("France · FR"), and saves the
// code that was picked; a country already stored that the lookup does not
// list stays shown and is saved unchanged until another one is picked.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/country/country_catalog.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/profile/domain/profile.dart';
import 'package:deskilo/features/profile/presentation/widgets/personal_info_form.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/country_lookup.dart';
import '../../helpers/fake_profile_repository.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/open_my_account.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/which_me.dart';

const _identity = ValueKey('personal-info-country');
const _address = ValueKey('address-country');

/// The identity form alone, in German, holding [initial]; answers what
/// each Save sent.
Future<List<PersonalInfo>> _pumpIdentity(WidgetTester tester, PersonalInfo initial) async {
  final saved = <PersonalInfo>[];
  await pumpApp(
    tester,
    Scaffold(
      body: SingleChildScrollView(
        child: PersonalInfoForm(initial: initial, onSave: (info) async => saved.add(info)),
      ),
    ),
    locale: const Locale('de'),
    size: const Size(800, 2400),
  );
  await tester.pumpAndSettle();
  return saved;
}

Future<void> _saveIdentity(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const ValueKey('personal-info-save')));
  await tester.tap(find.byKey(const ValueKey('personal-info-save')));
  await tester.pumpAndSettle();
}

/// The app on My account, where the invoice address is the free-text
/// dialog (the structured identity is off), for a person whose address
/// names [country]; the dialog is open.
Future<FakeProfileRepository> _openAddress(WidgetTester tester, String country) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  final profile = FakeProfileRepository(
    profiles: [Profile(id: 'user-1', displayName: 'Test User', address: '12 Rua das Flores', countryCode: country)],
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [...standardTestOverrides(
        profile: profile,
        workspace: FakeWorkspaceRepository.withWorkspace(
          featureFlags: {WorkspaceFeature.personalInfo.name: false},
        ),
      ), newMe()],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  await openMyAccount(tester);
  final tile = find.byKey(const ValueKey('settings-address'));
  await tester.scrollUntilVisible(tile, 120, scrollable: accountScrollable());
  await tester.pumpAndSettle();
  await tester.tap(tile);
  await tester.pumpAndSettle();
  return profile;
}

Future<void> _saveAddress(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('address-save')));
  await tester.pumpAndSettle();
}

void main() {
  group('the identity form', () {
    testWidgets('opens the lookup in the reader\'s language and saves the '
        'code picked', (tester) async {
      final saved = await _pumpIdentity(tester, const PersonalInfo(lastName: 'Dupont', countryCode: 'DE'));
      expect(countryLookupShown(tester, _identity), 'Deutschland · DE');

      final label = await pickInCountryLookup(tester, _identity, 'Frank', 'FR');
      await _saveIdentity(tester);

      expect(label, 'Frankreich · FR');
      expect(saved.single.countryCode, 'FR');
    });

    testWidgets('names any country an address may name, not only where a '
        'business may be based', (tester) async {
      expect(CountryCatalog.isKnown('BR'), isFalse);
      final saved = await _pumpIdentity(tester, const PersonalInfo(lastName: 'Souza'));

      await pickInCountryLookup(tester, _identity, 'Brasil', 'BR');
      await _saveIdentity(tester);

      expect(saved.single.countryCode, 'BR');
    });

    testWidgets('a stored country the lookup does not list stays shown and is '
        'saved unchanged', (tester) async {
      final saved = await _pumpIdentity(tester, const PersonalInfo(lastName: 'Nemo', countryCode: 'ZZ'));
      expect(countryLookupShown(tester, _identity), 'ZZ');

      await _saveIdentity(tester);

      expect(saved.single.countryCode, 'ZZ');
    });

    testWidgets('a typed text that names no country is refused', (tester) async {
      final saved = await _pumpIdentity(tester, const PersonalInfo(lastName: 'Nemo', countryCode: 'DE'));
      await tester.enterText(countryLookupText(_identity), 'Atlantis');

      await _saveIdentity(tester);

      expect(saved, isEmpty);
    });
  });

  group('the invoice address dialog', () {
    testWidgets('opens the lookup and saves the code picked', (tester) async {
      final profile = await _openAddress(tester, 'DE');
      expect(countryLookupShown(tester, _address), 'Germany · DE');

      final label = await pickInCountryLookup(tester, _address, 'Fran', 'FR');
      await _saveAddress(tester);

      expect(label, 'France · FR');
      expect(profile.profiles.single.countryCode, 'FR');
    });

    testWidgets('a stored country the lookup does not list stays shown and is '
        'saved unchanged', (tester) async {
      final profile = await _openAddress(tester, 'ZZ');
      expect(countryLookupShown(tester, _address), 'ZZ');

      await _saveAddress(tester);

      expect(profile.profiles.single.countryCode, 'ZZ');
    });
  });
}

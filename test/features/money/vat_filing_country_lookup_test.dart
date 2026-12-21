// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The country of a VAT filing profile is given in the country lookup over the
// countries whose filing this build installs: it names them in the reader's
// language ("France · FR"), offers no country without a filing, saves the
// code picked, and keeps a stored country whose filing is not installed as
// stored until another one is picked.
import 'package:deskilo/features/money/application/jurisdiction/installed_vat_filings.dart';
import 'package:deskilo/features/money/data/in_memory_vat_filing_profile_repository.dart';
import 'package:deskilo/features/money/presentation/screens/vat_filing_profiles_screen.dart';
import 'package:deskilo/features/money/providers/bank_statement_providers.dart' show currentWorkspaceProvider;
import 'package:deskilo/features/money/providers/vat_filing_profile_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/country_lookup.dart';
import '../../helpers/pump_app.dart';

const _country = ValueKey('vat-filer-country');

const _workspace = Workspace(
  id: 'ws-1',
  name: 'Bottega',
  countryCode: 'IT',
  currencyCode: 'EUR',
  timezone: 'Europe/Rome',
  inviteCode: 'x',
);

/// The page over [repo], in [locale] when given.
Future<void> _pump(WidgetTester tester, InMemoryVatFilingProfiles repo, {Locale? locale}) async {
  await pumpApp(
    tester,
    const VatFilingProfilesScreen(),
    size: const Size(1440, 900),
    locale: locale,
    overrides: [
      currentWorkspaceProvider.overrideWith((ref) async => _workspace),
      vatFilingProfileRepositoryProvider.overrideWithValue(repo),
    ],
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Key key) async {
  await tester.ensureVisible(find.byKey(key));
  await tester.tap(find.byKey(key));
  await tester.pumpAndSettle();
}

/// The codes of the options the open lookup shows.
Set<String> _offered() => {
  for (final e in find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith('master-data-option-')).evaluate())
    (e.widget.key! as ValueKey<String>).value.substring('master-data-option-'.length),
};

void main() {
  testWidgets('names the countries in the reader\'s language and saves the code picked', (tester) async {
    final repo = InMemoryVatFilingProfiles();
    await _pump(tester, repo, locale: const Locale('de'));
    await _tap(tester, const ValueKey('vat-filer-add'));
    expect(countryLookupShown(tester, _country), 'Italien · IT', reason: "the business's own country, its filing installed");

    final label = await pickInCountryLookup(tester, _country, 'Frank', 'FR');

    expect(label, 'Frankreich · FR');
    expect(countryLookupShown(tester, _country), 'Frankreich · FR');
    expect(find.byKey(const ValueKey('vat-filer-it-cf')), findsNothing, reason: 'the sheet follows the French file');
    await _tap(tester, const ValueKey('vat-filer-save'));
    expect((await repo.profiles('ws-1')).single.countryCode, 'FR');
  });

  testWidgets('offers only the countries whose filing is installed', (tester) async {
    await _pump(tester, InMemoryVatFilingProfiles());
    await _tap(tester, const ValueKey('vat-filer-add'));
    final text = countryLookupText(_country);
    await tester.tap(text);
    await tester.pump();
    await tester.enterText(text, '');
    await tester.pumpAndSettle();

    final installed = {for (final f in installedVatFilings) f.descriptor.country};
    // the list is built lazily: what it shows is checked against the filings, and each filing is searched for
    expect(installed.containsAll(_offered()), isTrue, reason: 'offered ${_offered()}');
    for (final code in installed) {
      await searchCountryLookup(tester, _country, code, code);
    }

    await tester.enterText(text, 'Belg');
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('master-data-option-BE')), findsNothing, reason: 'Belgium has no filing installed');
  });

  testWidgets('a stored country whose filing is not installed stays shown and is saved unchanged', (tester) async {
    final repo = InMemoryVatFilingProfiles.starter('ws-1', 'BE');
    await _pump(tester, repo);
    final stored = (await repo.profiles('ws-1')).single;
    await _tap(tester, ValueKey('vat-filer-open-${stored.id}'));

    expect(countryLookupShown(tester, _country), 'BE');
    await _tap(tester, const ValueKey('vat-filer-save'));

    final rows = await repo.profiles('ws-1');
    expect(rows, hasLength(2), reason: 'a row is never changed: the sheet adds one');
    expect(rows.map((r) => r.countryCode), everyElement('BE'));
  });
}

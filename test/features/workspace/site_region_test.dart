// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3649 (3b) -- a site keeps the region of its address: it reads it, prints
// it where its country's layout places it, and its form asks for it as the
// identity form does -- required once the address is edited where the
// country needs one, while a site stored before keeps saving.
import 'package:deskilo/core/parties/party_values.dart';
import 'package:deskilo/core/ui/form_kit.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/presentation/widgets/site_edit_dialog.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _brera = Site(
  id: 's1',
  workspaceId: 'ws-1',
  name: 'Brera',
  street: 'Via Brera 7',
  postalCode: '20121',
  city: 'Milano',
  countryCode: 'IT',
);

/// The address of a business that only told its country.
const PostalAddress _inItaly = (street: '', postalCode: '', city: '', country: 'IT', subdivision: '');

/// Opens the form of [site], or of a new one of a business at [home]; what it closes with is in the list.
Future<List<SiteEditResult?>> _open(
  WidgetTester tester,
  Site? site, {
  Size size = const Size(900, 1600),
  PostalAddress home = _inItaly,
}) async {
  final results = <SiteEditResult?>[];
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => results.add(
              await showSiteForm(context, site: site, workspaceId: 'ws-1', home: home),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await _tap(tester, find.text('open'));
  return results;
}

final _save = find.byKey(const ValueKey('site-save'));
const _missing = 'An address in this country needs its region.';

/// Taps what [target] finds and waits until the screen rests.
Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  test('a site reads its region and prints it where its country places it', () {
    final s = Site.fromRow({
      'id': 's1',
      'street': 'Via Brera 7',
      'postal_code': '20121',
      'city': 'Milano',
      'country_code': 'IT',
      'subdivision': 'MI',
    });
    expect(s.subdivision, 'MI');
    expect(s.postalBlock, 'Via Brera 7\n20121 MILANO MI');
  });

  testWidgets('a site stored without its province keeps saving as it is', (
    tester,
  ) async {
    final results = await _open(tester, _brera);
    expect(find.text('Province'), findsOneWidget);
    await _tap(tester, _save);
    expect(results.single?.draft.subdivision, '');
  });

  testWidgets('once its address is edited, the province is asked for', (
    tester,
  ) async {
    final results = await _open(tester, _brera);
    await tester.enterText(
      find.byKey(const ValueKey('site-street')),
      'Via Brera 9',
    );
    await tester.tap(_save);
    await tester.pump();
    expect(results, isEmpty);
    expect(find.text(_missing), findsOneWidget);

    await _tap(tester, find.byKey(const ValueKey('site-region')));
    // The first province by name, so the open list shows it.
    await _tap(tester, find.text('Agrigento').last);
    await _tap(tester, _save);
    expect(results.single?.draft.subdivision, 'AG');
    expect(results.single?.draft.street, 'Via Brera 9');
  });

  // #4501 (WS-01) -- the country is picked from the catalogue and checked when it is saved; a stored one stays until changed
  testWidgets('a country outside the catalogue is refused when saved, a stored one is kept', (tester) async {
    final results = await _open(tester, _brera.copyWith(countryCode: 'ZZ'));
    expect(find.byKey(const ValueKey('site-country')), findsOneWidget);
    await _tap(tester, _save);
    expect(results.single?.draft.countryCode, 'ZZ', reason: 'unchanged: it saves as it was');

    final again = await _open(tester, _brera);
    await tester.enterText(find.byKey(const ValueKey('site-country')), 'QQ');
    await _tap(tester, _save);
    expect(again, isEmpty);
    expect(find.text('This is not a valid entry. Pick one from the list.'), findsOneWidget);
  });

  testWidgets('a new site asks as a customer does, starts in the workspace\'s country and needs only its name', (
    tester,
  ) async {
    final results = await _open(tester, null);
    final labels = [
      for (final field in tester.widgetList<TextField>(
        find.descendant(of: find.byType(AppFormSheet), matching: find.byType(TextField)),
      ))
        field.decoration?.labelText,
    ];
    expect(labels.take(6), ['VAT number', 'Site name', 'Street and number', 'Postal code', 'City', 'Country']);
    expect(find.byKey(const ValueKey('site-delete')), findsNothing, reason: 'there is nothing to delete yet');

    await _tap(tester, _save);
    expect(results, isEmpty);
    expect(find.text('A site needs a name.'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('site-name')), 'Annexe');
    await tester.pumpAndSettle();
    expect(find.text('A site needs a name.'), findsNothing);
    await tester.enterText(find.byKey(const ValueKey('site-vat')), 'IT01234567890');
    await _tap(tester, _save);
    final draft = results.single?.draft;
    expect((draft?.name, draft?.vatId, draft?.countryCode), ('Annexe', 'IT01234567890', 'IT'));
  });

  testWidgets('a new site at the address of a business that never gave its province is saved; abroad it needs none', (
    tester,
  ) async {
    const home = (street: 'Via Brera 7', postalCode: '20121', city: 'Milano', country: 'IT', subdivision: '');
    final results = await _open(tester, null, home: home);
    await tester.enterText(find.byKey(const ValueKey('site-name')), 'Annexe');
    await _tap(tester, _save);
    expect((results.single?.draft.city, results.single?.draft.subdivision), ('Milano', ''));

    final abroad = await _open(tester, null, home: (
      street: 'Via Brera 7',
      postalCode: '20121',
      city: 'Milano',
      country: 'IT',
      subdivision: 'MI',
    ));
    await tester.enterText(find.byKey(const ValueKey('site-name')), 'Lyon');
    await tester.enterText(find.byKey(const ValueKey('site-country')), 'FR');
    await _tap(tester, _save);
    final draft = abroad.single?.draft;
    expect((draft?.countryCode, draft?.subdivision), ('FR', ''), reason: 'the province stays with Italy');
  });

  testWidgets('a site is deleted from its form without a question, and Cancel decides nothing', (tester) async {
    final results = await _open(tester, _brera);
    await tester.enterText(find.byKey(const ValueKey('site-name')), 'Half typed');
    await tester.ensureVisible(find.byKey(const ValueKey('site-delete')));
    await _tap(tester, find.byKey(const ValueKey('site-delete')));
    expect(results, [(delete: true, draft: _brera)]);

    final left = await _open(tester, _brera);
    await _tap(tester, find.byKey(const ValueKey('form-sheet-cancel')));
    expect(left, [null]);
  });

  testWidgets('the default site has no VAT number of its own: the business keeps it', (tester) async {
    final results = await _open(tester, const Site(
      id: 's0',
      workspaceId: 'ws-1',
      name: 'Milano',
      countryCode: 'IT',
      vatId: 'IT01234567890',
      isDefault: true,
    ));
    expect(find.byKey(const ValueKey('site-vat')), findsNothing);
    expect(find.byKey(const ValueKey('site-exemption')), findsNothing);
    await _tap(tester, _save);
    expect(results.single?.draft.vatId, 'IT01234567890', reason: 'what is stored stays');
  });

  testWidgets('the form fits a phone', (tester) async {
    await _open(tester, _brera, size: const Size(360, 640));
    expect(tester.takeException(), isNull);
  });
}

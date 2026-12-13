// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4535 -- the legal form is picked from the country's list and its printed mention is composed from it and the share
// capital, in the seller's language; "Other" and a country without a list keep the free text; a text typed before is
// offered the matching entry and never rewritten by itself.
import 'package:deskilo/core/jurisdiction/installed_legal_forms.dart';
import 'package:deskilo/features/money/presentation/widgets/legal_form_field.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_workspace_context.dart';

Workspace _business(String country, String currency, String locale) => Workspace(
  id: 'ws-1',
  name: 'Atelier',
  countryCode: country,
  currencyCode: currency,
  timezone: 'Europe/Paris',
  inviteCode: 'x',
  defaultLocale: locale,
);

Future<LegalFormState> _open(
  WidgetTester tester, {
  String country = 'FR',
  String currency = 'EUR',
  String locale = 'fr',
  bool association = false,
  String text = '',
  Size size = const Size(390, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final state = LegalFormState()..text.text = text;
  addTearDown(state.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        currentWorkspaceProvider.overrideWith((ref) async => _business(country, currency, locale)),
        testReadyWorkspaceContext(),
      ],
      child: MaterialApp(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: LegalFormField(
              state: state,
              country: country,
              currency: currency,
              association: association,
              textField: TextField(key: const ValueKey('legal-identity-legal-form-own'), controller: state.text),
            ),
          ),
        ),
      ),
    ),
  );
  // the workspace the seller's language comes from is loaded before the owner touches the field, as in the app
  await ProviderScope.containerOf(tester.element(find.byType(LegalFormField))).read(currentWorkspaceProvider.future);
  await tester.pumpAndSettle();
  return state;
}

Future<void> _pick(WidgetTester tester, String label) async {
  await tester.tap(find.byKey(const ValueKey('legal-identity-form-pick')));
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining(label).last);
  await tester.pumpAndSettle();
}

void main() {
  test('every country list is well formed and cites its source', () {
    for (final country in ['CA', 'CH', 'DE', 'ES', 'FR', 'GB', 'IT', 'US']) {
      final list = installedLegalForms(country);
      expect(list, isNotEmpty, reason: '$country lists its forms');
      expect(list.map((e) => e.code).toSet(), hasLength(list.length), reason: '$country: a code never repeats');
      for (final e in list) {
        expect(e.abbreviation.trim(), isNotEmpty);
        expect(e.name.trim(), isNotEmpty);
        expect(e.association && e.takesCapital, isFalse, reason: '${e.code}: an association has no share capital');
      }
      // the United Kingdom has no association form to list (charities and CICs are not a legal form of trading)
      if (country != 'GB') expect(list.any((e) => e.association), isTrue, reason: '$country offers its associations');
    }
    expect(installedLegalForms('IE'), isEmpty, reason: 'a country with no add-on keeps the free text');
  });

  for (final (label, size) in [('390 wide', const Size(390, 900)), ('1440 wide', const Size(1440, 900))]) {
    group(label, () {
      testWidgets('a French SARL is picked, the capital typed, and the mention printed with it', (tester) async {
        final state = await _open(tester, size: size);
        await _pick(tester, 'SARL');
        expect(state.code, 'sarl');
        await tester.enterText(find.byKey(const ValueKey('legal-identity-capital')), '7500');
        await tester.pumpAndSettle();
        expect(state.capitalCentsIn('EUR'), 750000);
        expect(state.text.text.replaceAll(RegExp(r'\s'), ' '), 'SARL au capital de 7 500 €');
        expect(find.byKey(const ValueKey('legal-identity-form-preview')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('a form without a capital shows no capital field and prints the abbreviation', (tester) async {
        final state = await _open(tester, size: size);
        await _pick(tester, 'Entreprise individuelle');
        expect(state.text.text, 'EI');
        expect(find.byKey(const ValueKey('legal-identity-capital')), findsNothing);
      });

      testWidgets('Other with nothing typed yet shows the free text to type in', (tester) async {
        final state = await _open(tester, size: size);
        await tester.tap(find.byKey(const ValueKey('legal-identity-form-pick')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('legal-form-other')).last);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('legal-identity-legal-form-own')), findsOneWidget);
        await tester.enterText(find.byKey(const ValueKey('legal-identity-legal-form-own')), 'Cabinet Martin');
        expect(state.text.text, 'Cabinet Martin');
        expect(state.code, '');
      });

      testWidgets('Other keeps the text as typed', (tester) async {
        final state = await _open(tester, size: size, text: 'Cabinet Martin, profession libérale');
        expect(find.byKey(const ValueKey('legal-identity-legal-form-own')), findsOneWidget);
        expect(find.byKey(const ValueKey('legal-identity-form-suggestion')), findsNothing, reason: 'no list entry reads in it');
        expect(state.text.text, 'Cabinet Martin, profession libérale');
        expect(state.code, '');
      });

      testWidgets('a text typed before offers its entry and changes nothing until accepted', (tester) async {
        final state = await _open(tester, size: size, text: 'SARL au capital de 7 500 €');
        expect(find.byKey(const ValueKey('legal-identity-form-suggestion')), findsOneWidget);
        expect(state.text.text, 'SARL au capital de 7 500 €');
        expect(state.code, '');
        await tester.tap(find.byKey(const ValueKey('legal-identity-form-suggest-use')));
        await tester.pumpAndSettle();
        expect(state.code, 'sarl');
        expect(state.capitalCentsIn('EUR'), 750000);
        expect(state.text.text.replaceAll(RegExp(r'\s'), ' '), 'SARL au capital de 7 500 €');
        expect(find.byKey(const ValueKey('legal-identity-form-suggestion')), findsNothing);
      });
    });
  }

  testWidgets('a German GmbH prints its capital in the seller\'s language even when the screen is English', (tester) async {
    final state = await _open(tester, country: 'DE', locale: 'de');
    await _pick(tester, 'GmbH');
    await tester.enterText(find.byKey(const ValueKey('legal-identity-capital')), '25000');
    await tester.pumpAndSettle();
    expect(state.text.text.replaceAll(RegExp(r'\s'), ' '), 'GmbH, Stammkapital 25.000 €');
  });

  testWidgets('an association seller sees the association forms first', (tester) async {
    await _open(tester, association: true);
    await tester.tap(find.byKey(const ValueKey('legal-identity-form-pick')));
    await tester.pumpAndSettle();
    final first = tester.widgetList<Text>(find.descendant(of: find.byType(ListView), matching: find.byType(Text))).first;
    expect(first.data, startsWith('Association loi 1901'));
  });

  testWidgets('a country with no list shows the free text and nothing else', (tester) async {
    await _open(tester, country: 'IE', locale: 'en');
    expect(find.byKey(const ValueKey('legal-identity-form-pick')), findsNothing);
    expect(find.byKey(const ValueKey('legal-identity-legal-form-own')), findsOneWidget);
  });

  test('the form of an identity read from storage keeps what was stored', () {
    final legal = InvoiceLegal.fromJson({
      'legal_form': 'SARL au capital de 7 500 €',
      'legal_form_code': 'sarl',
      'share_capital_cents': 750000,
      'share_capital_currency': 'EUR',
    });
    expect(legal.legalFormCode, 'sarl');
    expect(legal.shareCapitalCents, 750000);
  });

  test('#4938 -- a share capital is kept at its currency\'s grain', () {
    final state = LegalFormState()..capital.text = '7500';
    expect(state.capitalCentsIn('EUR'), 750000);
    expect(state.capitalCentsIn('JPY'), 7500);
    expect(state.capitalCentsIn('BHD'), 7500000);
    expect(capitalGrainOf(''), 100, reason: 'a capital stored before its currency was, in hundredths');
  });
}

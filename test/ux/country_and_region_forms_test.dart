// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The country and the region of an address, in every form that asks for both:
// nothing below the country moves while it is typed, the region is asked for
// once the country is settled, and a region goes only with its own country.
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/l10n/context_l10n.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/widgets/billing_party_fields.dart';
import 'package:deskilo/features/money/presentation/widgets/suppliers_sheet.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/profile/presentation/widgets/personal_info_form.dart';
import 'package:deskilo/features/workspace/domain/site.dart';
import 'package:deskilo/features/workspace/presentation/widgets/site_edit_dialog.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/test_workspace_context.dart';

/// Shows [body] on a phone's width, tall enough for a whole form; [around] puts what the forms read above the app, as main does, so that a form opened over the
/// page finds it too.
Future<void> _pump(
  WidgetTester tester,
  Widget body, {
  Locale locale = const Locale('en'),
  Widget Function(Widget app)? around,
}) async {
  tester.view.physicalSize = const Size(390, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final app = MaterialApp(
    locale: locale,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Scaffold(body: body),
  );
  // the fields of a number ask the app how the numbers of each country are formed
  await tester.pumpWidget(around?.call(app) ?? ProviderScope(child: app));
  await tester.pumpAndSettle();
}

/// The customer's fields as their sheet draws them.
Widget _customer(BillingPartyFields party) => StatefulBuilder(
  builder: (context, setState) => SingleChildScrollView(
    child: Column(children: party.widgets(context.l10n, () => setState(() {}))),
  ),
);

/// A person's form, as an administrator edits it.
Widget _person(PersonalInfo initial, {ValueChanged<PersonalInfo>? onSave}) => SingleChildScrollView(
  child: PersonalInfoForm(initial: initial, managed: true, onSave: (info) async => onSave?.call(info)),
);

/// Opens the form of [site], or of a new one of a business in France; what it closes with goes to [onDone].
Future<void> _openSite(
  WidgetTester tester, {
  Site? site,
  Locale locale = const Locale('en'),
  ValueChanged<SiteEditResult?>? onDone,
}) async {
  const home = (street: '', postalCode: '', city: '', country: 'FR', subdivision: '');
  await _pump(
    tester,
    Builder(
      builder: (context) => TextButton(
        onPressed: () async {
          final result = await showSiteForm(context, site: site, workspaceId: 'ws-1', home: home);
          onDone?.call(result);
        },
        child: const Text('open'),
      ),
    ),
    locale: locale,
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

/// The widget keyed [key].
Finder _keyed(String key) => find.byKey(ValueKey(key));

/// Types [text] into the field keyed [key].
Future<void> _type(WidgetTester tester, String key, String text) async {
  await tester.enterText(_keyed(key), text);
  await tester.pumpAndSettle();
}

/// Presses Tab.
Future<void> _tab(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.tab);
  await tester.pumpAndSettle();
}

/// Types [name] letter by letter: [next] keeps its place and no region is asked for on the way.
Future<void> _typeAndWatch(WidgetTester tester, String form, String name, Finder next) async {
  final before = tester.getTopLeft(next);
  for (var i = 1; i <= name.length; i++) {
    final typed = name.substring(0, i);
    await _type(tester, '$form-country', typed);
    expect(tester.getTopLeft(next), before, reason: '"$typed" in $form');
    expect(_keyed('$form-region'), findsNothing, reason: '"$typed" in $form');
  }
}

/// A synthetic customer in Milan, with its country and region.
BillingPartyDraft _milan({String country = 'IT', String region = 'MI'}) => BillingPartyDraft(
  company: 'Esempio',
  street: 'Via Brera 7',
  postalCode: '20121',
  city: 'Milano',
  countryCode: country,
  subdivision: region,
);

void main() {
  // 'It' is the code of Italy, which has provinces: on the way to the name nothing may show for it.
  for (final name in ['Franc', 'Italy']) {
    testWidgets('a customer: the field below the country stays while "$name" is typed', (tester) async {
      final party = BillingPartyFields();
      addTearDown(party.dispose);
      await _pump(tester, _customer(party));
      await _typeAndWatch(tester, 'billing-customer', name, _keyed('billing-customer-legal-id'));
    });

    testWidgets('a site: the field below the country stays while "$name" is typed', (tester) async {
      await _openSite(tester);
      await _typeAndWatch(tester, 'site', name, _keyed('site-legal'));
    });

    testWidgets('a person: the field below the country stays while "$name" is typed', (tester) async {
      await _pump(tester, _person(const PersonalInfo()));
      await _typeAndWatch(tester, 'personal-info', name, _keyed('personal-info-vat-id'));
    });
  }

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets('a text that names no country moves nothing either, in ${locale.languageCode}', (tester) async {
      final party = BillingPartyFields();
      addTearDown(party.dispose);
      await _pump(tester, _customer(party), locale: locale);
      await _typeAndWatch(tester, 'billing-customer', 'Fxq', _keyed('billing-customer-legal-id'));
    });

    testWidgets('nor in the narrow form of a site, in ${locale.languageCode}', (tester) async {
      await _openSite(tester, locale: locale);
      await _typeAndWatch(tester, 'site', 'Fxq', _keyed('site-legal'));
    });
  }

  testWidgets('a supplier: the region is asked for once Italy is settled, and not before', (tester) async {
    await tester.pumpWidget(const SizedBox.shrink());
    await _pump(
      tester,
      const SingleChildScrollView(child: SuppliersView(workspaceId: 'ws')),
      around: (app) => ProviderScope(
        overrides: [
          supplierRepositoryProvider.overrideWithValue(FakeSupplierRepository()),
          testReadyWorkspaceContext(),
        ],
        child: app,
      ),
    );
    await tester.tap(_keyed('supplier-add'));
    await tester.pumpAndSettle();
    expect(_keyed('supplier-region'), findsNothing, reason: 'no country, no region');
    await _typeAndWatch(tester, 'supplier', 'Italy', _keyed('supplier-city'));
    await _tab(tester);
    expect(_keyed('supplier-region'), findsOneWidget);
  });

  testWidgets('Tab on a country with regions goes to its region', (tester) async {
    final party = BillingPartyFields();
    addTearDown(party.dispose);
    await _pump(tester, _customer(party));
    await _type(tester, 'billing-customer-country', 'IT');
    await _tab(tester);
    expect(party.read().countryCode, 'IT');
    final region = tester.element(_keyed('billing-customer-region'));
    final focused = FocusManager.instance.primaryFocus!.context!;
    var inside = false;
    focused.visitAncestorElements((e) => !(inside = e == region));
    expect(inside, isTrue);
  });

  testWidgets('a stored region is there again when its country is typed again', (tester) async {
    final party = BillingPartyFields(_milan());
    addTearDown(party.dispose);
    await _pump(tester, _customer(party));
    expect(_keyed('billing-customer-region'), findsOneWidget);
    await _type(tester, 'billing-customer-country', 'Fra');
    expect(_keyed('billing-customer-region'), findsOneWidget, reason: 'still typing');
    expect(party.read().subdivision, '', reason: 'and no province goes with "Fra"');
    await _type(tester, 'billing-customer-country', 'Ital');
    await _tab(tester);
    expect((party.read().countryCode, party.read().subdivision), ('IT', 'MI'));
    expect(find.text('Milano'), findsWidgets);
  });

  testWidgets('a region is not sent with another country', (tester) async {
    final party = BillingPartyFields(_milan());
    addTearDown(party.dispose);
    await _pump(tester, _customer(party));
    for (final (typed, code) in [('Fran', 'FR'), ('US', 'US')]) {
      await _type(tester, 'billing-customer-country', typed);
      await _tab(tester);
      expect((party.read().countryCode, party.read().subdivision), (code, ''));
    }
  });

  testWidgets('a stored region of a country that uses none is not shown and stays as stored', (tester) async {
    final party = BillingPartyFields(_milan(country: 'FR', region: 'IDF'));
    addTearDown(party.dispose);
    await _pump(tester, _customer(party));
    expect(_keyed('billing-customer-region'), findsNothing);
    expect(party.read().subdivision, 'IDF');
    await _type(tester, 'billing-customer-country', 'Ger');
    await _tab(tester);
    expect((party.read().countryCode, party.read().subdivision), ('DE', ''));
  });

  testWidgets('a site saved while the country has the focus is sent without the old region', (tester) async {
    SiteEditResult? saved;
    const site = Site(id: 's1', workspaceId: 'ws-1', name: 'Brera', city: 'Milano', countryCode: 'IT', subdivision: 'MI');
    await _openSite(tester, site: site, onDone: (result) => saved = result);
    await _type(tester, 'site-country', 'fr');
    await tester.tap(_keyed('site-save'));
    await tester.pumpAndSettle();
    expect((saved?.draft.countryCode, saved?.draft.subdivision), ('FR', ''));
  });

  testWidgets('a person who empties the country is saved without one', (tester) async {
    PersonalInfo? saved;
    await _pump(
      tester,
      _person(
        const PersonalInfo(firstName: 'Alex', lastName: 'Martin', countryCode: 'IT', subdivision: 'MI'),
        onSave: (info) => saved = info,
      ),
    );
    await _type(tester, 'personal-info-country', '');
    await tester.tap(_keyed('personal-info-save'));
    await tester.pumpAndSettle();
    expect((saved?.countryCode, saved?.subdivision), ('', ''));
  });
}

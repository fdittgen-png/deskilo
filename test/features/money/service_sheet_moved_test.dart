// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form for services while somebody else changes the same service: it stays open and says under the field what is
// stored now; the person takes it or keeps their own. A save that is not answered leaves the form with what was typed.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/save_service.dart';
import 'package:deskilo/features/money/domain/commercial_terms_repository.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// The Demo's services with a server that does not answer a change.
class _Silent implements CommercialTermsRepository {
  _Silent(this._terms);
  final CommercialTermsRepository _terms;

  @override
  Future<List<ServiceItem>> fetchServices(String workspaceId, {bool includeInactive = false}) =>
      _terms.fetchServices(workspaceId, includeInactive: includeInactive);

  @override
  Future<ServiceItem> updateService(ServiceItem seen, ServiceChange change) async => throw TimeoutException('no answer');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// Opens the services at [width] and the form of the service "Flat white", which costs 4.50.
Future<({DemoMoney money, ServiceItem seen})> _open(WidgetTester tester, {double width = 390, bool silent = false}) async {
  tester.view
    ..physicalSize = Size(width, 1600)
    ..devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  final seen = await money.commercialTerms.createService('ws-1', name: 'Flat white', priceCents: 450);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      ...standardTestOverrides(money: money),
      if (silent) saveServiceProvider.overrideWithValue(SaveService(_Silent(money.commercialTerms))),
    ],
    child: const DeskiloApp(),
  ));
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/services'));
  await tester.pumpAndSettle();
  await _tap(tester, find.text('Flat white').first);
  expect(_key('services-price'), findsOneWidget);
  return (money: money, seen: seen);
}

/// Brings [finder] into view and taps it.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// What the field [k] holds.
String _text(WidgetTester tester, String k) =>
    tester.widget<EditableText>(find.descendant(of: _key(k), matching: find.byType(EditableText))).controller.text;

/// The service as it is stored.
ServiceItem _stored(DemoMoney money, ServiceItem seen) => money.services.firstWhere((s) => s.id == seen.id);

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('a price changed meanwhile is said under it, and the form stays open, ${width.round()} px', (tester) async {
      final (:money, :seen) = await _open(tester, width: width);
      await money.commercialTerms.updateService(seen, const ServiceChange(priceCents: 480));
      await tester.enterText(_key('services-price'), '5.00');
      await _tap(tester, _key('services-save'));
      expect(find.textContaining('The price is €4.80 now, you saw €4.50.'), findsOneWidget);
      expect(_stored(money, seen).priceCents, 480);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('taking the price keeps the name that was typed, and the next save goes through', (tester) async {
    final (:money, :seen) = await _open(tester);
    await money.commercialTerms.updateService(seen, const ServiceChange(priceCents: 480));
    await tester.enterText(_key('services-name'), 'Espresso');
    await tester.enterText(_key('services-price'), '5.00');
    await _tap(tester, _key('services-save'));
    await _tap(tester, _key('moved-take-price_cents'));
    expect((_text(tester, 'services-price'), _text(tester, 'services-name')), ('4.80', 'Espresso'));
    await _tap(tester, _key('services-save'));
    expect(_key('services-save'), findsNothing);
    expect((_stored(money, seen).name, _stored(money, seen).priceCents), ('Espresso', 480));
  });

  testWidgets('keeping the own price saves it and closes the form', (tester) async {
    final (:money, :seen) = await _open(tester);
    await money.commercialTerms.updateService(seen, const ServiceChange(priceCents: 480));
    await tester.enterText(_key('services-price'), '5.00');
    await _tap(tester, _key('services-save'));
    await _tap(tester, _key('moved-keep-price_cents'));
    expect(_key('services-save'), findsNothing);
    expect(_stored(money, seen).priceCents, 500);
  });

  testWidgets('a value of a group of fields is taken into its group', (tester) async {
    final (:money, :seen) = await _open(tester);
    await _tap(tester, _key('services-public'));
    await tester.enterText(_key('services-offer-party'), '4');
    await money.commercialTerms.updateService(
      seen, const ServiceChange(details: ServiceDetails(offerTerms: ServiceOfferTerms(partySize: 9))));
    await _tap(tester, _key('services-save'));
    await _tap(tester, _key('moved-take-offer_party_size'));
    expect(_text(tester, 'services-offer-party'), '9');
    await _tap(tester, _key('services-save'));
    expect((_stored(money, seen).isPublic, _stored(money, seen).offerTerms.partySize), (true, 9));
  });

  testWidgets('without an answer the form stays open with what was typed', (tester) async {
    await _open(tester, silent: true);
    await tester.enterText(_key('services-price'), '5.00');
    await _tap(tester, _key('services-save'));
    expect(_key('services-refused'), findsOneWidget);
    expect(_text(tester, 'services-price'), '5.00');
  });
}

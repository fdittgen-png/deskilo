// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3552 — one service editor, for the services screen and the setup step: a
// problem is said under its own field and nothing is stored; what a service
// says about itself (description, duration, category, shown on the public
// page) is saved with it; a VAT rate that could not be read is said, never a
// missing field; the list groups the services by category, the uncategorised
// last, and fits a phone. The Demo's practice has six services in two
// categories, its sessions with their durations.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/seed/demo_second_space_money_seed.dart';
import 'package:deskilo/core/ui/form_choice_controls.dart';
import 'package:deskilo/features/money/application/save_service.dart';
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/service_category_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

Future<DemoMoney> _pump(
  WidgetTester tester, {
  DemoMoney? money,
  FakeWorkspaceRepository? workspace,
  Size size = const Size(800, 1600),
  List<Override> extra = const [],
  ServiceCategoryRepository? categories,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  money ??= DemoMoney();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(money: money, workspace: workspace, serviceCategories: categories),
        ...extra,
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/services'),
  );
  await tester.pumpAndSettle();
  return money;
}

Future<void> _openNew(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('services-new')));
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder _key(String k, {bool skipOffstage = true}) => find.byKey(ValueKey(k), skipOffstage: skipOffstage);

/// The currency written beside the amount in the field of key [k].
String? _currencyOf(WidgetTester tester, String k) =>
    tester.widget<TextField>(find.descendant(of: _key(k), matching: find.byType(TextField))).decoration!.suffixText;

void main() {
  testWidgets('the price names the currency of the business', (tester) async {
    await _pump(tester);
    await _openNew(tester);
    expect(_currencyOf(tester, 'services-price'), 'EUR');
  });

  for (final (regime, hint) in [('vat_registered', 'Price, VAT included'), ('exempt', null)]) {
    for (final width in [390.0, 768.0, 1440.0]) {
      testWidgets('the price fields say ${hint ?? 'only their name'}: $regime, ${width.round()} wide', (tester) async {
        final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: {'promotions': true});
        workspace.workspaces[0] = workspace.workspaces[0].copyWith(vatRegime: regime);
        await _pump(tester, workspace: workspace, size: Size(width, 1600));
        await _openNew(tester);
        for (final (key, label) in [('services-price', 'Price'), ('services-promo-price', 'Promotional price')]) {
          final field = find.descendant(of: _key(key, skipOffstage: false), matching: find.byType(TextField, skipOffstage: false));
          final decoration = tester.widget<TextField>(field).decoration!;
          expect(decoration.labelText, startsWith(label));
          expect(decoration.helperText, hint);
        }
        expect(tester.takeException(), isNull);
      });
    }
  }

  testWidgets('each problem is said under its field, and nothing is stored', (
    tester,
  ) async {
    final money = await _pump(tester);
    final before = money.services.length;
    await _openNew(tester);
    await tester.enterText(_key('services-price'), '12');
    await tester.enterText(_key('services-duration'), '3');
    await _tap(tester, _key('services-save'));
    expect(money.services, hasLength(before));
    expect(find.text('Please answer this.'), findsOneWidget, reason: 'name');
    expect(find.text('Between 5 and 1440 minutes.'), findsOneWidget);
  });

  testWidgets('what a service says about itself is saved with it, the public '
      'page only when switched on', (tester) async {
    final categories = InMemoryServiceCategories();
    await categories.save('ws-1', label: 'Sessions', requestId: 'r1');
    final money = await _pump(tester, categories: categories);
    await _openNew(tester);
    await tester.enterText(_key('services-name'), 'Coaching');
    await tester.enterText(_key('services-price'), '80');
    await tester.enterText(_key('services-description'), 'One hour, one goal.');
    await tester.enterText(_key('services-duration'), '50');
    await _tap(tester, _key('services-category'));
    await _tap(tester, find.text('Sessions').last);
    expect(
      tester.widget<AppSwitchRow>(_key('services-public')).value,
      isFalse,
      reason: 'nothing is public until the business says so',
    );
    await _tap(tester, _key('services-public'));
    await _tap(tester, _key('services-save'));
    final saved = money.services.singleWhere((s) => s.name == 'Coaching');
    expect(
      (
        saved.priceCents,
        saved.description,
        saved.durationMinutes,
        saved.category,
        saved.isPublic,
      ),
      (8000, 'One hour, one goal.', 50, 'Sessions', true),
    );
  });

  testWidgets('#2833 the terms a public price is compared by show once the service is public, and are saved with it', (
    tester,
  ) async {
    final money = await _pump(tester);
    await _openNew(tester);
    await tester.enterText(_key('services-name'), 'Day desk');
    await tester.enterText(_key('services-price'), '25');
    expect(_key('services-offer-terms'), findsNothing, reason: 'nothing to compare while it is not public');
    await _tap(tester, _key('services-public'));
    await _tap(tester, _key('services-offer-unit'));
    await _tap(tester, find.text('Day').last);
    await _tap(tester, _key('services-offer-resource'));
    await _tap(tester, find.text('A desk').last);
    await tester.enterText(_key('services-offer-party'), '1');
    await _tap(tester, _key('services-offer-eligibility'));
    await _tap(tester, find.text('Anyone').last);
    await tester.enterText(_key('services-offer-fees'), '0');
    await _tap(tester, _key('services-save'));
    final saved = money.services.singleWhere((s) => s.name == 'Day desk');
    expect(
      saved.offerTerms,
      const ServiceOfferTerms(
        unit: ServiceOfferUnit.day,
        resource: 'desk',
        partySize: 1,
        eligibility: 'anyone',
        feesCents: 0,
      ),
    );
  });

  testWidgets('#2833 a party of no one is said under its field, and nothing is stored', (tester) async {
    final money = await _pump(tester);
    final before = money.services.length;
    await _openNew(tester);
    await tester.enterText(_key('services-name'), 'Room');
    await tester.enterText(_key('services-price'), '40');
    await _tap(tester, _key('services-public'));
    await tester.enterText(_key('services-offer-party'), '0');
    await tester.pumpAndSettle();
    await _tap(tester, _key('services-save'));
    expect(money.services, hasLength(before));
    expect(find.text('Between 1 and 1000 people.'), findsOneWidget);
  });

  testWidgets('VAT rates that could not be read are said, with Try again, '
      'and nothing can be saved without them', (tester) async {
    var answering = false;
    await _pump(
      tester,
      extra: [
        vatRatesProvider.overrideWith((ref) async {
          if (!answering) throw StateError('the rates could not be read');
          return const [];
        }),
      ],
    );
    await _openNew(tester);
    expect(_key('services-vat-rates-failed'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(_key('services-save')).onPressed,
      isNull,
    );
    answering = true;
    await _tap(tester, find.text('Try again'));
    expect(_key('services-vat-rates-failed'), findsNothing);
    expect(
      tester.widget<FilledButton>(_key('services-save')).onPressed,
      isNotNull,
    );
  });

  testWidgets('the list groups by category, the uncategorised last, with '
      'durations, and fits a 320 px phone', (tester) async {
    final money = DemoMoney();
    money.services
      ..clear()
      ..addAll(const [
        ServiceItem(
          id: 'a',
          workspaceId: 'ws-1',
          name: 'Coffee',
          priceCents: 150,
          active: true,
        ),
        ServiceItem(
          id: 'b',
          workspaceId: 'ws-1',
          name: 'Session',
          priceCents: 8000,
          active: true,
          category: 'Sessions',
          durationMinutes: 50,
        ),
        ServiceItem(
          id: 'c',
          workspaceId: 'ws-1',
          name: 'Workshop',
          priceCents: 4000,
          active: true,
          category: 'Groups',
          durationMinutes: 120,
        ),
      ]);
    await _pump(tester, money: money, size: const Size(320, 1200));
    final groups = find.text('Groups');
    final sessions = find.text('Sessions');
    final other = find.text('Other services');
    expect(groups, findsOneWidget);
    expect(sessions, findsOneWidget);
    expect(other, findsOneWidget);
    expect(
      tester.getTopLeft(groups).dy,
      lessThan(tester.getTopLeft(sessions).dy),
    );
    expect(
      tester.getTopLeft(sessions).dy,
      lessThan(tester.getTopLeft(other).dy),
    );
    expect(find.textContaining('50 min'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a service already kept offers its sale unit (#4546)', (tester) async {
    final money = DemoMoney();
    money.services
      ..clear()
      ..add(const ServiceItem(id: 'a', workspaceId: 'ws-1', name: 'Coffee', priceCents: 150, active: true));
    await _pump(tester, money: money);
    await _tap(tester, find.text('Coffee'));
    expect(_key('services-sale-unit'), findsOneWidget);
  });

  testWidgets('a coffee gets its key at the till from the form, a business without a till is not asked', (tester) async {
    DemoMoney coffee() => DemoMoney()
      ..services.clear()
      ..services.add(const ServiceItem(id: 'a', workspaceId: 'ws-1', name: 'Coffee', priceCents: 150, active: true));
    await _pump(tester, money: coffee(), workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {'standaloneInvoicing': true, 'counterReceipts': false}));
    await _tap(tester, find.text('Coffee'));
    expect(_key('services-at-till'), findsNothing);
    await tester.pumpWidget(const SizedBox());

    final money = coffee();
    await _pump(tester, money: money, workspace: FakeWorkspaceRepository.withWorkspace(featureFlags: {'standaloneInvoicing': true, 'counterReceipts': true}));
    await _tap(tester, find.text('Coffee'));
    await _tap(tester, _key('services-at-till'));
    await _tap(tester, _key('services-save'));
    expect(money.services.single.atTill, isTrue);

    // a new one is made with its key
    await _openNew(tester);
    await tester.enterText(_key('services-name'), 'Dish of the day');
    await tester.enterText(_key('services-price'), '12.50');
    await _tap(tester, _key('services-at-till'));
    await _tap(tester, _key('services-save'));
    expect([for (final s in money.services) (s.name, s.atTill)], [('Coffee', true), ('Dish of the day', true)]);
  });

  test('the duration bounds are the domain\'s: 5 and 1440 minutes are '
      'accepted, 4 and 1441 are a duration problem', () {
    Set<ServiceProblem> of(int minutes) => serviceProblems(
      ServiceDraft(
        name: 'Session',
        priceCents: 0,
        details: ServiceDetails(durationMinutes: minutes),
      ),
    );
    expect(of(ServiceLimits.minMinutes), isEmpty);
    expect(of(ServiceLimits.maxMinutes), isEmpty);
    expect(of(ServiceLimits.minMinutes - 1), {ServiceProblem.duration});
    expect(of(ServiceLimits.maxMinutes + 1), {ServiceProblem.duration});
    expect(
      serviceProblems(const ServiceDraft(name: 'Session', priceCents: 0)),
      isEmpty,
      reason: 'no duration is a service that is not time-based',
    );
  });

  test("the Demo's practice has six services in two categories, its sessions "
      'with their durations', () {
    final money = DemoMoney();
    seedLeipzigMoney(money, DateTime(2026, 5, 13));
    final services = money.services;
    expect(services, hasLength(6));
    expect(services.map((s) => s.category).toSet(), hasLength(2));
    final timed = services.where((s) => s.durationMinutes != null);
    expect(timed, hasLength(4));
    expect(timed.every((s) => s.isPublic && s.description.isNotEmpty), isTrue);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A new invoice of a customer who has open rentals: opened for them it is a finished draft, and a customer chosen by hand
// has them offered.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/presentation/standalone/standalone_invoice_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/rental_charge_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

final _space = DemoSpaceKey.home.id;

/// The Demo's rental charges, counted, that fail while [fails].
class _Charges {
  _Charges(this._demo);

  final RentalChargeRepository _demo;
  bool fails = false;
  int reads = 0;

  /// The open rentals, as the Demo has them.
  Future<List<RentalToInvoice>> toInvoice(String workspaceId, {String? memberId}) async {
    reads++;
    if (fails) throw StateError('not read');
    return _demo.toInvoice(workspaceId, memberId: memberId);
  }
}

/// What one test works with: the customer, their two rentals of today and the one a month later, in this order.
typedef _Opened = ({ProviderContainer container, _Charges charges, String customer, List<RentalToInvoice> rentals});

/// Lets the page's reads and transitions finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// Taps [target] once it is on the screen, and waits.
Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pump();
  await tester.tap(target);
  await _settle(tester);
}

/// Opens a new invoice at the address [at] names; null: an empty one. [manages] is the person's right to manage billing.
Future<_Opened> _open(
  WidgetTester tester, {
  double width = 1440,
  bool manages = true,
  bool fails = false,
  String Function(String customer, List<RentalToInvoice> rentals)? at,
}) async {
  // tall enough for three lines, the preview and the buttons
  tester.view.physicalSize = Size(width, 4000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final f = DemoFixture.build();
  final charges = _Charges(demoRentalCharges(f, DemoSpaceKey.home));
  late ProviderContainer container;
  late String customer;
  late List<RentalToInvoice> rentals;
  await tester.runAsync(() async {
    container = ProviderContainer(overrides: [
      ...demoOverrides(f),
      dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
      rentalsToInvoiceProvider.overrideWith((_, workspaceId) => charges.toInvoice(workspaceId)),
      if (!manages)
        myPermissionsProvider.overrideWithValue({...WorkspacePermission.values}..remove(WorkspacePermission.manageBilling)),
    ])..listen(currentWorkspaceProvider, (_, _) {});
    await container.read(currentWorkspaceProvider.future);
    final customers = container.read(billingCustomerRepositoryProvider);
    await customers.create(
      _space,
      const BillingPartyDraft(company: 'Atelier Plume', street: '4 rue des Lilas', postalCode: '34000', city: 'Montpellier', countryCode: 'FR'),
      requestId: 'plume',
    );
    customer = (await customers.fetch(_space)).firstWhere((p) => p.draft.company == 'Atelier Plume').subjectId;
    final book = demoSpaceRentals(f, DemoSpaceKey.home);
    for (var i = 0; i < 20 && book.rentals.length < 4; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    // later today: a period that is over cannot be rented out
    final now = f.seededAt.toUtc();
    for (final from in [now.add(const Duration(hours: 1)), now.add(const Duration(hours: 2)), DateTime.utc(now.year + 1, 6, 2, 8)]) {
      await book.rent(_space, (
        requestId: 'rent-$from', customerId: customer, place: (kind: RentalPlaceKind.office, id: DemoSpace.studio),
        startsAt: from, endsAt: from.add(const Duration(hours: 1)), unit: PriceUnit.hour, units: null,
      ));
    }
    rentals = await charges.toInvoice(_space, memberId: customer);
    await container.read(workspaceMembersProvider.future);
    await container.read(memberNamesProvider.future);
  });
  addTearDown(container.dispose);
  charges
    ..reads = 0
    ..fails = fails;
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      routerConfig: GoRouter(
        initialLocation: at?.call(customer, rentals) ?? Routes.invoicingStandaloneNew,
        routes: [
          GoRoute(path: Routes.invoicingStandaloneNew, builder: (_, state) => StandaloneInvoiceScreen.at(state.uri)),
          GoRoute(path: '/invoices/:id', builder: (_, state) => Text(state.pathParameters['id']!, key: const ValueKey('the-invoice'))),
          GoRoute(path: '/invoicing/invoices/:id', builder: (_, state) => Text(state.pathParameters['id']!, key: const ValueKey('the-invoice'))),
        ],
      ),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    ),
  ));
  await _settle(tester);
  return (container: container, charges: charges, customer: customer, rentals: rentals);
}

/// Chooses the customer whose name holds [name] by hand.
Future<void> _choose(WidgetTester tester, String name) async {
  await _tap(tester, _key('standalone-customer'));
  await tester.enterText(_key('customer-pick-search'), name.toLowerCase());
  await _settle(tester);
  await tester.tap(find.textContaining(name).last);
  await _settle(tester);
}

/// How many rentals are on the draft.
int _rentalLines(WidgetTester tester) => find.byWidgetPredicate((w) => '${w.key}'.contains(RegExp(r'rental-line-\d+-text'))).evaluate().length;

/// Issues the invoice with one tap and answers its total.
Future<int> _issue(WidgetTester tester, _Opened o) async {
  await _tap(tester, _key('standalone-issue'));
  final id = tester.widget<Text>(_key('the-invoice')).data;
  final invoices = await tester.runAsync(() => o.container.read(invoicesProvider.future));
  return invoices!.firstWhere((i) => i.id == id).totalCents;
}

/// What [rentals] cost together.
int _sum(Iterable<RentalToInvoice> rentals) => rentals.fold(0, (sum, r) => sum + r.amountCents);

/// Whether the box that takes the rentals over is ticked.
bool? _ticked(WidgetTester tester) =>
    tester.widget<Checkbox>(find.descendant(of: _key('rentals-take-over'), matching: find.byType(Checkbox))).value;

void main() {
  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('opened for the rentals up to today, one tap issues them, at $width px', (tester) async {
      final o = await _open(tester, width: width, at: (customer, _) => Routes.invoicingRentalsOf(customer));
      expect(o.rentals, hasLength(3));
      // the one a month and more ahead stays for a later invoice, and no empty line is left
      expect(_rentalLines(tester), 2);
      expect(_key('standalone-line-2-description'), findsNothing);
      expect(_key('rentals-gone'), findsNothing);
      expect(tester.takeException(), isNull);
      expect(await _issue(tester, o), _sum(o.rentals.take(2)));
      final left = await tester.runAsync(() => o.charges.toInvoice(_space, memberId: o.customer));
      expect([for (final r in left!) r.chargeId], [o.rentals.last.chargeId]);
    });

    testWidgets('a customer chosen by hand has their rentals offered, ticked, at $width px', (tester) async {
      final o = await _open(tester, width: width);
      expect(o.charges.reads, 0);
      await _choose(tester, 'Atelier Plume');
      expect(find.textContaining('not invoiced yet (2 rentals): take over'), findsOneWidget);
      expect(_ticked(tester), isTrue);
      expect(_rentalLines(tester), 2);
      expect(tester.takeException(), isNull);
      await _tap(tester, _key('standalone-check'));
      expect(await _issue(tester, o), _sum(o.rentals.take(2)));
    });
  }

  testWidgets('opened for a named rental still to come, the invoice holds that one alone', (tester) async {
    final o = await _open(
      tester,
      at: (customer, rentals) => Routes.invoicingRentalsOf(customer, reservationIds: [rentals.last.reservationId]),
    );
    expect(_rentalLines(tester), 1);
    expect(await _issue(tester, o), o.rentals.last.amountCents);
  });

  testWidgets('a rental that is not open any more is said to be missing', (tester) async {
    await _open(
      tester,
      at: (customer, rentals) => Routes.invoicingRentalsOf(customer, reservationIds: [rentals.first.reservationId, 'nobody']),
    );
    expect(_rentalLines(tester), 1);
    expect(find.textContaining('One rental is missing here'), findsOneWidget);
  });

  testWidgets('with none open any more it says so and is an ordinary invoice of the customer', (tester) async {
    await _open(tester, at: (customer, _) => Routes.invoicingRentalsOf(customer, reservationIds: ['nobody']));
    expect(_key('rentals-gone'), findsOneWidget);
    expect(find.textContaining('Atelier Plume'), findsWidgets);
    expect(_key('standalone-line-0-description'), findsOneWidget);
  });

  testWidgets('an unknown customer is not chosen', (tester) async {
    await _open(tester, at: (_, _) => Routes.invoicingRentalsOf('nobody'));
    expect(find.textContaining('No rental is waiting'), findsOneWidget);
    expect(tester.widget<OutlinedButton>(_key('standalone-check')).onPressed, isNull);
  });

  testWidgets('rentals that cannot be read are read again on request', (tester) async {
    final o = await _open(tester, fails: true, at: (customer, _) => Routes.invoicingRentalsOf(customer));
    expect(_key('rentals-unread'), findsOneWidget);
    o.charges.fails = false;
    await _tap(tester, _key('rentals-unread-retry'));
    expect(_key('rentals-unread'), findsNothing);
    expect(_rentalLines(tester), 2);
    expect(await _issue(tester, o), _sum(o.rentals.take(2)));
  });

  testWidgets('unticked and ticked again, the rentals go and come, and a typed line stays', (tester) async {
    await _open(tester);
    await tester.enterText(_key('standalone-line-0-description'), 'Coffee');
    await _choose(tester, 'Atelier Plume');
    expect(_rentalLines(tester), 2);
    await _tap(tester, find.descendant(of: _key('rentals-take-over'), matching: find.byType(Checkbox)));
    expect(_ticked(tester), isFalse);
    expect(_rentalLines(tester), 0);
    expect(find.text('Coffee'), findsOneWidget);
    await _tap(tester, find.descendant(of: _key('rentals-take-over'), matching: find.byType(Checkbox)));
    expect(_ticked(tester), isTrue);
    expect(_rentalLines(tester), 2);
    expect(find.text('Coffee'), findsOneWidget);
    // one of the two taken off by hand: the box says some, and a tap brings it back
    await _tap(tester, _key('rental-line-1-remove'));
    expect(_ticked(tester), isNull);
    await _tap(tester, find.descendant(of: _key('rentals-take-over'), matching: find.byType(Checkbox)));
    expect(_rentalLines(tester), 2);
  });

  testWidgets('opened for a customer alone, the customer stands and their rentals are offered as after a choice', (
    tester,
  ) async {
    final o = await _open(tester, at: (customer, _) => Routes.forCustomer(Routes.invoicingStandaloneNew, customer));
    expect(find.descendant(of: _key('standalone-customer'), matching: find.text('Atelier Plume')), findsOneWidget);
    expect(_ticked(tester), isTrue);
    expect(_rentalLines(tester), 2);
    await _tap(tester, _key('standalone-check'));
    expect(await _issue(tester, o), _sum(o.rentals.take(2)));
  });

  testWidgets('opened for a customer by who does not manage billing, the invoice is an ordinary one of them', (
    tester,
  ) async {
    final o = await _open(
      tester,
      manages: false,
      at: (customer, _) => Routes.forCustomer(Routes.invoicingStandaloneNew, customer),
    );
    expect(find.descendant(of: _key('standalone-customer'), matching: find.text('Atelier Plume')), findsOneWidget);
    expect(_key('rentals-take-over'), findsNothing);
    expect(o.charges.reads, 0);
  });

  testWidgets('whoever does not manage billing is offered nothing, and nothing is read', (tester) async {
    final o = await _open(tester, manages: false, at: (customer, _) => Routes.invoicingRentalsOf(customer));
    await _choose(tester, 'Atelier Plume');
    expect(_key('rentals-take-over'), findsNothing);
    expect(_key('rentals-gone'), findsNothing);
    expect(_rentalLines(tester), 0);
    expect(o.charges.reads, 0);
  });
}

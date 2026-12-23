// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A customer's rentals that no invoice has taken stand under To do of the invoicing page and on the customer's page: one
// entry per customer with the rentals up to today, whose button opens their invoice.
import 'package:deskilo/features/money/domain/price_units.dart';
import 'package:deskilo/features/money/domain/rental_charges.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_home_screen.dart';
import 'package:deskilo/features/money/presentation/invoicing/invoicing_live_pages.dart';
import 'package:deskilo/features/money/providers/invoicing_overview_providers.dart';
import 'package:deskilo/features/money/providers/rental_charge_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

Finder _key(String k) => find.byKey(ValueKey(k));

/// A rental of [customer] that starts [days] from today and costs [cents].
RentalToInvoice _rental(String id, String customer, {int days = 0, int cents = 6000, double vat = 20}) => RentalToInvoice(
  chargeId: 'charge-$id',
  reservationId: 'r-$id',
  memberId: customer == 'Atelier Plume' ? 'c-1' : 'c-2',
  customer: customer,
  place: 'Bureau 1',
  startsAt: kTestNow.add(Duration(days: days)),
  endsAt: kTestNow.add(Duration(days: days, hours: 2)),
  unit: PriceUnit.hour,
  units: 2,
  unitFeeCents: cents ~/ 2,
  amountCents: cents,
  vatPercent: vat,
  currency: 'EUR',
);

/// The open rentals of the business: counts how often they are read, and fails while [down].
class _Charges implements RentalChargeRepository {
  _Charges(this.open);

  List<RentalToInvoice> open;
  bool down = false;
  int reads = 0;

  @override
  Future<List<RentalToInvoice>> toInvoice(String workspaceId, {String? memberId}) async {
    reads++;
    if (down) throw StateError('no answer');
    return open;
  }

  @override
  Future<List<RentalOnInvoice>> onInvoice(String workspaceId, {List<String>? reservationIds}) async => const [];
}

const _mayInvoice = {
  WorkspacePermission.manageBilling,
  WorkspacePermission.issueInvoices,
  WorkspacePermission.viewFinances,
};

/// Opens [path], the invoicing page or the page of the customer c-1, at [width]; the address of an invoice opened from it is
/// shown as text.
Future<void> _pump(
  WidgetTester tester,
  _Charges charges, {
  double width = 1440,
  String path = '/invoices',
  Set<WorkspacePermission> rights = _mayInvoice,
  Set<WorkspaceFeature> off = const {},
}) async {
  final router = GoRouter(
    initialLocation: path,
    routes: [
      GoRoute(
        path: '/invoices',
        builder: (_, _) => const InvoicingHomeScreen(more: [], isEu: true, showMemberNames: true),
      ),
      GoRoute(
        path: '/customer',
        builder: (_, _) => LiveCustomerPage(customerId: 'c-1', onOpenInvoice: (_) {}, onAction: (_) {}),
      ),
      GoRoute(path: '/invoicing/standalone/new', builder: (_, state) => Scaffold(body: Text('${state.uri}'))),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: Size(width, 1200),
    overrides: [
      ...standardTestOverrides(
        money: DemoMoney(),
        auth: FakeAuthRepository.signedIn(),
        workspace: FakeWorkspaceRepository.withWorkspace(),
      ),
      enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet().difference(off)),
      myPermissionsProvider.overrideWithValue(rights),
      rentalChargeRepositoryProvider.overrideWithValue(charges),
      // no month to invoice: what To do holds is the rentals alone
      invoicingOverviewProvider.overrideWith(
        (ref) async => (period: '2026-03', toInvoice: const <ToInvoiceEntry>[], open: const <OpenInvoiceEntry>[], unchecked: const <String>{}),
      ),
    ],
  );
  await tester.pumpAndSettle();
}

/// Opens the list of To do, which a phone and a tablet keep under its cell.
Future<void> _openToDo(WidgetTester tester) async {
  final cell = _key('invoicing-summary-review');
  if (cell.evaluate().isEmpty) return;
  await tester.tap(cell);
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the customer with open rentals is in To do, at ${width.round()} px', (tester) async {
      final charges = _Charges([
        _rental('1', 'Atelier Plume', days: -7, cents: 4800),
        _rental('2', 'Atelier Plume', cents: 7200),
        _rental('3', 'Atelier Plume', days: 7),
        _rental('4', 'Studio Nord', days: 1),
      ]);
      await _pump(tester, charges, width: width);
      expect(_key('invoicing-empty'), findsNothing);
      if (width < 1440) expect(find.text(_en.invoicingSummaryToReview(1)), findsOneWidget);
      await _openToDo(tester);

      final entry = _key('customer-rentals-c-1');
      Finder within(String text) => find.descendant(of: entry, matching: find.text(text));
      expect(within('Atelier Plume'), findsOneWidget);
      expect(within('2 rentals · €120.00 incl. VAT'), findsOneWidget);
      final button = tester.getRect(_key('customer-rentals-invoice-c-1'));
      final name = tester.getRect(within('Atelier Plume'));
      // the card has its button below the words, the row beside them
      expect(button.top >= name.bottom, width == 390);
      // every rental of the other customer is still to come
      expect(_key('customer-rentals-c-2'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(_key('customer-rentals-invoice-c-1'));
      await tester.pumpAndSettle();
      expect(find.text('/invoicing/standalone/new?customer=c-1&rental=due'), findsOneWidget);
    });
  }

  testWidgets('large text on a phone keeps the entry whole', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await _pump(tester, _Charges([_rental('1', 'Atelier Plume')]), width: 390);
    await _openToDo(tester);
    expect(_key('customer-rentals-c-1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('two customers are two entries, and without VAT the amount stands alone', (tester) async {
    await _pump(tester, _Charges([_rental('1', 'Studio Nord', vat: 0), _rental('2', 'Atelier Plume')]));
    expect(find.descendant(of: _key('customer-rentals-c-2'), matching: find.text('1 rental · €60.00')), findsOneWidget);
    expect(find.descendant(of: _key('customer-rentals-c-1'), matching: find.text('1 rental · €60.00 incl. VAT')), findsOneWidget);
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('a failed read is said with Try again, never as nothing to do, at ${width.round()} px', (tester) async {
      final charges = _Charges([_rental('1', 'Atelier Plume')])..down = true;
      await _pump(tester, charges, width: width);
      expect(_key('invoicing-failed-rentals'), findsOneWidget);
      expect(find.text(_en.invoicingCaughtUp), findsNothing);
      expect(find.text(_en.invoicingSummaryToReview(0)), findsNothing);
      if (width == 390) expect(find.text(_en.invoicingSummaryUnread), findsOneWidget);
      expect(_key('invoicing-empty'), findsNothing);
      charges.down = false;
      await tester.tap(_key('invoicing-retry-rentals'));
      await tester.pumpAndSettle();
      expect(_key('invoicing-failed-rentals'), findsNothing);
      await _openToDo(tester);
      expect(_key('customer-rentals-c-1'), findsOneWidget);
    });
  }

  for (final (what, rights, off) in [
    ('the billing right', _mayInvoice.difference({WorkspacePermission.manageBilling}), <WorkspaceFeature>{}),
    ('the right to issue invoices', _mayInvoice.difference({WorkspacePermission.issueInvoices}), <WorkspaceFeature>{}),
    ('single invoices', _mayInvoice, {WorkspaceFeature.standaloneInvoicing}),
    ('renting out', _mayInvoice, {WorkspaceFeature.spaceRental}),
  ]) {
    testWidgets('without $what nothing is shown and nothing is read', (tester) async {
      final charges = _Charges([_rental('1', 'Atelier Plume')])..down = true;
      await _pump(tester, charges, rights: rights, off: off);
      expect(_key('customer-rentals-c-1'), findsNothing);
      expect(_key('invoicing-failed-rentals'), findsNothing);
      expect(charges.reads, 0);
    });
  }

  testWidgets("the customer's page has the same line and button", (tester) async {
    final charges = _Charges([
      _rental('1', 'Atelier Plume'),
      _rental('2', 'Atelier Plume', days: 7),
      _rental('3', 'Studio Nord'),
    ]);
    await _pump(tester, charges, path: '/customer', width: 768);
    expect(find.text('1 rental · €60.00 incl. VAT'), findsOneWidget);
    await tester.tap(_key('customer-rentals-invoice-c-1'));
    await tester.pumpAndSettle();
    expect(find.text('/invoicing/standalone/new?customer=c-1&rental=due'), findsOneWidget);
  });

  testWidgets("the customer's page says a failed read and reads again", (tester) async {
    final charges = _Charges([_rental('1', 'Atelier Plume')])..down = true;
    await _pump(tester, charges, path: '/customer', width: 390);
    expect(_key('invoicing-failed-rentals'), findsOneWidget);
    charges.down = false;
    await tester.tap(_key('invoicing-retry-rentals'));
    await tester.pumpAndSettle();
    expect(find.text('1 rental · €60.00 incl. VAT'), findsOneWidget);
  });
}

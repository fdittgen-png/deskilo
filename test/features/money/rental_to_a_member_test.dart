// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Renting a place out to a member of the business: the form of renting out offers everybody on record, customers and
// members alike, so nobody is entered a second time; with the customers for invoices off it offers the members alone.
import 'package:deskilo/app/space_rental/rentals_to_come.dart';
import 'package:deskilo/core/demo/data/space_rental_repository.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/money_providers.dart' show memberLabelsProvider;
import 'package:deskilo/features/money/providers/space_rental_providers.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/space_rent_out.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();
const _lumi = BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi'));
const _business = (id: 'ws-1', name: 'Atelier', timezone: 'UTC', currency: 'EUR', granularity: null, hours: WorkHours.defaults);
const _hall = (kind: RentalPlaceKind.office, id: 'hall');
const _member = 'm-lea';

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

/// Opens the form of renting out the hall for an evening, for a business with the customer Atelier Lumi and the member Lea
/// Winter. [customers] is whether customers for invoices are on.
Future<FakeSpaceRentalRepository> _open(
  WidgetTester tester, {
  bool customers = true,
  Size size = const Size(1440, 1000),
  Locale locale = const Locale('en'),
  double scale = 1,
}) async {
  final rentals = FakeSpaceRentalRepository();
  await rentals.setLines('ws-1', _hall, [
    const PriceRuleLine(place: _hall, unit: PriceUnit.hour, priceMinor: 3000),
  ]);
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final parties = [if (customers) _lumi];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(),
        spaceRentalRepositoryProvider.overrideWithValue(rentals),
        billingCustomersReadableProvider.overrideWithValue(customers),
        billingCustomersProvider.overrideWith((ref, _) async => parties),
        billingCustomersWithOneTimeProvider.overrideWith((ref, _) async => parties),
        memberLabelsProvider.overrideWithValue(const {_member: 'Lea Winter'}),
        enabledFeaturesSyncProvider.overrideWithValue({
          WorkspaceFeature.spaceRental,
          if (customers) WorkspaceFeature.billingCustomers,
        }),
        myPermissionsProvider.overrideWithValue(const {
          WorkspacePermission.manageBilling,
          WorkspacePermission.manageBillingCustomers,
        }),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: locale,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => FilledButton(
              key: const ValueKey('open'),
              onPressed: () => RentOutTask(
                business: _business,
                place: _hall,
                title: 'Hall',
                startsAt: DateTime.utc(2026, 12, 12, 18),
                endsAt: DateTime.utc(2026, 12, 12, 22),
              ).open(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ),
  );
  await _frames(tester);
  await tester.tap(_key('open'));
  await _frames(tester);
  return rentals;
}

/// Opens the list of the customer field.
Future<void> _openField(WidgetTester tester) async {
  await tester.ensureVisible(_key('space-rent-out-customer'));
  await tester.tap(_key('space-rent-out-customer'));
  await _frames(tester);
}

void main() {
  testWidgets('the rentals to come name a member who has no billing record', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ...standardTestOverrides(),
          billingCustomersProvider.overrideWith((ref, _) async => const [_lumi]),
          memberLabelsProvider.overrideWithValue(const {_member: 'Lea Winter'}),
          enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.spaceRental}),
          myPermissionsProvider.overrideWithValue(const {WorkspacePermission.manageBilling}),
          cancelledRentalsOnInvoiceProvider.overrideWith((ref, _) async => const []),
          rentalsToComeProvider.overrideWith(
            (ref, _) async => [
              for (final (id, who) in [('r-1', _member), ('r-2', 'c-1')])
                Reservation(
                  id: id,
                  workspaceId: 'ws-1',
                  officeId: _hall.id,
                  memberId: who,
                  startsAt: DateTime.utc(2026, 12, 12, 18),
                  endsAt: DateTime.utc(2026, 12, 12, 22),
                  status: ReservationStatus.reserved,
                  rented: true,
                ),
            ],
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: SingleChildScrollView(child: RentalsToCome(workspaceId: 'ws-1'))),
        ),
      ),
    );
    await _frames(tester);
    expect(find.textContaining('Lea Winter'), findsOneWidget);
    expect(find.textContaining('Atelier Lumi'), findsOneWidget, reason: 'a billing customer beside them');
  });

  testWidgets('a member rents the hall without a second record', (tester) async {
    final rentals = await _open(tester);
    await _openField(tester);
    expect(_key('customer-pick-c-1'), findsOneWidget, reason: 'the customers stay on offer');
    await tester.tap(_key('customer-pick-$_member'));
    await _frames(tester);
    expect(find.descendant(of: _key('space-rent-out-customer'), matching: find.text('Lea Winter')), findsOneWidget);
    await tester.tap(_key('space-rent-out-confirm'));
    await _frames(tester);
    expect(rentals.rentals.single.customerId, _member, reason: 'the record the member already has');
    expect(find.text(_en.spaceRentalDone('Lea Winter')), findsOneWidget, reason: 'and the notice names them');
  });

  testWidgets('nobody chosen is said at the field, and nothing is rented', (tester) async {
    final rentals = await _open(tester);
    await tester.tap(_key('space-rent-out-confirm'));
    await _frames(tester);
    expect(find.descendant(of: _key('space-rent-out-customer'), matching: find.text(_en.quoteChooseCustomer)), findsOneWidget);
    expect(rentals.rentals, isEmpty);
  });

  testWidgets('with customers for invoices off, the members are offered and no new customer', (tester) async {
    final rentals = await _open(tester, customers: false);
    await _openField(tester);
    expect(_key('customer-pick-c-1'), findsNothing);
    expect(_key('customer-pick-new'), findsNothing);
    await tester.tap(_key('customer-pick-$_member'));
    await _frames(tester);
    await tester.tap(_key('space-rent-out-confirm'));
    await _frames(tester);
    expect(rentals.rentals.single.customerId, _member);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the form holds in German at $width with larger text', (tester) async {
      await _open(tester, size: Size(width, 900), locale: const Locale('de'), scale: 1.3);
      await _openField(tester);
      await tester.tap(_key('customer-pick-$_member'));
      await _frames(tester);
      expect(find.text('Lea Winter'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }
}

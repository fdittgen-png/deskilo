// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Rent out and invoice, the second button of the form that rents a place out: it rents as the first one does, and then opens
// the customer's invoice with what was rented.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/space_rental_repository.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/space_rental_providers.dart';
import 'package:deskilo/features/reservations/presentation/widgets/space_rent_out.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _business = (id: 'ws-1', name: 'Atelier', timezone: 'UTC', currency: 'EUR', granularity: null, hours: WorkHours.defaults);
const _parking = (kind: RentalPlaceKind.office, id: 'o-parking');
const _lumi = BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi'));

/// Two hours on Wednesday 23 December 2026.
final _start = DateTime.utc(2026, 12, 23, 9);

Finder _key(String k) => find.byKey(ValueKey(k));

/// Lets the frames of an opening or closing form pass; the notice it leaves would keep a settle waiting.
Future<void> _frames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

/// Taps [key] once it is in view.
Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(_key(key));
  await tester.tap(_key(key));
  await _frames(tester);
}

/// Opens the form for the parking place over [rentals] and chooses the customer. With [fromSheet] it is opened from a sheet
/// that stands over the page, as the sheet of a place does.
Future<void> _open(
  WidgetTester tester,
  FakeRentalSeriesRepository rentals, {
  double width = 1440,
  bool fromSheet = false,
  Set<WorkspacePermission> rights = const {WorkspacePermission.manageBilling, WorkspacePermission.issueInvoices},
  Set<WorkspaceFeature> features = const {
    WorkspaceFeature.moneyTab,
    WorkspaceFeature.placeBooking,
    WorkspaceFeature.spaceRental,
    WorkspaceFeature.billingCustomers,
    WorkspaceFeature.standaloneInvoicing,
  },
}) async {
  await rentals.setLines('ws-1', _parking, [
    const PriceRuleLine(place: _parking, unit: PriceUnit.hour, priceMinor: 2400),
  ]);
  Widget rentOut() => Builder(
    builder: (context) => FilledButton(
      key: const ValueKey('open'),
      onPressed: () => RentOutTask(
        business: _business,
        place: _parking,
        title: 'Parking',
        startsAt: _start,
        endsAt: _start.add(const Duration(hours: 2)),
      ).open(context),
      child: const Text('open'),
    ),
  );
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: !fromSheet
              ? rentOut()
              : Builder(
                  builder: (context) => TextButton(
                    key: const ValueKey('sheet'),
                    onPressed: () => showModalBottomSheet<void>(context: context, builder: (_) => rentOut()),
                    child: const Text('sheet'),
                  ),
                ),
        ),
      ),
      GoRoute(path: '/invoicing/standalone/new', builder: (_, state) => Scaffold(body: Text('${state.uri}'))),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: Size(width, 1000),
    overrides: [
      ...standardTestOverrides(),
      spaceRentalRepositoryProvider.overrideWithValue(rentals),
      billingCustomersProvider.overrideWith((ref, _) async => const [_lumi]),
      billingCustomersWithOneTimeProvider.overrideWith((ref, _) async => const [_lumi]),
      billingCustomersReadableProvider.overrideWithValue(true),
      enabledFeaturesSyncProvider.overrideWithValue(features),
      myPermissionsProvider.overrideWithValue(rights),
    ],
  );
  await _frames(tester);
  if (fromSheet) await _tap(tester, 'sheet');
  await _tap(tester, 'open');
  await _tap(tester, 'space-rent-out-customer');
  await tester.tap(find.text('Atelier Lumi').last);
  await _frames(tester);
}

/// The address of the invoice that was opened; null while none was.
String? _opened(WidgetTester tester) => switch (find.textContaining('/invoicing/standalone/new').evaluate()) {
  final found when found.isEmpty => null,
  final found => (found.single.widget as Text).data,
};

void main() {
  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('Rent out and invoice opens the invoice with the new rental, at ${width.round()} px', (tester) async {
      final rentals = FakeRentalSeriesRepository();
      await _open(tester, rentals, width: width);
      expect(find.text(_en.rentOutAndInvoice), findsOneWidget);
      expect(tester.takeException(), isNull);
      await _tap(tester, 'space-rent-out-invoice');
      expect(rentals.rentals, hasLength(1));
      expect(_opened(tester), startsWith('/invoicing/standalone/new?customer=c-1&rental='));
      expect(_opened(tester), isNot(contains('rental=due')));
      expect(find.byType(RentOutTask), findsNothing);
    });
  }

  testWidgets('opened from the sheet of a place, the sheet closes too', (tester) async {
    await _open(tester, FakeRentalSeriesRepository(), fromSheet: true);
    await _tap(tester, 'space-rent-out-invoice');
    expect(_opened(tester), isNotNull);
    expect(_key('open'), findsNothing);
  });

  testWidgets('Rent out alone opens no invoice', (tester) async {
    final rentals = FakeRentalSeriesRepository();
    await _open(tester, rentals);
    await _tap(tester, 'space-rent-out-confirm');
    expect(rentals.rentals, hasLength(1));
    expect(_opened(tester), isNull);
  });

  testWidgets('a refused rental says why and opens nothing', (tester) async {
    final rentals = FakeRentalSeriesRepository(
      refuse: (_, _, _) => throw const PostgrestException(
        message: 'that room is not rented',
        code: DkCode.dkk48,
        details: '{"reason": "not_leased"}',
      ),
    );
    await _open(tester, rentals);
    await _tap(tester, 'space-rent-out-invoice');
    expect(_key('form-sheet-error'), findsOneWidget);
    expect(find.byType(RentOutTask), findsOneWidget);
    expect(_opened(tester), isNull);
  });

  testWidgets('what is missing is said under its field, as with Rent out', (tester) async {
    final rentals = FakeRentalSeriesRepository();
    await _open(tester, rentals);
    await _tap(tester, 'space-rent-out-repeat');
    await tester.tap(find.text(_en.repeatWeekly).last);
    await _frames(tester);
    await _tap(tester, 'space-rent-out-invoice');
    expect(find.text(_en.dateFieldRequired), findsOneWidget);
    expect(rentals.rentals, isEmpty);
    expect(_opened(tester), isNull);
  });

  testWidgets('of a repeated rental the invoice takes the dates of the first month', (tester) async {
    final rentals = FakeRentalSeriesRepository();
    await _open(tester, rentals);
    await _tap(tester, 'space-rent-out-repeat');
    await tester.tap(find.text(_en.repeatWeekly).last);
    await _frames(tester);
    await tester.ensureVisible(_key('space-rent-out-repeat-until'));
    await tester.enterText(_key('space-rent-out-repeat-until'), '01/13/2027');
    await _frames(tester);
    await _tap(tester, 'space-rent-out-invoice');
    // 23 and 30 December, 6 and 13 January
    expect(rentals.rentals, hasLength(4));
    expect(Uri.parse(_opened(tester)!).queryParametersAll['rental'], hasLength(2));
  });

  test("the first month is counted on the business's calendar", () {
    final dates = [
      (reservationId: 'january', startsAt: DateTime.utc(2026, 12, 31, 23, 30)),
      (reservationId: 'december', startsAt: DateTime.utc(2026, 12, 24, 23, 30)),
    ];
    expect(reservationsOfFirstMonth(dates, tz.getLocation('Europe/Berlin')), ['december']);
    expect(reservationsOfFirstMonth(dates, tz.UTC), ['december', 'january']);
    expect(reservationsOfFirstMonth(const [], tz.UTC), isEmpty);
  });

  for (final (what, rights, features) in [
    ('the right to issue invoices', {WorkspacePermission.manageBilling}, null),
    (
      'single invoices',
      {WorkspacePermission.manageBilling, WorkspacePermission.issueInvoices},
      {WorkspaceFeature.moneyTab, WorkspaceFeature.placeBooking, WorkspaceFeature.spaceRental, WorkspaceFeature.billingCustomers},
    ),
  ]) {
    testWidgets('without $what there is only Rent out', (tester) async {
      final rentals = FakeRentalSeriesRepository();
      await (features == null
          ? _open(tester, rentals, rights: rights)
          : _open(tester, rentals, rights: rights, features: features));
      expect(_key('space-rent-out-confirm'), findsOneWidget);
      expect(_key('space-rent-out-invoice'), findsNothing);
    });
  }
}

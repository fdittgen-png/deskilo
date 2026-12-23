// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The list of rentals keeps a cancelled one while its customer is still billed for it, and says when that cannot be read.
import 'package:deskilo/app/space_rental/rentals_to_come.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/rental_charges.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/rental_charge_providers.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/fake_reservation_repository.dart';
import '../../helpers/mock_providers.dart';

final _en = AppLocalizationsEn();
Finder _key(String key) => find.byKey(ValueKey(key));

/// The rentals on an invoice as the test sets them; [failing] refuses the read.
class _Charges implements RentalChargeRepository {
  _Charges(this.rentals);

  List<RentalOnInvoice> rentals;
  bool failing = false;

  @override
  Future<List<RentalOnInvoice>> onInvoice(String workspaceId, {List<String>? reservationIds}) async =>
      failing ? throw StateError('not read') : rentals;

  @override
  Future<List<RentalToInvoice>> toInvoice(String workspaceId, {String? memberId}) async => const [];
}

/// The rental [id] of the day [day] of May, on the invoice F-[id].
RentalOnInvoice _on(String id, int day, {bool cancelled = true, bool credited = false}) => RentalOnInvoice(
  chargeId: 'charge-$id',
  reservationId: id,
  memberId: 'c-1',
  place: 'Bureau 1',
  startsAt: DateTime.utc(2026, 5, day, 8),
  endsAt: DateTime.utc(2026, 5, day, 10),
  amountCents: 4800,
  cancelled: cancelled,
  invoiceId: 'invoice-$id',
  invoiceNumber: 'F-$id',
  lineId: 'line-$id',
  credited: credited,
);

/// The booking of the rental [id] on the day [day] of May.
Reservation _booking(String id, int day, {ReservationStatus status = ReservationStatus.reserved}) => Reservation(
  id: id,
  workspaceId: 'ws-1',
  officeId: 'o-1',
  memberId: 'c-1',
  startsAt: DateTime.utc(2026, 5, day, 8),
  endsAt: DateTime.utc(2026, 5, day, 10),
  status: status,
  rented: true,
);

/// Shows the list on 13 May 2026 over [charges]; an invoice opens as a page that says its address.
Future<void> _pump(WidgetTester tester, _Charges charges, {double width = 1440, bool mayOpen = true}) async {
  tester.view.physicalSize = Size(width, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final bookings = FakeReservationRepository();
  bookings.reservations.addAll([
    _booking('active', 20),
    _booking('soon', 22, status: ReservationStatus.cancelled),
    _booking('past', 5, status: ReservationStatus.cancelled),
  ]);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => const Scaffold(body: SingleChildScrollView(child: RentalsToCome(workspaceId: 'ws-1'))),
      ),
      GoRoute(path: Routes.invoice(':id'), builder: (_, state) => Scaffold(body: Text(state.uri.path))),
    ],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(reservations: bookings, clock: FixedClock(DateTime.utc(2026, 5, 13, 8))),
        rentalChargeRepositoryProvider.overrideWithValue(charges),
        mayOpenCustomerInvoiceProvider.overrideWithValue(mayOpen),
        billingCustomerRepositoryProvider.overrideWithValue(
          FakeBillingCustomerRepository()
            ..seed('ws-1', const BillingParty(subjectId: 'c-1', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi'))),
        ),
      ],
      child: MaterialApp.router(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('en'),
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final width in [390.0, 1440.0]) {
    group('at ${width.toInt()} px', () {
      testWidgets('a cancelled rental on an invoice stays, a past one too, until it is credited', (tester) async {
        final charges = _Charges([_on('active', 20, cancelled: false), _on('soon', 22), _on('past', 5)]);
        await _pump(tester, charges, width: width);
        expect(find.textContaining('Cancelled, on invoice F-soon'), findsOneWidget);
        expect(find.textContaining('Cancelled, on invoice F-past'), findsOneWidget);
        expect(find.textContaining('F-active'), findsNothing, reason: 'a rental that takes place needs no word');
        final tops = [for (final id in ['past', 'active', 'soon']) tester.getTopLeft(_key('rental-to-come-$id')).dy];
        expect(tops, [...tops]..sort(), reason: 'the earliest first');
        expect(tester.takeException(), isNull);
      });

      testWidgets('a credited one is gone', (tester) async {
        await _pump(tester, _Charges([_on('soon', 22, credited: true)]), width: width);
        expect(_key('rental-to-come-active'), findsOneWidget);
        expect(_key('rental-to-come-soon'), findsNothing);
      });

      testWidgets('a failed read of them says so and leaves the rentals to come', (tester) async {
        final charges = _Charges([_on('past', 5)])..failing = true;
        await _pump(tester, charges, width: width);
        expect(_key('rental-to-come-active'), findsOneWidget);
        expect(find.text(_en.rentalsCancelledUnread), findsOneWidget);
        charges.failing = false;
        await tester.tap(_key('rentals-cancelled-retry'));
        await tester.pumpAndSettle();
        expect(find.text(_en.rentalsCancelledUnread), findsNothing);
        expect(_key('rental-to-come-past'), findsOneWidget);
      });
    });
  }

  testWidgets('it opens its invoice, and is gone on the way back once credited', (tester) async {
    final charges = _Charges([_on('past', 5)]);
    await _pump(tester, charges, width: 390);
    await tester.tap(_key('rental-to-come-past'));
    await tester.pumpAndSettle();
    expect(find.text(Routes.invoice('invoice-past')), findsOneWidget);
    charges.rentals = [_on('past', 5, credited: true)];
    tester.state<NavigatorState>(find.byType(Navigator).last).pop();
    await tester.pumpAndSettle();
    expect(_key('rental-to-come-past'), findsNothing);
  });

  testWidgets('whoever may not open the invoice gets the booking', (tester) async {
    await _pump(tester, _Charges([_on('past', 5)]), width: 390, mayOpen: false);
    await tester.tap(_key('rental-to-come-past'));
    await tester.pumpAndSettle();
    expect(find.text(Routes.invoice('invoice-past')), findsNothing);
    expect(find.byType(BottomSheet), findsOneWidget);
  });
}

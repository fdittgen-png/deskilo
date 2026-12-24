// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A booking whose rental is on an invoice keeps its time and place: the person reads which invoice it is and can open it,
// in the booking's sheet and on the calendar.
import 'package:deskilo/app/calendar/booking_moves.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/core/ui/board/board_zones.dart';
import 'package:deskilo/features/money/domain/rental_invoiced_refusal_from_json.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/rental_charge_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/reservations/application/rental_invoiced_move.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/widgets/rental_invoiced_dialog.dart';
import 'package:deskilo/features/reservations/presentation/widgets/reservation_detail_actions.dart';
import 'package:deskilo/features/reservations/presentation/widgets/reservation_detail_sheet.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../helpers/mock_providers.dart';

const _customer = 'demo-customer-lumi';
final _space = DemoSpaceKey.home.id;

Finder _key(String k) => find.byKey(ValueKey(k));

/// Lets the page's reads and transitions finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Rents the studio on 2 June of next year, puts the rental on an invoice and answers the booking.
Future<Reservation> _invoicedRental(DemoFixture f, ProviderContainer container) async {
  final rentals = demoSpaceRentals(f, DemoSpaceKey.home);
  // the Demo's own prices and rentals are laid down in the background
  for (var i = 0; i < 20 && rentals.rentals.length < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  final day = DateTime.utc(f.seededAt.year + 1, 6, 2);
  final rented = await rentals.rent(_space, (
    requestId: 'move', customerId: _customer, place: (kind: RentalPlaceKind.office, id: DemoSpace.studio),
    startsAt: day.add(const Duration(hours: 8)), endsAt: day.add(const Duration(hours: 10)), unit: PriceUnit.hour, units: null,
  ));
  final charge = (await demoRentalCharges(f, DemoSpaceKey.home).toInvoice(_space))
      .firstWhere((c) => c.reservationId == rented.reservationId);
  final commands = container.read(standaloneInvoiceCommandsProvider);
  final saved = await commands.saveDraft(
    workspaceId: _space,
    draft: StandaloneDraft(
      subjectMemberId: _customer, serviceDate: day, dueOn: day,
      lines: [
        StandaloneLine(
          description: '', quantity: '', unitCode: '', unitLabel: '', unitPrice: '', reservationChargeId: charge.chargeId,
        ),
      ],
    ),
  );
  await commands.issue(workspaceId: _space, draftId: saved.draftId, revision: saved.revision, requestId: 'move-1');
  return (await f.spaceReservations.at(DemoSpaceKey.home).fetchById(rented.reservationId))!;
}

/// Shows a sheet over a page, whose button stays longer in an invoiced rental, or carries it to the next day as a hand does
/// on the calendar ([carried]); [mayOpen] is the right to open the invoice.
Future<void> _open(WidgetTester tester, {required double width, bool? mayOpen, bool carried = false}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final f = DemoFixture.build();
  late ProviderContainer container;
  late Reservation booking;
  await tester.runAsync(() async {
    container = ProviderContainer(overrides: [
      ...demoOverrides(f),
      dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
      if (mayOpen != null) mayOpenCustomerInvoiceProvider.overrideWithValue(mayOpen),
    ])..listen(workspaceContextProvider, (_, _) {});
    // a change is sent only under a context that is read
    await container.read(workspaceContextProvider.future);
    booking = await _invoicedRental(f, container);
    // the person's rights, which the app's frame has read long before a booking is opened
    await container.read(workspaceMembersProvider.future);
    await container.read(memberNamesProvider.future);
  });
  addTearDown(container.dispose);
  final sheet = Consumer(
    builder: (context, ref, _) => TextButton(
      key: const ValueKey('stay-longer'),
      onPressed: () => carried
          ? _carry(context, ref, booking)
          : ReservationDetailActions(
              booking,
              readGranularity: () => BookingGranularity.halfDay,
              seriesAllowed: () => false,
              refresh: () {},
              bound: captureBoundReservation(ref),
            ).extendEnd(context, ref),
      child: const Text('stay longer'),
    ),
  );
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: MaterialApp.router(
      routerConfig: GoRouter(routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: TextButton(
              key: const ValueKey('open-sheet'),
              onPressed: () => showModalBottomSheet<void>(context: context, builder: (_) => sheet),
              child: const Text('open'),
            ),
          ),
        ),
        GoRoute(path: '/invoices/:id', builder: (_, _) => const Text('the invoice', key: ValueKey('the-invoice'))),
      ]),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    ),
  ));
  await tester.tap(_key('open-sheet'));
  await _settle(tester);
  await tester.tap(_key('stay-longer'));
  await _settle(tester);
  if (!carried) return;
  // it is somebody else's, so the calendar asks first
  await tester.tap(_key('board-move-go'));
  await _settle(tester);
}

Future<ChangeResult<Reservation>> _carry(BuildContext context, WidgetRef ref, Reservation booking) {
  const day = Duration(days: 1);
  final item = BoardItem(
    id: booking.id,
    title: 'Studio',
    placement: Placement(start: booking.startsAt, end: booking.endsAt),
    data: booking,
  );
  final next = Placement(start: booking.startsAt.add(day), end: booking.endsAt.add(day));
  final zone = BusinessZone(ref.read(workspaceContextProvider).requireValue!.calendar);
  return moveBooking(context, ref, BoardChange.of(item, next), booking, zone: zone);
}

void main() {
  for (final width in const [390.0, 1440.0]) {
    testWidgets('the refused move names the invoice and leads there at $width px', (tester) async {
      await _open(tester, width: width);
      expect(
        tester.widget<Text>(_key('rental-invoiced-text')).data,
        matches(RegExp(r'^.+ of 2 Jun \d{4} is on invoice .+\.$')),
      );
      expect(tester.takeException(), isNull);
      await tester.tap(_key('rental-invoiced-open'));
      await _settle(tester);
      expect(_key('the-invoice'), findsOneWidget);
      expect(_key('stay-longer'), findsNothing);
    });
  }

  testWidgets('carried on the calendar it is said the same way, and the rental stays', (tester) async {
    await _open(tester, width: 1440, carried: true);
    expect(
      tester.widget<Text>(_key('rental-invoiced-text')).data,
      matches(RegExp(r'^.+ of 2 Jun \d{4} is on invoice .+\.$')),
    );
    await tester.tap(_key('rental-invoiced-open'));
    await _settle(tester);
    expect(_key('the-invoice'), findsOneWidget);
  });

  testWidgets('whoever may not open the invoice reads which it is, without a button', (tester) async {
    await _open(tester, width: 390, mayOpen: false);
    expect(find.byType(RentalInvoicedDialog), findsOneWidget);
    expect(_key('rental-invoiced-open'), findsNothing);
    await tester.tap(_key('rental-invoiced-close'));
    await _settle(tester);
    expect(_key('stay-longer'), findsOneWidget);
  });

  test('neither time nor place moves while the rental is on an invoice, and cancelling goes through', () async {
    final f = DemoFixture.build();
    final container = ProviderContainer(overrides: demoOverrides(f))..listen(currentWorkspaceProvider, (_, _) {});
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    final booking = await _invoicedRental(f, container);
    final bookings = f.spaceReservations.at(DemoSpaceKey.home);
    for (final move in [
      () => bookings.updateTimes(booking.id, startsAt: booking.startsAt, endsAt: booking.endsAt.add(const Duration(hours: 1))),
      () => bookings.movePlace(booking.id, seatId: DemoSpace.studioSeats.first),
    ]) {
      Object? refused;
      try {
        await move();
      } on Object catch (e) {
        refused = e;
      }
      expect(rentalInvoicedMoveOf(refused!)?.day.month, 6);
    }
    await bookings.cancel(booking.id);
    expect((await bookings.fetchById(booking.id))!.status, ReservationStatus.cancelled);
  });

  test('a detail that is broken, older or of another refusal is not read', () {
    const whole = '{"reason":"rental_invoiced","place":"Studio","day":"2027-06-01","number":"F-1","invoice_id":"i1"}';
    RentalInvoicedRefusal? read(String? details, {String code = DkCode.dki04}) =>
        rentalInvoicedRefusalOf(Refusal(code: code, details: details));
    expect(read(whole), (place: 'Studio', day: DateTime(2027, 6), number: 'F-1', invoiceId: 'i1'));
    expect(read(whole, code: DkCode.dki01), isNull);
    for (final other in [
      null, '', '{', '[]', '{"reason":"credited"}', whole.replaceFirst('2027-06-01', 'soon'),
      whole.replaceFirst('"F-1"', 'null'), whole.replaceFirst('Studio', ''),
    ]) {
      expect(read(other), isNull, reason: '$other');
    }
  });
}

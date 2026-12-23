// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Cancelling a booking whose rental is on an invoice: the person reads which invoice it is and that it stays as it is, and can
// cancel and go on to the credit note, which has that rental's line filled in and no other.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_rentals.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_space_seed.dart';
import 'package:deskilo/core/time/business_day_providers.dart';
import 'package:deskilo/features/calendar/presentation/screens/calendar_screen.dart';
import 'package:deskilo/features/money/domain/space_rental.dart';
import 'package:deskilo/features/money/domain/standalone_invoice.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/money/providers/rental_charge_providers.dart';
import 'package:deskilo/features/money/providers/standalone_invoice_providers.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/plan/presentation/widgets/admin_seat_actions.dart';
import 'package:deskilo/features/reservations/domain/reservation.dart';
import 'package:deskilo/features/reservations/presentation/seat_tap/my_seat_tap.dart';
import 'package:deskilo/features/reservations/presentation/seat_tap/seat_action_scope.dart';
import 'package:deskilo/features/reservations/presentation/widgets/invoiced_rental_cancel.dart';
import 'package:deskilo/features/reservations/presentation/widgets/reservation_detail_actions.dart';
import 'package:deskilo/features/reservations/presentation/widgets/reservation_detail_sheet.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:deskilo/features/workspace/domain/booking_granularity.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';

const _customer = 'demo-customer-lumi';
final _space = DemoSpaceKey.home.id;

/// What the test's page holds: one button, or the calendar.
typedef _Page = Widget Function(Reservation booking);

Finder _key(String k) => find.byKey(ValueKey(k));

/// Lets the page's reads and transitions finish.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 16; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// A server that does not say which rentals are on an invoice.
class _Unreadable implements RentalChargeRepository {
  @override
  Future<List<RentalOnInvoice>> onInvoice(String workspaceId, {String? reservationId}) async =>
      throw StateError('not for this person');

  @override
  Future<List<RentalToInvoice>> toInvoice(String workspaceId, {String? memberId}) async => const [];
}

/// Rents the studio for two hours on [day]; when [billed], an invoice takes the rental and, on a second line, two coffees.
/// The booking is [asMember]'s own when given.
Future<Reservation> _rental(
  DemoFixture f,
  ProviderContainer container,
  DateTime day, {
  required bool billed,
  String? asMember,
}) async {
  final rentals = demoSpaceRentals(f, DemoSpaceKey.home);
  // the Demo's own prices and rentals are laid down in the background
  for (var i = 0; i < 20 && rentals.rentals.length < 4; i++) {
    await Future<void>.delayed(Duration.zero);
  }
  final rented = await rentals.rent(_space, (
    requestId: 'cancel', customerId: _customer, place: (kind: RentalPlaceKind.office, id: DemoSpace.studio),
    startsAt: day.add(const Duration(hours: 8)), endsAt: day.add(const Duration(hours: 10)), unit: PriceUnit.hour, units: null,
  ));
  if (billed) {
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
          const StandaloneLine(description: 'Coffee', quantity: '2', unitCode: 'piece', unitLabel: 'pc', unitPrice: '3'),
        ],
      ),
    );
    await commands.issue(workspaceId: _space, draftId: saved.draftId, revision: saved.revision, requestId: 'cancel-1');
  }
  final bookings = f.spaceReservations.at(DemoSpaceKey.home).reservations;
  // the calendar offers to cancel one's own bookings: the customer is a member by now, with this booking alone
  if (asMember != null) bookings.removeWhere((r) => r.memberId == asMember);
  final at = bookings.indexWhere((r) => r.id == rented.reservationId);
  if (asMember != null) bookings[at] = bookings[at].copyWith(memberId: asMember);
  return bookings[at];
}

/// Shows [page] over the Demo and answers how the booking stands now. [refused] makes the cancelling fail, [tomorrow] rents
/// for the day after the Demo's own and to the person themselves, else for next year. [scoped] stands over what the Demo itself overrides.
Future<ReservationStatus Function()> _open(
  WidgetTester tester,
  _Page page, {
  double width = 390,
  bool billed = true,
  bool refused = false,
  bool tomorrow = false,
  List<Override> overrides = const [],
  List<Override> scoped = const [],
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final f = DemoFixture.build();
  final day = tomorrow
      ? DateTime.utc(f.seededAt.year, f.seededAt.month, f.seededAt.day + 1)
      : DateTime.utc(f.seededAt.year + 1, 6, 2);
  final bookings = f.spaceReservations.at(DemoSpaceKey.home);
  late ProviderContainer container;
  late Reservation booking;
  await tester.runAsync(() async {
    container = ProviderContainer(overrides: [
      ...demoOverrides(f),
      dayBoundarySchedulerProvider.overrideWithValue(const PinnedDayBoundaries()),
      ...overrides,
    ])..listen(workspaceContextProvider, (_, _) {});
    // a change is sent only under a context that is read
    await container.read(workspaceContextProvider.future);
    final me = await container.read(myMemberProvider.future);
    booking = await _rental(f, container, day, billed: billed, asMember: tomorrow ? me!.id : null);
    // the person's rights, which the app's frame has read long before a booking is opened
    await container.read(workspaceMembersProvider.future);
    await container.read(memberNamesProvider.future);
    // read here: what is first read while the test's own clock runs never arrives
    await container.read(invoicesProvider.future);
    final month = reservationsForMonthProvider(monthKeyOf(day));
    container.listen(month, (_, _) {});
    await container.read(month.future);
  });
  addTearDown(container.dispose);
  if (refused) bookings.onCancelled = (_) => throw StateError('refused');
  await tester.pumpWidget(UncontrolledProviderScope(
    container: container,
    child: ProviderScope(
      overrides: scoped,
      child: MaterialApp(
        home: Scaffold(body: page(booking)),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
      ),
    ),
  ));
  await _settle(tester);
  return () => bookings.reservations.firstWhere((r) => r.id == booking.id).status;
}

/// A page with the button 'go', which runs [act].
Widget _button(void Function(BuildContext context, WidgetRef ref) act) => Consumer(
  builder: (context, ref, _) =>
      TextButton(key: const ValueKey('go'), onPressed: () => act(context, ref), child: const Text('go')),
);

/// A page whose button opens a sheet over it, in which the booking's own actions cancel it.
_Page _detail({bool rented = true}) => (booking) => _button(
  (context, _) => showModalBottomSheet<void>(
    context: context,
    builder: (_) => Consumer(
      builder: (context, ref, _) => TextButton(
        key: const ValueKey('cancel-it'),
        onPressed: () => ReservationDetailActions(
          booking.copyWith(rented: rented),
          readGranularity: () => BookingGranularity.halfDay,
          seriesAllowed: () => false,
          refresh: () {},
          bound: captureBoundReservation(ref),
        ).cancel(context, ref),
        child: const Text('cancel it'),
      ),
    ),
  ),
);

/// A page whose button opens the booking's own sheet, as every list of bookings does.
_Page _sheet({bool rented = true, String? seriesId}) => (booking) => _button(
  (context, ref) => showReservationDetail(context, ref, booking.copyWith(rented: rented, seriesId: seriesId)),
);

/// Opens the sheet of [_detail] and asks there to cancel the booking.
Future<void> _cancelInSheet(WidgetTester tester) async {
  await tester.tap(_key('go'));
  await _settle(tester);
  await tester.tap(_key('cancel-it'));
  await _settle(tester);
}

/// The question every cancelling asks that is not of a rental on an invoice.
final _ordinary = _key('reservation-detail-sheet-plan-cancel-reservation-button');

/// The quantities in the open credit note, line by line; none while it is closed.
List<String> _quantities(WidgetTester tester) => [
  for (final field in tester.widgetList<TextField>(find.descendant(
    of: find.byWidgetPredicate((w) => switch (w.key) {
      ValueKey(:final String value) => value.startsWith('invoice-credit-qty-'),
      _ => false,
    }),
    matching: find.byType(TextField),
  )))
    field.controller!.text,
];

void main() {
  for (final width in const [390.0, 1440.0]) {
    testWidgets('an invoiced rental names its invoice, is cancelled and its line alone is credited at $width px', (tester) async {
      final status = await _open(tester, _detail(), width: width);
      await _cancelInSheet(tester);
      expect(
        tester.widget<Text>(_key('rental-cancel-notice')).data,
        matches(RegExp(r'^This reservation is on invoice \S+\. Cancelling it does not change the invoice\.$')),
      );
      expect(_ordinary, findsNothing);
      expect(status(), ReservationStatus.reserved);
      await tester.tap(_key('rental-cancel-credit'));
      await _settle(tester);
      expect(status(), ReservationStatus.cancelled);
      expect(_key('cancel-it'), findsNothing);
      expect(_quantities(tester), ['2', '']);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an ordinary booking and a rental on no invoice are asked about as before at $width px', (tester) async {
      for (final (rented, billed) in const [(false, true), (true, false)]) {
        final status = await _open(tester, _detail(rented: rented), width: width, billed: billed);
        await _cancelInSheet(tester);
        expect(find.byType(InvoicedRentalCancelDialog), findsNothing);
        await tester.tap(_ordinary);
        await _settle(tester);
        expect(status(), ReservationStatus.cancelled);
        expect(find.byType(InvoicedRentalCancelDialog), findsNothing);
        expect(_quantities(tester), isEmpty);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }

  testWidgets("the business cancels a customer's rental from its booking, and changes nothing else there", (tester) async {
    for (final width in const [390.0, 1440.0]) {
      final status = await _open(tester, _sheet(), width: width);
      await tester.tap(_key('go'));
      await _settle(tester);
      expect(_key('reservation-edit'), findsNothing);
      expect(_key('reservation-change-place'), findsNothing);
      await tester.ensureVisible(_key('reservation-cancel'));
      await tester.tap(_key('reservation-cancel'));
      await _settle(tester);
      await tester.tap(_key('rental-cancel-confirm'));
      await _settle(tester);
      expect(status(), ReservationStatus.cancelled);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('one date of a repeated rental is cancelled, the others are not offered to the business', (tester) async {
    final status = await _open(tester, _sheet(seriesId: 'series'), billed: false);
    await tester.tap(_key('go'));
    await _settle(tester);
    await tester.ensureVisible(_key('reservation-cancel'));
    await tester.tap(_key('reservation-cancel'));
    await _settle(tester);
    expect(_key('reservation-detail-sheet-calendar-cancel-following'), findsNothing);
    await tester.tap(_ordinary);
    await _settle(tester);
    expect(status(), ReservationStatus.cancelled);
  });

  testWidgets('cancelling is not offered without the right, nor on a booking that is no rental', (tester) async {
    for (final (rented, acts) in const [(true, false), (false, true)]) {
      await _open(tester, _sheet(rented: rented), overrides: [actsForReservationsProvider.overrideWithValue(acts)]);
      await tester.tap(_key('go'));
      await _settle(tester);
      expect(_key('reservation-detail-sheet-calendar-show-on-plan'), findsOneWidget);
      expect(_key('reservation-cancel'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the booking is kept, or cancelled without a credit note', (tester) async {
    final status = await _open(tester, _detail());
    await _cancelInSheet(tester);
    await tester.tap(_key('rental-cancel-keep'));
    await _settle(tester);
    expect(status(), ReservationStatus.reserved);
    await tester.tap(_key('cancel-it'));
    await _settle(tester);
    await tester.tap(_key('rental-cancel-confirm'));
    await _settle(tester);
    expect(status(), ReservationStatus.cancelled);
    expect(_quantities(tester), isEmpty);
  });

  testWidgets('no credit note is offered without the feature or without the right', (tester) async {
    for (final without in [
      enabledFeaturesSyncProvider.overrideWithValue({...WorkspaceFeature.values}..remove(WorkspaceFeature.invoiceCreditNotes)),
      myPermissionsProvider.overrideWithValue({...WorkspacePermission.values}..remove(WorkspacePermission.issueInvoices)),
    ]) {
      await _open(tester, _detail(), overrides: [without]);
      await _cancelInSheet(tester);
      expect(_key('rental-cancel-confirm'), findsOneWidget);
      expect(_key('rental-cancel-credit'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a refused cancelling is said and opens no credit note', (tester) async {
    await _open(tester, _detail(), refused: true);
    await _cancelInSheet(tester);
    await tester.tap(_key('rental-cancel-credit'));
    await _settle(tester);
    expect(find.byType(SnackBar), findsOneWidget);
    expect(_key('cancel-it'), findsOneWidget);
    expect(_quantities(tester), isEmpty);
  });

  testWidgets('a booking whose invoice cannot be read is cancelled as before', (tester) async {
    final status = await _open(tester, _detail(), scoped: [rentalChargeRepositoryProvider.overrideWithValue(_Unreadable())]);
    await _cancelInSheet(tester);
    await tester.tap(_ordinary);
    await _settle(tester);
    expect(status(), ReservationStatus.cancelled);
  });

  group('the same is asked', () {
    /// Goes on from the question to the credit note.
    Future<void> credits(WidgetTester tester, ReservationStatus Function() status) async {
      expect(_key('rental-cancel-notice'), findsOneWidget);
      expect(status(), ReservationStatus.reserved);
      await tester.tap(_key('rental-cancel-credit'));
      await _settle(tester);
      expect(status(), ReservationStatus.cancelled);
      expect(_quantities(tester), ['2', '']);
    }

    const seat = Seat(
      id: 'seat', workspaceId: 'space', deskId: 'desk', name: 'S1', x: 0, y: 0, orientation: SeatOrientation.n, chair: '',
      amenities: [],
    );

    testWidgets('in the calendar', (tester) async {
      final status = await _open(tester, (_) => const CalendarScreen(), width: 1440, tomorrow: true);
      final day = DemoFixture.build().seededAt.day + 1;
      await tester.tap(find.text('$day').first);
      await _settle(tester);
      await tester.tap(_key('calendar-reservation-actions'));
      await _settle(tester);
      await tester.tap(_key('calendar-plan-cancel-reservation-button'));
      await _settle(tester);
      await credits(tester, status);
    });

    testWidgets('when an admin takes the booking off a seat', (tester) async {
      final status = await _open(tester, (booking) => _button((context, ref) => runAdminSeatActions(
        context, ref,
        seat: seat, other: booking, name: 'Lumi', offerCheckIn: false, stepMinutes: null, afterWrite: () {},
      )));
      await tester.tap(_key('go'));
      await _settle(tester);
      await tester.tap(_key('check-in-sheets-overrule-remove'));
      await _settle(tester);
      await credits(tester, status);
    });

    testWidgets("on the plan's own seat", (tester) async {
      final status = await _open(tester, (booking) => _button((context, ref) => openMySeat(
        SeatActionScope(
          context: context, ref: ref, granularity: BookingGranularity.halfDay, isLive: false, windowIsNow: false,
        ),
        seat,
        booking,
      )));
      await tester.tap(_key('go'));
      await _settle(tester);
      await tester.tap(_key('check-in-sheets-plan-cancel-reservation-button-halfDay'));
      await _settle(tester);
      await credits(tester, status);
    });
  });
}

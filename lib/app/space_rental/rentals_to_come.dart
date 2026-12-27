// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places rented out from now on, the next first: when, which place, and to whom. A rental opens its booking, where it is
// cancelled. A cancelled rental that its customer is still billed for stays here, also when its day is past, until
// its invoice is credited or voided; it opens that invoice.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/list_detail_route.dart';
import '../../core/navigation/routes.dart';
import '../../core/state/keeps_shown_people.dart';
import '../../core/state/settled_value.dart';
import '../../core/time/clock.dart';
import '../../core/trace/guarded.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/kit/records_in_section.dart';
import '../../core/ui/kit/records_table.dart';
import '../../features/money/domain/billing_customer.dart';
import '../../features/money/domain/rental_charges.dart';
import '../../features/money/presentation/standalone/document_buyer.dart' show documentCustomerShownName;
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/money/providers/rental_charge_providers.dart';
import '../../features/reservations/domain/reservation.dart';
import '../../features/reservations/domain/reservation_repository.dart' show ReservationUnreadable;
import '../../features/reservations/presentation/widgets/booking_range_text.dart';
import '../../features/reservations/presentation/widgets/reservation_detail_sheet.dart';
import '../../features/reservations/providers/reservation_providers.dart';
import 'rentable_places.dart';

/// The end of the read: past every booking, so that none is left out.
final _everyBooking = DateTime.utc(9000);

/// The rentals of a business that are running or still to come, the next first.
final rentalsToComeProvider = FutureProvider.autoDispose.family<List<Reservation>, String>((ref, workspaceId) async {
  final now = ref.watch(clockProvider).now().toUtc();
  final window = await ref
      .watch(reservationRepositoryProvider)
      // from midnight, so that every read of one day asks for the same window
      .fetchWindow(workspaceId, from: DateTime.utc(now.year, now.month, now.day), to: _everyBooking);
  return [
    for (final r in window)
      if (r.rented && r.isActive && r.endsAt.isAfter(now)) r,
  ]..sort((a, b) => a.startsAt.compareTo(b.startsAt));
}, retry: (_, _) => null, name: 'rentalsToComeProvider');

/// The cancelled rentals of a business that their customers are still billed for, whenever they were to take place.
@visibleForTesting
final cancelledRentalsOnInvoiceProvider = FutureProvider.autoDispose.family<List<RentalOnInvoice>, String>(
  (ref, workspaceId) async => [
    for (final r in await ref.watch(rentalChargeRepositoryProvider).onInvoice(workspaceId))
      if (r.awaitsCredit) r,
  ],
  retry: (_, _) => null,
  name: 'cancelledRentalsOnInvoiceProvider',
);

/// One line of the list: a rental to come, or a cancelled one that waits for its credit.
class _Row {
  /// The line of a rental to come; [places] holds the names of the places by their ids.
  _Row.toCome(Reservation this.booking, Map<String, String> places)
    : invoiced = null,
      id = booking.id,
      customerId = booking.memberId,
      place = booking.spaceNameFrom(places),
      startsAt = booking.startsAt,
      endsAt = booking.endsAt;

  /// The line of a cancelled rental that is still on an invoice.
  _Row.cancelled(RentalOnInvoice this.invoiced)
    : booking = null,
      // a deleted booking leaves the charge, which is unique too
      id = invoiced.reservationId ?? invoiced.chargeId,
      customerId = invoiced.memberId,
      place = invoiced.place,
      startsAt = invoiced.startsAt,
      endsAt = invoiced.endsAt;

  final Reservation? booking;
  final RentalOnInvoice? invoiced;
  final String id;
  final String customerId;
  final String place;

  /// The rental's times; null when its booking was deleted.
  final DateTime? startsAt;
  final DateTime? endsAt;

  /// Orders the lines by when the rental starts; one without a time comes first.
  static int byStart(_Row a, _Row b) => switch ((a.startsAt, b.startsAt)) {
    (final x?, final y?) => x.compareTo(y),
    (null, null) => 0,
    (null, _) => -1,
    (_, null) => 1,
  };
}

/// The rentals to come of [workspaceId] as a table, with the cancelled ones that are still on an invoice.
class RentalsToCome extends ConsumerWidget {
  const RentalsToCome({required this.workspaceId, super.key});

  final String workspaceId;

  /// Opens the invoice of a cancelled rental for whoever may open it, and the booking otherwise; what was done there shows
  /// here at once.
  Future<void> _open(BuildContext context, WidgetRef ref, _Row row) async {
    if (row.invoiced case final invoiced? when ref.read(mayOpenCustomerInvoiceProvider)) {
      await visitRecordOver(context, Routes.invoice(invoiced.invoiceId));
    } else {
      final booking = row.booking ?? await _bookingOf(context, ref, row);
      if (booking == null || !context.mounted) return;
      await showReservationDetail(context, ref, booking);
    }
    if (!context.mounted) return;
    ref
      ..invalidate(rentalsToComeProvider(workspaceId))
      ..invalidate(cancelledRentalsOnInvoiceProvider(workspaceId))
      // a cancelled rental is no longer to be invoiced
      ..invalidate(rentalsToInvoiceProvider(workspaceId));
  }

  /// Reads the booking of the cancelled rental [row], which the list does not hold. Null when it cannot be read or is gone;
  /// the person is told.
  Future<Reservation?> _bookingOf(BuildContext context, WidgetRef ref, _Row row) async {
    Reservation? booking;
    await runGuarded(
      context,
      domain: 'reservations',
      message: 'booking of a cancelled rental failed',
      errorText: context.l10n.readStateFailed,
      action: () async {
        booking = await ref.read(reservationRepositoryProvider).fetchById(row.id);
        if (booking == null) throw ReservationUnreadable(row.id);
      },
    );
    return booking;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    // a name that cannot be read leaves its cell empty; the rental itself still shows
    final places = {
      for (final p in ref.watch(rentablePlacesProvider).value ?? const <RentablePlace>[]) p.place.id: p.path, // empty-ok: names only
    };
    final reading = ref.watch(billingCustomersProvider(workspaceId)).shownRead(keep: ref.watch(keepsShownPeopleProvider));
    final customers = {
      for (final c in reading.value ?? const <BillingParty>[]) c.subjectId: c.displayName, // empty-ok: names only
    };
    String whenOf(_Row r) => switch ((r.startsAt, r.endsAt)) {
      (final start?, final end?) => bookingDayAndRangeText(
        context,
        format,
        l10n,
        day: format.dates(DateShape.weekdayDate).format(start),
        start: start,
        end: end,
      ),
      _ => '',
    };
    // a member rents without a billing record: their name is the one the business knows them by
    String whoOf(_Row r) =>
        customers[r.customerId] ??
        (reading.isLoading && !reading.hasValue ? '' : documentCustomerShownName(ref, workspaceId, r.customerId));
    // what is said of a cancelled rental; a rental to come needs no word
    String? stateOf(_Row r) => switch (r.invoiced) {
      final on? => l10n.rentalCancelledOnInvoice(on.invoiceNumber),
      null => null,
    };
    final cancelled = ref.watch(cancelledRentalsOnInvoiceProvider(workspaceId));
    final toCome = AsyncReadBody<List<Reservation>>.part(
      value: ref.watch(rentalsToComeProvider(workspaceId)),
      onRetry: () => ref.invalidate(rentalsToComeProvider(workspaceId)),
      retryKey: const ValueKey('rentals-to-come-retry'),
      data: (rentals) {
        final rows = [
          for (final r in rentals) _Row.toCome(r, places),
          for (final r in cancelled.settled ?? const <RentalOnInvoice>[]) _Row.cancelled(r), // empty-ok: the notice below says it
        ]..sort(_Row.byStart);
        return rows.isEmpty
            ? Text(l10n.spaceRentalToComeNone, key: const ValueKey('rentals-to-come-none'))
            : RecordsInSection(
                rows: rows.length,
                table: RecordsTable<_Row>(
                  tableId: 'rentals-to-come',
                  rows: rows,
                  keyOf: (r) => r.id,
                  searchText: (r) => [r.place, whoOf(r), ?stateOf(r)].join(' '),
                  onOpen: (r) => unawaited(_open(context, ref, r)),
                  empty: Text(l10n.spaceRentalToComeNone),
                  cardBuilder: (context, r) => ListTile(
                    key: ValueKey('rental-to-come-${r.id}'),
                    contentPadding: EdgeInsets.zero,
                    title: Text(whenOf(r)),
                    subtitle: Text(
                      [
                        [r.place, whoOf(r)].where((t) => t.isNotEmpty).join(' · '),
                        ?stateOf(r),
                      ].join('\n'),
                    ),
                    onTap: () => unawaited(_open(context, ref, r)),
                  ),
                  columns: [
                    RecordColumn(
                      id: 'when',
                      label: l10n.stockWhenLabel,
                      flex: 4,
                      hideable: false,
                      cell: (_, r) => Column(
                        key: ValueKey('rental-to-come-${r.id}'),
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(whenOf(r), overflow: TextOverflow.ellipsis),
                          // under the time, not in a column that is empty for nearly every rental
                          if (stateOf(r) case final state?)
                            Text(state, style: Theme.of(context).textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                        ],
                      ),
                    ),
                    RecordColumn(
                      id: 'place',
                      label: l10n.spaceRentalPlaceColumn,
                      flex: 4,
                      cell: (_, r) => Text(r.place, overflow: TextOverflow.ellipsis),
                    ),
                    RecordColumn(
                      id: 'customer',
                      label: l10n.invoicingColCustomer,
                      flex: 3,
                      cell: (_, r) => Text(whoOf(r), overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              );
      },
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        toCome,
        if (cancelled case AsyncError(:final error, isLoading: false)) ...[
          Text(l10n.rentalsCancelledUnread, key: const ValueKey('rentals-cancelled-unread')),
          ReadFailureBanner(
            error: error,
            onRetry: () => ref.invalidate(cancelledRentalsOnInvoiceProvider(workspaceId)),
            retryKey: const ValueKey('rentals-cancelled-retry'),
          ),
        ],
      ],
    );
  }
}

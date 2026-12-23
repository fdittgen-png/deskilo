// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The places rented out from now on, the next first: when, which place, and to whom. A rental opens its booking, where it is
// moved or cancelled.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/time/clock.dart';
import '../../core/ui/async_read_body.dart';
import '../../core/ui/kit/records_in_section.dart';
import '../../core/ui/kit/records_table.dart';
import '../../features/money/domain/billing_customer.dart';
import '../../features/money/providers/billing_customer_providers.dart';
import '../../features/reservations/domain/reservation.dart';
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
}, retry: (_, _) => null);

/// The rentals to come of [workspaceId] as a table.
class RentalsToCome extends ConsumerWidget {
  const RentalsToCome({required this.workspaceId, super.key});

  final String workspaceId;

  /// Opens the booking of [rental]; what was done to it shows here at once.
  Future<void> _open(BuildContext context, WidgetRef ref, Reservation rental) async {
    await showReservationDetail(context, ref, rental);
    if (context.mounted) ref.invalidate(rentalsToComeProvider(workspaceId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;
    final format = businessClockFormatOf(context);
    // a name that cannot be read leaves its cell empty; the rental itself still shows
    final places = {
      for (final p in ref.watch(rentablePlacesProvider).value ?? const <RentablePlace>[]) p.place.id: p.path, // empty-ok: names only
    };
    final customers = {
      for (final c in ref.watch(billingCustomersProvider(workspaceId)).value ?? const <BillingParty>[]) c.subjectId: c.displayName, // empty-ok: names only
    };
    String whenOf(Reservation r) => bookingDayAndRangeText(
      context,
      format,
      l10n,
      day: format.dates(DateShape.weekdayDate).format(r.startsAt),
      start: r.startsAt,
      end: r.endsAt,
    );
    String whoOf(Reservation r) => customers[r.memberId] ?? '';
    return AsyncReadBody<List<Reservation>>.part(
      value: ref.watch(rentalsToComeProvider(workspaceId)),
      onRetry: () => ref.invalidate(rentalsToComeProvider(workspaceId)),
      retryKey: const ValueKey('rentals-to-come-retry'),
      data: (rentals) => rentals.isEmpty
          ? Text(l10n.spaceRentalToComeNone, key: const ValueKey('rentals-to-come-none'))
          : RecordsInSection(
              rows: rentals.length,
              table: RecordsTable<Reservation>(
                tableId: 'rentals-to-come',
                rows: rentals,
                keyOf: (r) => r.id,
                searchText: (r) => '${r.spaceNameFrom(places)} ${whoOf(r)}',
                onOpen: (r) => unawaited(_open(context, ref, r)),
                empty: Text(l10n.spaceRentalToComeNone),
                cardBuilder: (context, r) => ListTile(
                  key: ValueKey('rental-to-come-${r.id}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(whenOf(r)),
                  subtitle: Text([r.spaceNameFrom(places), whoOf(r)].where((t) => t.isNotEmpty).join(' · ')),
                  onTap: () => unawaited(_open(context, ref, r)),
                ),
                columns: [
                  RecordColumn(
                    id: 'when',
                    label: l10n.stockWhenLabel,
                    flex: 4,
                    hideable: false,
                    cell: (_, r) => Text(whenOf(r), key: ValueKey('rental-to-come-${r.id}'), overflow: TextOverflow.ellipsis),
                  ),
                  RecordColumn(
                    id: 'place',
                    label: l10n.spaceRentalPlaceColumn,
                    flex: 4,
                    cell: (_, r) => Text(r.spaceNameFrom(places), overflow: TextOverflow.ellipsis),
                  ),
                  RecordColumn(
                    id: 'customer',
                    label: l10n.invoicingColCustomer,
                    flex: 3,
                    cell: (_, r) => Text(whoOf(r), overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
    );
  }
}

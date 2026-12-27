// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whether a place is rented out to a customer now or later, without the customer's name and without a price, and the form that
// rents it out.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/i18n/app_format.dart';
import '../../core/i18n/format_controller.dart';
import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/place_seams.dart';
import '../../core/navigation/routes.dart';
import '../../core/places/plan_places.dart';
import '../../core/time/clock.dart';
import '../../core/time/work_hours.dart';
import '../../features/money/domain/space_rental.dart';
import '../../features/reservations/presentation/widgets/space_rent_out.dart';
import '../../features/reservations/providers/rent_out_places_provider.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../desk_calendar/desk_calendar.dart' show bookingTargetId;
import '../space_rental/rentals_to_come.dart';
import 'place_form.dart';
import 'place_reach.dart';

/// The rentals of the place, of a part of it or of all it is part of, that run or are still to come.
final _rentedSaid = FutureProvider.autoDispose.family<PlaceUseSaid?, PlaceRef>((ref, place) async {
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  if (workspaceId == null) return null;
  final now = ref.watch(clockProvider).now();
  final read = ref.watch(rentalsToComeProvider(workspaceId).future);
  final reachRead = placeReachOf(ref, place);
  await Future.wait<Object?>([read, reachRead]);
  final reach = await reachRead;
  final here = [
    for (final rental in await read)
      if (reach != null && reach.meets(bookingTargetId(rental))) rental,
  ];
  if (here.isEmpty) return null;
  final running = here.where((rental) => !rental.startsAt.isAfter(now)).firstOrNull;
  final above = reach?.around([for (final rental in running == null ? here : [running]) bookingTargetId(rental)]);
  return PlaceUseSaid(
    text: (context) => saidAround(
      context,
      running == null
          ? context.l10n.placeRentalsToCome(here.length)
          : context.l10n.placeRentedUntil(businessClockFormatOf(context).dates(DateShape.date).format(running.endsAt)),
      above,
    ),
    open: (context, _) => unawaited(context.push(Routes.spaceRental)),
  );
}, retry: (_, _) => null, name: '_rentedSaid');

/// The rentals of a place.
final PlaceUse rentedHere = PlaceUse(said: _rentedSaid.call, again: (ref) => ref.invalidate(rentalsToComeProvider));

/// Rents a place out, or a whole site where the business can.
final PlaceUseAdd addRentalHere = PlaceUseAdd(
  name: 'rental',
  icon: Icons.key_outlined,
  label: (l10n) => l10n.placeAddRental,
  offers: (place) => place.kind != PlaceKind.unknown,
  open: (context, ref, place) => withRead(context, ref, rentOutPlacesProvider.call, (workspace, known) async {
    final kind = RentalPlaceKind.values.asNameMap()[place.kind.name];
    await RentOutTask(
      business: (
        id: workspace.id,
        name: workspace.name,
        timezone: workspace.timezone,
        currency: workspace.currencyCode,
        granularity: ref.read(bookingGranularityProvider).value?.wireName,
        hours: ref.read(workHoursProvider).value ?? WorkHours.defaults, // empty-ok: default hours, not a list
      ),
      place: kind == null ? null : (kind: kind, id: place.id),
      site: known.siteAt(place),
      title: known.plan.fullPath(place),
    ).open(context);
    if (context.mounted) ref.invalidate(rentalsToComeProvider);
  }),
);

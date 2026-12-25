// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4936 — what a front desk asks search for most: the business's places
// (desks, rooms and parking bays by name, each with its level and kind) and
// today's bookings by the person's name. Both read the providers the plan
// and the Reserve hub already read, and are offered by search_wiring.dart
// like every other source: asked again each time the window builds. A place
// is opened on Reserve's plan, as "Show on plan" opens it; a booking at its
// own address, through the route's own guard.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/i18n/format_controller.dart';
import '../core/l10n/context_l10n.dart';
import '../core/l10n/lexicon.dart';
import '../core/navigation/routes.dart';
import '../core/text/search_match.dart';
import '../core/time/clock.dart';
import '../features/plan/domain/seat.dart';
import '../features/plan/providers/floor_plan_providers.dart';
import '../features/plan/providers/plan_focus_controller.dart';
import '../features/reservations/domain/reservation.dart';
import '../features/reservations/presentation/widgets/resource_row_info.dart';
import '../features/reservations/providers/reservation_providers.dart';
import '../features/search/domain/search_result.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';
import '../l10n/app_localizations.dart';
import 'search_reads.dart';

typedef _F = WorkspaceFeature;
typedef _P = WorkspacePermission;

/// The place and booking sources [ref]'s person may ask now: places with
/// place booking on for whoever may open Reserve; today's bookings for
/// whoever reads everyone's reservations, where a booking's own page may
/// be opened.
List<SearchSource> placeSearchSources(BuildContext context, WidgetRef ref) {
  final l10n = context.l10n;
  final features = ref.watch(enabledFeaturesSyncProvider);
  final perms = ref.watch(myPermissionsProvider);
  if (!features.contains(_F.placeBooking)) return const [];
  return [
    if (perms.contains(_P.makeReservations))
      _PlaceSource(
        ref,
        l10n,
        lexiconText(
          context,
          key: 'spaceKindOffice',
          fallback: l10n.spaceKindOffice,
        ),
      ),
    if (perms.contains(_P.manageReservations) &&
        features.contains(_F.memberNotifications))
      _TodayBookingSource(ref, l10n),
  ];
}

/// The address of a place on Reserve's plan: `/plan` (which lands on
/// Reserve) with the level and the place it shows.
String _placeRoute(String levelId, {String? seatId, String? officeId}) => Uri(
  path: Routes.plan,
  queryParameters: {_levelWord: levelId, _seatWord: ?seatId, _officeWord: ?officeId},
).toString();

// The words of a found place's address on the plan, written and read here.
const _levelWord = 'level';
const _seatWord = 'seat';
const _officeWord = 'office';

/// Opens [route] when it is a place found by search: the place is focused
/// on Reserve's plan, as "Show on plan" focuses it, and the plan is gone
/// to (its own guard applies). False for any other address.
bool openFoundPlace(WidgetRef ref, GoRouter router, String route) {
  final uri = Uri.parse(route);
  final level = uri.queryParameters[_levelWord];
  if (uri.path != Routes.plan || level == null) return false;
  ref
      .read(planFocusControllerProvider.notifier)
      .setFocus(
        PlanFocus(
          levelId: level,
          seatId: uri.queryParameters[_seatWord],
          officeId: uri.queryParameters[_officeWord],
        ),
      );
  router.go(Routes.plan);
  return true;
}

/// Desks, rooms and parking bays by name, on every level of the plan.
class _PlaceSource implements SearchSource {
  _PlaceSource(this._ref, this._l10n, this._office);

  final WidgetRef _ref;
  final AppLocalizations _l10n;

  /// The business's word for an office.
  final String _office;

  @override
  String get id => 'places';

  /// What [seat] is: a seat, a room (with its capacity) or a parking bay
  /// (with its electric or accessible kind), in the Reserve list's words.
  String _kind(Seat seat) => seat.resourceKind == ResourceKind.seat
      ? deskKindWords(_l10n, ResourceKind.seat)
      : resourceLine(_l10n, seat) ??
            deskKindWords(_l10n, seat.resourceKind);

  SearchResult _result(
    String placeId,
    String title,
    String where,
    String route,
  ) => SearchResult(
    id: 'place:$placeId',
    kind: SearchKind.record,
    source: id,
    title: title,
    where: where,
    route: route,
  );

  @override
  Future<List<SearchResult>> search(String query) async {
    final found = <SearchResult>[];
    for (final level in await searchRead(_ref, levelsProvider.future)) {
      final plan = await searchRead(_ref, floorPlanProvider(level.id).future);
      for (final o in plan.offices) {
        if (o.name.trim().isEmpty || !searchMatches(query, [o.name, _office])) {
          continue;
        }
        found.add(
          _result(
            o.id,
            o.name,
            '${level.name} · $_office',
            _placeRoute(level.id, officeId: o.id),
          ),
        );
      }
      for (final s in plan.seats) {
        final kind = _kind(s);
        if (s.name.trim().isEmpty || !searchMatches(query, [s.name, kind])) {
          continue;
        }
        found.add(
          _result(
            s.id,
            s.name,
            '${level.name} · $kind',
            _placeRoute(level.id, seatId: s.id),
          ),
        );
      }
    }
    return found;
  }
}

/// Today's bookings, by the name of the person who holds them.
class _TodayBookingSource implements SearchSource {
  _TodayBookingSource(this._ref, this._l10n);

  final WidgetRef _ref;
  final AppLocalizations _l10n;

  @override
  String get id => 'bookings';

  @override
  Future<List<SearchResult>> search(String query) async {
    final now = _ref.read(clockProvider).now();
    final today = dayKeyOf(_ref.read(businessDateOfProvider)(now));
    final format = _ref.read(appFormatProvider);
    final names = await searchRead(_ref, memberNamesProvider.future);
    final places = await searchRead(_ref, targetNamesProvider.future);
    final bookings = await searchRead(_ref, reservationsForDayProvider(today).future);
    return [
      for (final r in bookings)
        if (r.status != ReservationStatus.cancelled &&
            r.status != ReservationStatus.released)
          if (names[r.memberId] case final name?
              when searchMatches(query, [name]))
            SearchResult(
              id: 'booking:${r.id}',
              kind: SearchKind.record,
              source: id,
              title: name,
              where: [
                _l10n.searchKindBookingToday,
                places[r.seatId ?? r.deskId ?? r.officeId ?? r.levelId] ??
                    _l10n.periodReservationsUnnamed,
                '${format.time(r.startsAt)}–${format.time(r.endsAt)}',
              ].join(' · '),
              route: Routes.reservation(r.id),
            ),
    ];
  }
}

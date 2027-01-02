// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/text/collation.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/seat_state_colors.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/kit/kit_metrics.dart';
import '../../../plan/domain/floor_plan.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../domain/instant_window.dart';
import '../../domain/place_feedback.dart';
import '../../domain/reservation.dart';
import '../../domain/seat_state_logic.dart';
import '../../domain/space_code.dart';
import '../../domain/whole_space_blocking.dart';
import '../seat_tap/free_stretch_offer.dart';
import 'list_space_tap.dart';
import 'place_feedback_bar.dart';
import 'resource_row_info.dart';

/// The plan's SEAT LIST (#687), ported out of the deleted Plan tab.
///
/// Kept because the hub's Day view is a TIMELINE, not a list: it answers
/// "what is happening when", and this answers "which seat can I take".
/// Calling one a superset of the other cost a real feature — someone
/// scanning for a free desk does not want a time axis.
///
/// Its own file rather than another 160 lines in the hub, which is
/// already carrying two screens' worth of work.
class SeatListView extends ConsumerWidget {
  const SeatListView({
    super.key,
    required this.plan,
    required this.reservations,
    required this.names,
    required this.at,
    required this.dayOpen,
    required this.onSeatTap,
    this.onSpaceTap,
    this.windowEndOrNull,
  });

  final FloorPlan plan;
  final List<Reservation> reservations;
  final Map<String, String> names;

  /// The instant the rows describe — the window start while browsing,
  /// the live clock otherwise.
  final DateTime at;

  /// Null = live: occupancy is judged AT [at]. Set = browsing: judged
  /// across [at, windowEndOrNull), mirroring the canvas beside it.
  final DateTime? windowEndOrNull;

  /// Closed day (#186): every row muted, the state text says the DAY is
  /// shut rather than the seat being under maintenance.
  final bool dayOpen;

  final void Function(Seat seat) onSeatTap;

  /// #1825 — whole-space reservation from a desk or office header; null
  /// when this member may not reserve a space as a whole (feature off, no
  /// grant, no roster). Only a header whose space is bookable as a whole
  /// becomes actionable. Called with neither id, it reserves the level.
  final void Function(String? deskId, String? officeId)? onSpaceTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = context.l10n;

    final level = ref
        .watch(levelsProvider)
        .value
        ?.where((l) => l.id == plan.levelId)
        .firstOrNull;
    final wholeLevel = onSpaceTap != null && levelReservable(ref, level);

    // #1273 — a level's only room is named by the level.
    final byLevel = namesSingleRoomsByLevel(ref);
    final levelName = levelNameOf(ref, plan.levelId);
    final currency =
        ref.watch(currentWorkspaceProvider).value?.currencyCode ?? '';
    final rows = <Widget>[];

    // #1825 — the whole level, at the top, only where the level rail
    // offers it (its stricter rule); structure otherwise stays the rail's.
    if (wholeLevel) {
      final taken = _blocking(SpaceKind.level, levelId: plan.levelId);
      rows.add(_header(context, Icons.layers_outlined, level!.name, 0,
          key: 'list-level-${plan.levelId}',
          onTap: _spaceTap(whole: true, taken: taken),
          subtitle: _wholeLine(
            context,
            currency,
            offered: true,
            taken: taken,
            tables: plan.desks.length,
            seats: plan.seats.length,
            priceCents: level.priceCents,
          )));
    }
    final placed = <String>{};
    final offices = [...plan.offices]..sort((a, b) => _byName(a.name, b.name));
    for (final office in offices) {
      rows.addAll(_officeRows(context, ref, office.id,
          levelName: levelName,
          byLevel: byLevel,
          wholeLevelName: wholeLevel ? level?.name : null,
          currency: currency,
          placed: placed));
    }
    final unplaced = [
      for (final s in plan.seats)
        if (!placed.contains(s.id)) s,
    ]..sort((a, b) => _byName(a.name, b.name));
    for (final seat in unplaced) {
      rows.add(_seatRow(context, ref, seat, 0, _contextOf(seat, levelName, byLevel)));
    }
    // #5231 — nothing this member can reserve: said once, not as a list of
    // bare room headings.
    if (rows.isEmpty) {
      return EmptyState(icon: Icons.event_seat_outlined, title: l10n.planNoSeats);
    }
    return ListView(children: rows);
  }

  // #1825 — the structure the member reserves in: each office, its
  // desks, each desk's seats; seats with no desk last. A desk or office
  // with no seat still shows when it can be reserved as a whole.
  int _byName(String a, String b) => compareNames(a, b);

  String _contextOf(Seat seat, String? levelName, bool byLevel) {
    final desk = plan.desks.where((d) => d.id == seat.deskId).firstOrNull;
    final office = desk == null
        ? null
        : plan.offices.where((o) => o.id == desk.officeId).firstOrNull;
    return [
      if (office != null)
        plan.officeContextName(office, levelName: levelName, byLevel: byLevel),
      desk?.name,
    ].whereType<String>().where((n) => n.isNotEmpty).join(' · ');
  }

  Widget _header(
    BuildContext context,
    IconData icon,
    String name,
    double indent, {
    required String key,
    VoidCallback? onTap,
    String? subtitle,
  }) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // #1825 — a closed day mutes the structure, as the canvas does.
    final titleStyle = theme.textTheme.titleSmall
        ?.copyWith(color: dayOpen ? null : theme.disabledColor);
    return ListTile(
      key: ValueKey(key),
      contentPadding: EdgeInsetsDirectional.only(start: AppSpacing.lg + indent, end: AppSpacing.lg),
      leading: Icon(icon, color: dayOpen ? null : theme.disabledColor),
      title: Text(name, style: titleStyle),
      subtitle: subtitle == null ? null : Text(subtitle),
      trailing: onTap == null
          ? null
          : Icon(Icons.add_circle_outline,
              semanticLabel: l10n.planReserveButton),
      onTap: onTap,
    );
  }

  Reservation? _blocking(SpaceKind kind,
      {String? deskId, String? officeId, String? levelId}) {
    // #1825 — the window the rows describe (live: the instant).
    final windowEnd = windowEndOrNull ?? at.add(instantWindow);
    return wholeSpaceBlocking(
      kind: kind,
      plan: plan,
      reservations: reservations,
      from: at,
      to: windowEnd,
      deskId: deskId,
      officeId: officeId,
      levelId: levelId,
    );
  }

  // What a reservable header covers ("Reservable as a whole · 3 tables
  // · 12 seats · 25.00 EUR"), or who holds it when it is taken.
  String? _wholeLine(
    BuildContext context,
    String currency, {
    required bool offered,
    required Reservation? taken,
    int tables = 0,
    required int seats,
    required int priceCents,
  }) {
    if (!offered) return null;
    final l10n = context.l10n;
    if (taken != null) {
      return l10n.planReservedBy(names[taken.memberId] ?? '—');
    }
    return [
      l10n.listWholeReservable,
      if (tables > 0) l10n.listCoversTables(tables),
      if (seats > 0) l10n.listCoversSeats(seats),
      if (priceCents > 0) appFormatOf(context).moneyIn(currency).formatMinor(priceCents), // #5002
    ].join(' · ');
  }

  VoidCallback? _spaceTap({
    String? deskId,
    String? officeId,
    required bool whole,
    Reservation? taken,
  }) {
    final tap = onSpaceTap;
    return tap == null || !whole || !dayOpen || taken != null
        ? null
        : () => tap(deskId, officeId);
  }

  List<Widget> _officeRows(
    BuildContext context,
    WidgetRef ref,
    String officeId, {
    required String? levelName,
    required bool byLevel,
    required String? wholeLevelName,
    required String currency,
    required Set<String> placed,
  }) {
    final office = plan.offices.firstWhere((o) => o.id == officeId);
    final desks = [
      for (final d in plan.desks)
        if (d.officeId == office.id) d,
    ]..sort((a, b) => _byName(a.name, b.name));
    final seatsOf = {
      for (final d in desks)
        d.id: [
          for (final s in plan.seats)
            if (s.deskId == d.id) s,
        ]..sort((a, b) => _byName(a.name, b.name)),
    };
    final shown = desks
        .where((d) => _offered(d.bookableAsWhole) || seatsOf[d.id]!.isNotEmpty)
        .toList();
    final officeOffered = _offered(office.bookableAsWhole);
    if (shown.isEmpty && !officeOffered) return const [];
    final officeName =
        plan.officeContextName(office, levelName: levelName, byLevel: byLevel);
    // #1273 — a level's only room is named by the level: under the level
    // header it would print the same name twice.
    final duplicate = wholeLevelName != null && officeName == wholeLevelName;
    final officeTaken = _blocking(SpaceKind.office,
        officeId: office.id, levelId: office.levelId);
    final rows = <Widget>[];
    if (!duplicate) {
      rows.add(_header(
        context,
        Icons.meeting_room_outlined,
        officeName,
        0,
        key: 'list-office-${office.id}',
        onTap: _spaceTap(
            officeId: office.id,
            whole: office.bookableAsWhole,
            taken: officeTaken),
        subtitle: _wholeLine(
          context,
          currency,
          offered: officeOffered,
          taken: officeTaken,
          tables: desks.length,
          seats: seatsOf.values.fold(0, (n, l) => n + l.length),
          priceCents: office.priceCents,
        ),
      ));
    }
    for (final desk in shown) {
      final deskTaken = _blocking(SpaceKind.desk,
          deskId: desk.id, officeId: office.id, levelId: office.levelId);
      rows.add(_header(context, Icons.table_restaurant_outlined, desk.name, 16,
          key: 'list-desk-${desk.id}',
          onTap: _spaceTap(
              deskId: desk.id, whole: desk.bookableAsWhole, taken: deskTaken),
          subtitle: _wholeLine(
            context,
            currency,
            offered: _offered(desk.bookableAsWhole),
            taken: deskTaken,
            seats: seatsOf[desk.id]!.length,
            priceCents: desk.priceCents,
          )));
      for (final seat in seatsOf[desk.id]!) {
        placed.add(seat.id);
        rows.add(_seatRow(context, ref, seat, 32, ''));
      }
    }
    return rows;
  }

  /// #5231 — a heading stands only over something this member can reserve:
  /// a seat, or a desk or room offered to them as a whole. One reservable as
  /// a whole by others only is structure, not a choice.
  bool _offered(bool bookableAsWhole) => onSpaceTap != null && bookableAsWhole;

  /// Who holds the seat and until when; #5231 — while browsing, the part of
  /// the window still free, as the booking gate would book it.
  String _heldLine(
    BuildContext context,
    WidgetRef ref,
    Seat seat,
    String holder,
    String until,
  ) {
    final l10n = context.l10n;
    final windowEnd = windowEndOrNull;
    final free = windowEnd == null
        ? null
        : bookableStretchOf(
            ref,
            (plan: plan, seat: seat, reservations: reservations, from: at, to: windowEnd),
            watch: true,
          );
    final format = ref.watch(appFormatProvider);
    return [
      holder,
      l10n.planUntil(until),
      if (free != null)
        l10n.planFreeStretch(format.time(free.start), format.time(free.end)),
    ].join(' · ');
  }

  /// The bookings that hold a place in the browsed window up to [windowEnd]: a seat left early is free again.
  List<Reservation> _standing(WidgetRef ref, DateTime windowEnd) =>
      withoutStaysLeft(reservations, from: at, to: windowEnd, now: ref.watch(clockProvider).now());

  Widget _seatRow(
    BuildContext context,
    WidgetRef ref,
    Seat seat,
    double indent,
    String place,
  ) {
    final l10n = context.l10n;
    final words = l10n;
    final timeFormat = ref.watch(appFormatProvider); // #1150
    final myMemberId = ref.watch(myMemberProvider).value?.id;
        // Browsing (#184): the row mirrors the canvas — occupancy over the
        // whole window, instant-based in live mode. Closed day (#186):
        // every row muted like the canvas, tap gated in [_onSeatTap].
        final windowEnd = windowEndOrNull;
        final state = !dayOpen
            ? SeatState.blocked
            : windowEnd == null
                ? seatStateAt(
                    plan: plan,
                    seat: seat,
                    reservations: reservations,
                    myMemberId: myMemberId,
                    at: at,
                  )
                : seatStateInRange(
                    plan: plan,
                    seat: seat,
                    reservations: _standing(ref, windowEnd),
                    myMemberId: myMemberId,
                    from: at,
                    to: windowEnd,
                  );
        final covering = windowEnd == null
            ? reservationOnSeatAt(
                plan: plan,
                seat: seat,
                reservations: reservations,
                at: at,
              )
            : reservationOnSeatInRange(
                plan: plan,
                seat: seat,
                reservations: _standing(ref, windowEnd),
                from: at,
                to: windowEnd,
              );
        final until = covering == null
            ? null
            // #908 — on the space's clock, like the plan beside it.
            : timeFormat.time(covering.endsAt);
        final who = covering == null
            ? ''
            : (names[covering.memberId] ?? '');
        // Closed day (#186): the muted state is the day's, not the
        // seat's — say so instead of the maintenance-block text.
        final stateText = !dayOpen
            ? (l10n.planClosedDay)
            : switch (state) {
                SeatState.free => l10n.planStateFree,
                SeatState.blocked => l10n.planSeatBlocked,
                SeatState.mine =>
                  '${l10n.planStateYours} · ${l10n.planUntil(until ?? '')}',
                SeatState.reserved =>
                  _heldLine(context, ref, seat, l10n.planReservedBy(who), until ?? ''),
                SeatState.occupied =>
                  _heldLine(context, ref, seat, l10n.planOccupiedBy(who), until ?? ''),
              };
        final accent = SeatStateColors.of(
          state,
          brightness: Theme.of(context).brightness,
        );
        // #575 — the same day-phase glance as the canvas ring: a dot
        // beside the seat icon (green = running, half green = still
        // ahead today, grey = already served).
        final phase = !dayOpen
            ? SeatDayPhase.none
            : seatDayPhaseAt(
                plan: plan,
                seat: seat,
                reservations: reservations,
                at: at,
              );
        final freeColor = SeatStateColors.of(
          SeatState.free,
          brightness: Theme.of(context).brightness,
        );
        final phaseColor = switch (phase) {
          SeatDayPhase.ongoing => freeColor,
          SeatDayPhase.upcoming => freeColor.withValues(alpha: 0.5),
          SeatDayPhase.past => SeatStateColors.of(
              SeatState.blocked,
              brightness: Theme.of(context).brightness,
            ),
          SeatDayPhase.none => null,
        };
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ListTile(
          leading: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                seatRowIcon(seat, state),
                color: accent,
                semanticLabel: seatRowSemantics(l10n, seat),
              ),
              if (phaseColor != null)
                Positioned(
                  right: -3,
                  top: -3,
                  child: Container(
                    key: ValueKey('seat-day-phase-${seat.id}'),
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      color: phaseColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
          key: ValueKey('list-seat-${seat.id}'),
          contentPadding:
              EdgeInsetsDirectional.only(start: AppSpacing.lg + indent, end: AppSpacing.lg),
          title: Text(seat.name.isEmpty ? place : seat.name),
          subtitle:
              Text(seatRowSubtitle(l10n, seat, place: place, stateText: stateText)),
          isThreeLine: seat.name.isNotEmpty &&
              (place.isNotEmpty || resourceLine(l10n, seat) != null),
          trailing: TextButton(
            key: ValueKey('list-seat-action-${seat.id}'),
            onPressed: () => onSeatTap(seat),
            child: Text(state == SeatState.free && dayOpen
                ? words.planReserveButton : words.bookingOpenDetails),
          ),
          onTap: () => onSeatTap(seat),
        ),
        if (placeFeedbackShown(ref, PlaceKind.seat))
          Padding(
            padding: EdgeInsetsDirectional.only(start: KitMetrics.listTextIndent + indent, end: AppSpacing.lg),
            child: Align(alignment: AlignmentDirectional.centerStart,
              child: PlaceFeedbackChip(kind: PlaceKind.seat, id: seat.id,
                title: seat.name.isEmpty ? place : seat.name)),
          ),
        ]);
  }
}

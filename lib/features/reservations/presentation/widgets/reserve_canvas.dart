// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/places/place_class_span.dart';
import '../../../../core/settings/directory_windows.dart';
import '../../../../core/theme/seat_state_colors.dart' show SeatState;
import '../../../../core/time/clock.dart';
import '../../../plan/domain/level.dart';
import '../../../plan/presentation/seat_occupancy.dart';
import '../../../plan/presentation/widgets/plan_canvas.dart';
import '../../../plan/presentation/widgets/seat_photos.dart';
import '../../../profile/domain/profile.dart';
import '../../domain/reservation.dart';
import '../../domain/seat_state_logic.dart' show withoutStaysLeft;
import '../../domain/space_code.dart';
import '../../providers/reservation_providers.dart' show placeClassSpansProvider;
// The plan's and the workspace's types and providers, through the seat actions' one door to the other features.
import '../seat_tap/seat_tap_features.dart';
import '../space_subjects.dart';
import 'space_scan.dart';

/// What the Reserve hub is pointing at on the plan (#1301 S1).
typedef ReserveFocus = ({
  String? seatId,
  String? deskId,
  String? officeId,
  bool level,
});

/// #1301 S1 — the Reserve hub's floor plan: the canvas with every overlay
/// the hub draws on it — occupancy, day phases and part-day segments,
/// occupant names and photos, presence dots, whole-space reservations and
/// the whole-space double tap.
///
/// Extracted from `reserve_screen.dart`, which sat at its length cap, with
/// no behaviour change: the screen still owns the date, the window and the
/// focus, and still decides what a seat tap does ([onSeatTap]).
class ReserveCanvas extends ConsumerWidget {
  const ReserveCanvas({
    super.key,
    required this.plan,
    required this.level,
    required this.reservations,
    required this.window,
    required this.dayOpen,
    required this.day,
    required this.focus,
    required this.onSeatTap,
    this.coveredCorner = Size.zero,
  });

  /// The room the floor choice takes over the top right corner of the plan.
  final Size coveredCorner;

  final FloorPlan plan;
  final Level level;
  final List<Reservation> reservations;

  /// The booking window the hub is showing.
  final HalfDayWindow window;

  /// Whether the workspace is open on the shown day.
  final bool dayOpen;

  /// The whole shown day, for the part-day segments (#903).
  final ({DateTime start, DateTime end}) day;

  final ReserveFocus focus;
  final void Function(Seat seat) onSeatTap;

  /// The photo of the person on each seat, among the bookings [standing] in the window; none while the photos are off.
  Map<String, String> _photoPaths(WidgetRef ref, List<Reservation> standing) {
    // #620 — occupant profile photos on every map, kiosk or not.
    final photosOn = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.planMemberPhotos);
    final memberUserIds = {
      for (final m in ref.watch(workspaceMembersProvider).value ?? <Member>[])
        m.id: m.userId,
    };
    final memberProfiles =
        ref.watch(memberProfilesProvider).value ?? const <String, Profile>{};
    if (!photosOn) return const {};
    return {
      for (final seat in plan.seats)
        if (occupantOnSeat(
              plan: plan,
              seat: seat,
              reservations: standing,
              from: window.start,
              to: window.end,
            )?.memberId
            case final occupantMemberId?)
          if (memberUserIds[occupantMemberId] case final userId?)
            if (memberProfiles[userId]?.avatarPath case final path? when path.isNotEmpty)
              seat.id: path,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final names = ref.watch(memberNamesProvider).value ?? const {};
    final myMemberId = ref.watch(myMemberProvider).value?.id;
    final now = ref.watch(clockProvider).now();
    final standing = withoutStaysLeft(reservations, from: window.start, to: window.end, now: now);
    final seatDayOn = ref
        .watch(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.seatDayTimeline);
    return SeatPhotoLoader(
      seatPhotoPaths: _photoPaths(ref, standing),
      builder: (context, seatPhotos) => PlanCanvas(
        officePalette: ref.watch(workspaceOfficePaletteProvider),
        seatPhotos: seatPhotos,
        singleRoomByLevel: namesSingleRoomsByLevel(ref),
        paintKey: const ValueKey('reserve-plan-canvas'),
        coveredCorner: coveredCorner, plan: plan,
        highlightedSeatId: focus.seatId,
        highlightedDeskId: focus.deskId,
        highlightedOfficeId: focus.officeId,
        highlightLevel: focus.level,
        // Double tap = whole-space reserve / check-in (field
        // request); only registered while the feature is on.
        onSpaceDoubleTap:
            ref
                .watch(enabledFeaturesSyncProvider)
                .contains(WorkspaceFeature.levelBooking)
            ? (desk, office) => showSpaceSheet(
                context,
                // #687 — without this the double-tap sheet
                // offered no subject picker at all, so a whole
                // room or table could only ever be booked for
                // yourself.
                members: spaceAssignmentCandidates(ref),
                kind: desk != null
                    ? SpaceKind.desk
                    : office != null
                    ? SpaceKind.office
                    : SpaceKind.level,
                space: (level: level, desk: desk, seat: null, plan: plan,
                  office:
                      office ??
                      plan.offices
                          .where((o) => o.id == desk?.officeId)
                          .firstOrNull),
                // Seed the reserve picker with the hub's
                // selected day + period (0065).
                initialWindow: (start: window.start, end: window.end),
              )
            : null,
        // Presence dots: same rule as the directory and Plan tab.
        onlineSeatIds: onlineSeatIdsFor(
          plan: plan,
          reservations: standing,
          members: ref.watch(workspaceMembersProvider).value ?? const [],
          profiles: ref.watch(memberProfilesProvider).value ?? const {},
          window: (from: window.start, to: window.end, now: now),
          onlineWindow: ref.watch(directoryWindowsProvider).onlineWindow,
        ),
        presentSeatIds: presentSeatIdsFor(
          plan: plan,
          reservations: standing,
          memberId: myMemberId,
          from: window.start,
          to: window.end,
        ),
        deskOpacity:
            ref.watch(currentWorkspaceProvider).value?.deskOpacityFraction ?? 1,
        background: ref.watch(levelBackgroundProvider(level.id)).value,
        images: {
          for (final image in plan.images.where(isPhotoImage))
            // Single watch per image (perf audit): the double watch
            // subscribed twice per image on every rebuild.
            image.id: ?ref.watch(planImageProvider(image.id)).value,
        },
        seatStates: withClassSeats(_holdsIn(context, ref, plan, window).seats, seatStatesFor(
          plan: plan,
          reservations: standing,
          myMemberId: myMemberId,
          from: window.start,
          to: window.end,
          dayOpen: dayOpen,
        )),
        // #575 — the day-phase rings on the hub's plan too.
        seatDayPhases: seatDayPhasesFor(
          plan: plan,
          reservations: reservations,
          at: window.start,
          dayOpen: dayOpen,
        ),
        // #903 — the day's taken stretches: a seat booked for
        // part of the day is drawn part-filled.
        seatDaySegments: seatDayOn
            ? seatDaySegmentsFor(
                plan: plan,
                reservations: reservations,
                myMemberId: myMemberId,
                dayStart: day.start,
                dayEnd: day.end,
                dayOpen: dayOpen,
              )
            : const {},
        seatLabels: {
          for (final seat in plan.seats)
            seat.id: occupantLabelFor(
              plan: plan,
              seat: seat,
              reservations: standing,
              names: names,
              from: window.start,
              to: window.end,
            ),
        },
        // #462: the room/table itself reads reserved, with the
        // occupant's name — for every user.
        spaceOverlays: {..._holdsIn(context, ref, plan, window).spaces, ...spaceOverlaysFor(
          plan: plan,
          reservations: reservations,
          names: names,
          myMemberId: myMemberId,
          from: window.start,
          to: window.end,
        )},
        onSeatTap: onSeatTap,
      ),
    );
  }
}

/// #4690 1b -- what the classes on placed rooms hold in [window]: one read per window (the provider's key), never
/// per seat; nothing before the business is known.
({Map<String, ({SeatState state, String label})> spaces, Set<String> seats}) _holdsIn(
  BuildContext context,
  WidgetRef ref,
  FloorPlan plan,
  HalfDayWindow window,
) {
  final workspaceId = ref.watch(currentWorkspaceProvider).value?.id;
  final spans = workspaceId == null
      ? const <PlaceClassSpan>[]
      : ref.watch(placeClassSpansProvider((workspaceId: workspaceId, from: window.start, to: window.end))).value ??
            const <PlaceClassSpan>[];
  return classHoldsFor(
    plan: plan,
    spans: spans,
    from: window.start,
    to: window.end,
    label: (name) => context.l10n.planClassOccupied(name),
  );
}

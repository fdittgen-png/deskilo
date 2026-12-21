// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plan picker of "Change place": where a booking still to come may move.
// The booking's actions (ReservationDetailActions.changePlace) open it and
// send the move; this file only answers which seat was picked.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/theme/seat_state_colors.dart' show SeatState;
import '../../../../core/ui/adaptive/task_surface.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../plan/presentation/seat_occupancy.dart';
import '../../../plan/presentation/widgets/level_chip_row.dart';
import '../../../plan/presentation/widgets/plan_canvas.dart';
import '../../domain/reservation.dart';
import '../../providers/reservation_providers.dart';
// The plan's levels and seats and the workspace's providers, through the seat
// actions' one door to the other features.
import '../seat_tap/seat_tap_features.dart';
import 'reservation_detail_sheet.dart' show watchReservationPlace;

/// Opens the plan picker for moving [reservation] and resolves with the id
/// of the free seat the member tapped, or null when they left without one.
/// A sheet on a phone, a side panel at the desk.
Future<String?> pickSeatToMoveTo(
  BuildContext context,
  Reservation reservation,
) => showTask<String>(
  context,
  size: TaskSize.standard,
  builder: (_) => ReservationPlacePicker(reservation: reservation),
);

/// The plan of one level (the booking's own first; the level chips switch),
/// coloured by who holds each seat during the booking's window. Tapping a
/// free seat picks it; a seat that is taken, blocked or already the
/// member's is refused in words under the hint, so nothing is sent that the
/// server would refuse for that reason. A level list or a plan that cannot
/// be read says so, with Try again.
@visibleForTesting
class ReservationPlacePicker extends ConsumerStatefulWidget {
  const ReservationPlacePicker({super.key, required this.reservation});

  /// The booking that moves; its window colours the plan.
  final Reservation reservation;

  @override
  ConsumerState<ReservationPlacePicker> createState() =>
      _ReservationPlacePickerState();
}

class _ReservationPlacePickerState
    extends ConsumerState<ReservationPlacePicker> {
  /// The plan's height in the picker: room to tap a seat on a phone while
  /// the title and the level chips stay in view.
  static const double _planHeight = 360;

  /// The level the member switched to; null until they switch.
  String? _levelId;

  /// Whether the last tapped seat was refused (said under the hint).
  bool _refused = false;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              l10n.reservationMovePickTitle,
              style: theme.textTheme.titleMedium,
            ),
            const SizedBox(height: AppSpacing.xs),
            Text(
              _refused
                  ? l10n.reservationMoveSeatTaken
                  : l10n.reservationMovePickHint,
              key: ValueKey(
                _refused ? 'reservation-move-seat-taken' : 'reservation-move-hint',
              ),
              style: theme.textTheme.bodySmall?.copyWith(
                color: _refused
                    ? theme.colorScheme.error
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            AsyncReadBody.part(
              value: ref.watch(levelsProvider),
              onRetry: () => ref.invalidate(levelsProvider),
              data: (levels) {
                final ownLevel = watchReservationPlace(
                  ref,
                  widget.reservation,
                ).value?.levelId;
                final levelId = _levelId ?? ownLevel ?? levels.firstOrNull?.id;
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LevelChipRow(
                      key: const ValueKey('reservation-move-levels'),
                      levels: levels,
                      selectedLevelId: levelId,
                      onSelected: (id) => setState(() {
                        _levelId = id;
                        _refused = false;
                      }),
                    ),
                    if (levelId != null)
                      SizedBox(height: _planHeight, child: _plan(levelId)),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  /// The plan of [levelId], its seats coloured for the booking's window.
  Widget _plan(String levelId) {
    final r = widget.reservation;
    return AsyncReadBody(
      value: ref.watch(floorPlanProvider(levelId)),
      onRetry: () => ref.invalidate(floorPlanProvider(levelId)),
      data: (plan) {
        final states = seatStatesFor(
          plan: plan,
          reservations: reservationsAcrossWindow(ref, r.startsAt, r.endsAt),
          // The booking's member is the one moving it: their own seats read
          // as theirs, never as free.
          myMemberId: r.memberId,
          from: r.startsAt,
          to: r.endsAt,
        );
        return PlanCanvas(
          paintKey: const ValueKey('reservation-move-plan-canvas'),
          plan: plan,
          officePalette: ref.watch(workspaceOfficePaletteProvider),
          seatStates: states,
          seatLabels: const {},
          highlightedSeatId: r.seatId,
          onSeatTap: (seat) => _tap(seat.id, states),
        );
      },
    );
  }

  /// A free seat other than the booking's own is the answer; any other tap
  /// is refused in words and the picker stays open.
  void _tap(String seatId, Map<String, SeatState> states) {
    if (seatId != widget.reservation.seatId &&
        states[seatId] == SeatState.free) {
      Navigator.of(context).pop(seatId);
      return;
    }
    setState(() => _refused = true);
  }
}

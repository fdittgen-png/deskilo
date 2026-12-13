// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../workspace/providers/workspace_providers.dart';
import 'floor_plan_providers.dart';

part 'plan_focus_controller.g.dart';

/// One-shot "focus this on the Plan tab" request (#182): the calendar's
/// reservation detail sheet sets it before jumping to `/plan`; the plan
/// screen consumes it (transient level switch, browse time, highlighted
/// seat) and clears it again.
class PlanFocus {
  const PlanFocus({
    required this.levelId,
    this.seatId,
    this.deskId,
    this.officeId,
    this.wholeLevel = false,
    this.at,
  });

  /// Level to show — transient only, never persisted as the member's
  /// default level.
  final String levelId;

  /// Seat to highlight on the canvas; null for whole-space jumps.
  final String? seatId;

  /// #576 — a TABLE/office/level jump highlights the space itself, so
  /// "Show on plan" always answers WHERE, whatever was selected.
  final String? deskId;
  final String? officeId;

  /// The whole floor is the target: the canvas rings its content bounds.
  final bool wholeLevel;

  /// Reservation start: browsed when still in the future, otherwise the
  /// plan stays live.
  final DateTime? at;
}

/// Cross-tab signal carrier for [PlanFocus] (#182). KeepAlive on purpose:
/// `PlanScreen` lives in the shell's indexed stack, so the request must
/// survive until its listener picks it up after the tab switch — route
/// params can't reach the already-built const screen.
@Riverpod(keepAlive: true)
class PlanFocusController extends _$PlanFocusController {
  @override
  PlanFocus? build() {
    // Bound to the workspace it was made in: a switch starts it over.
    resetOnWorkspaceSwitch(ref, () => state = null);
    return null;
  }

  void setFocus(PlanFocus focus) => state = focus;

  void clear() => state = null;

  /// Where the plan opens on [id]: the whole level it names, or the office,
  /// desk or seat of the level that holds it; null when no level holds it.
  /// A failed read of the levels or a floor throws. The floors come from
  /// the repository: this controller is kept alive, so it never holds the
  /// auto-disposed per-level plan provider.
  Future<PlanFocus?> focusOn(String id) async {
    final levels = await ref.read(levelsProvider.future);
    final repository = ref.read(floorPlanRepositoryProvider);
    for (final l in levels) {
      if (l.id == id) return PlanFocus(levelId: id, wholeLevel: true);
      final p = await repository.fetchPlan(l.id);
      final target = PlanFocus(
        levelId: l.id,
        seatId: p.seats.any((s) => s.id == id) ? id : null,
        deskId: p.desks.any((s) => s.id == id) ? id : null,
        officeId: p.offices.any((s) => s.id == id) ? id : null,
      );
      if (target.seatId != null || target.deskId != null || target.officeId != null) return target;
    }
    return null;
  }
}

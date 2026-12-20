// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The wall tablet's locked route: what the terminal shows follows what the business runs (kioskTerminalOf). It sits
// in the app because it composes two features, the place kiosk and the sessions' door, that do not import each other.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/ui/empty_state.dart';
import '../../features/kiosk/presentation/screens/kiosk_screen.dart';
import '../../features/kiosk/presentation/widgets/kiosk_lock.dart';
import '../../features/sessions/presentation/session_door_screen.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/providers/workspace_providers.dart';

/// Picks the tablet's screen: a business with places keeps its floor plan exactly as before; with sessions as well,
/// a button opens the door check-in over the plan; a studio without places gets the door alone; with neither, the
/// tablet says there is nothing to check in to. Every one of them is shown inside the same lock.
class KioskRoute extends ConsumerWidget {
  const KioskRoute({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => KioskLock(
    // one lock owner above the switch: if each surface held its own, a change of the business's features while the
    // tablet is up would release the lock when the old surface goes, before (or without) the new one taking it
    child: switch (kioskTerminalOf(ref.watch(enabledFeaturesSyncProvider))) {
      KioskTerminal.places => const KioskScreen(),
      KioskTerminal.placesAndDoor => const _PlanWithDoor(),
      KioskTerminal.door => const SessionDoorScreen(),
      KioskTerminal.nothing => PopScope(
        canPop: false,
        child: Scaffold(
          body: EmptyState(
            key: const ValueKey('kiosk-nothing'),
            icon: Icons.tablet_mac_outlined,
            title: context.l10n.kioskNothingToCheckIn,
          ),
        ),
      ),
    },
  );
}

/// The floor plan untouched, with the door check-in one tap away in its corner. The plan is not rebuilt for this:
/// the button sits above it, so the plan's own taps, header and lockdown stay what they were.
class _PlanWithDoor extends StatefulWidget {
  const _PlanWithDoor();

  @override
  State<_PlanWithDoor> createState() => _PlanWithDoorState();
}

class _PlanWithDoorState extends State<_PlanWithDoor> {
  /// Whether the door covers the plan. Local to this tablet's screen: nothing else reads it.
  bool _door = false;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      // the plan stays mounted under the door, so its clock and live states keep running while the door is open
      const Positioned.fill(child: KioskScreen()),
      if (_door)
        Positioned.fill(
          child: SessionDoorScreen(
            onBackToPlan: () => setState(() => _door = false),
          ),
        )
      else
        Positioned(
          right: AppSpacing.lg,
          bottom: AppSpacing.lg,
          child: SafeArea(
            // a plain filled button, not a page's floating action: the plan's Scaffold is the kiosk's own
            child: FilledButton.icon(
              key: const ValueKey('kiosk-door-button'),
              onPressed: () => setState(() => _door = true),
              icon: const Icon(Icons.how_to_reg_outlined),
              label: Text(context.l10n.kioskDoorButton),
            ),
          ),
        ),
    ],
  );
}

/// The surfaces of the wall tablet, read by [KioskRoute] to pick its screen.
enum KioskTerminal {
  /// The live floor plan, where a badge checks in to a seat or a level. A business with places always gets this one,
  /// so a terminal that was on before sessions existed looks exactly as it did.
  places,

  /// The live floor plan, with the door check-in for sessions one tap away: a business with places and sessions.
  placesAndDoor,

  /// The door check-in alone: a studio that books sessions and no places.
  door,

  /// Neither places nor sessions are on: the tablet says there is nothing to check in to yet.
  nothing,
}

/// The terminal a business with the effective [features] shows. Places come first because the plan is the screen
/// every existing terminal was set up for; the door joins it only when sessions are on too.
@visibleForTesting
KioskTerminal kioskTerminalOf(Set<WorkspaceFeature> features) {
  final places = features.contains(WorkspaceFeature.placeBooking);
  final sessions = features.contains(WorkspaceFeature.sessions);
  return switch ((places, sessions)) {
    (true, false) => KioskTerminal.places,
    (true, true) => KioskTerminal.placesAndDoor,
    (false, true) => KioskTerminal.door,
    (false, false) => KioskTerminal.nothing,
  };
}

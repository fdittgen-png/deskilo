// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/i18n/format_controller.dart';
import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/l10n/lexicon.dart';
import '../../../../core/nfc/nfc_uid_reader.dart';
import '../../../../core/realtime/realtime_providers.dart';
import '../../../../core/scan/qr_scan_widget.dart';
import '../../../../core/settings/directory_windows.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/time/clock.dart';
import '../../../../core/time/work_hours.dart';
import '../../../../core/time/workspace_time.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/async_read_body.dart';
import '../../../../core/ui/empty_state.dart';
import '../../../../core/ui/inline_banner.dart';
import '../../../../core/ui/loading_view.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../events/providers/event_providers.dart';
import '../../../plan/domain/floor_plan.dart';
import '../../../plan/domain/level.dart';
import '../../../plan/presentation/seat_occupancy.dart';
import '../../../plan/presentation/widgets/level_chip_row.dart';
import '../../../plan/presentation/widgets/plan_canvas.dart';
import '../../../plan/presentation/widgets/seat_photos.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../../../profile/domain/profile.dart';
import '../../../reservations/domain/reservation.dart';
import '../../../reservations/domain/reservation_repository.dart'
    show KioskIdentity;
import '../../../reservations/domain/space_act.dart';
import '../../../reservations/presentation/booking_error_text.dart';
import '../../../reservations/presentation/booking_gate_scope.dart';
import '../../../reservations/presentation/widgets/booking_range_text.dart';
import '../../../reservations/providers/reservation_providers.dart';
import '../../../workspace/domain/booking_granularity.dart';
import '../../../workspace/domain/member.dart';
import '../../../workspace/domain/workspace_availability.dart';
import '../../../workspace/domain/workspace_feature.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../device_pin.dart';
import '../../domain/kiosk_act.dart';
import '../widgets/kiosk_act_sheet.dart';
import '../widgets/kiosk_success_card.dart';

/// Wall-mounted tablet mode (migration 0043): the ONLY screen a kiosk
/// account ever sees (the router locks it here). Shows the live floor
/// plan; tapping a seat offers check-in / reserve / check-out, each
/// completed by presenting a member badge — typed by a wedge barcode
/// scanner (they act as keyboards) or entered manually. The badge is sent
/// straight to the stateless kiosk_act RPC and never stored, so the
/// member is "signed out" the moment the operation finishes.
class KioskScreen extends ConsumerStatefulWidget {
  const KioskScreen({super.key});

  @override
  ConsumerState<KioskScreen> createState() => _KioskScreenState();
}

class _KioskScreenState extends ConsumerState<KioskScreen> {
  Timer? _minuteTick;
  String? _levelId;

  @override
  void initState() {
    super.initState();
    // Wall displays live forever — keep seat states following the clock.
    _minuteTick =
        Timer.periodic(_clockTick, (_) => setState(() {}));
    // Lockdown (field request): confirmed kiosk mode owns the pad —
    // hide the system bars and pin the app so nothing else can be
    // opened. Leaving kiosk mode = restarting the pad.
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
    unawaited(KioskDevicePin.pin());
  }

  @override
  void dispose() {
    _minuteTick?.cancel();
    unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    unawaited(KioskDevicePin.unpin());
    super.dispose();
  }

  /// Whether the workspace is closed TODAY (open weekdays + closure
  /// days) — surfaced up front on the kiosk instead of letting a full
  /// flow run into a server rejection at the very end (field report).
  ///
  /// #814 — ONE predicate: the same `isWorkspaceOpenOn` the plan, the
  /// hub and the booking gate read (this used to inline its own copy).
  bool _closedToday() {
    final now = ref.read(clockProvider).now();
    final open = ref.read(openWeekdaysProvider).value;
    if (open == null) return false;
    return !isWorkspaceOpenOn(
      WorkspaceTime.dateOf(now),
      open,
      ref.read(closureDaysProvider).value ?? const [],
    );
  }

  /// Whole-level path (0050): the same one-sheet flow, with the level
  /// as the booking target.
  Future<void> _onLevelTap(Level level) => _act(
        title: level.name,
        levelId: level.id,
      );

  /// The WHOLE flow (field report: "as few operations as possible"):
  /// one sheet — action preselected to Check in, the window derived
  /// from the settings, badge reader live — and the badge executes
  /// immediately. Happy path: tap the seat, present the badge. Done.
  Future<void> _act({
    required String title,
    String? seatId,
    String? levelId,
  }) async {
    final l10n = context.l10n;
    final workspace = ref.read(currentWorkspaceProvider).value;
    if (workspace == null) return;
    if (_closedToday()) {
      AppSnack.error(
        context,
        l10n.kioskClosedToday,
        replace: true,
      );
      return;
    }
    final request = await _askForBadge(title);
    if (request == null || !mounted) return;
    // The sheet's dispose stopped BOTH readers (NFC session + camera).

    final done = await _perform(
      workspace.id,
      request,
      title: title,
      seatId: seatId,
      levelId: levelId,
    );
    if (done == null) return;
    final (plan, identity) = done;
    final booksWindow = plan.booksWindow;
    if (!mounted) return;
    invalidateBookingData(ref);

    // The receipt: who, what, where, until when — self-dismissing, so
    // the next member finds a clean wall.
    final actionLabel = switch (plan.receipt) {
      KioskReceipt.reserveAndCheckIn => l10n.kioskReserveAndCheckIn,
      KioskReceipt.checkIn => l10n.kioskCheckIn,
      KioskReceipt.reserve => l10n.shellReserveButton,
      KioskReceipt.checkOut => l10n.kioskCheckOut,
    };
    // #616 — the member's own photo on the receipt: the visual
    // wrong-badge check, behind its own kiosk-family toggle.
    final showPhoto = ref
        .read(enabledFeaturesSyncProvider)
        .contains(WorkspaceFeature.kioskMemberPhotos);
    unawaited(showAppDialog<void>(
      context: context,
      builder: (_) => KioskSuccessCard(
        actionLabel: actionLabel,
        memberName: identity.name,
        avatarUserId: showPhoto ? identity.userId : null,
        // The photo is the one the member's profile names; the identity
        // only says whether there is one.
        avatarPath: identity.hasAvatar ? _photoPathOf(identity.userId) : null,
        targetName: title,
        rangeText: booksWindow
            ? bookingRangeText(context, appFormatOf(context), l10n, request.start, request.end)
            : null,
      ),
    ));
  }

  /// The one sheet of the flow: action, window and badge (#814 -- the gate
  /// the app's surfaces ask, asked at the wall too).
  Future<KioskActRequest?> _askForBadge(String title) async {
    final l10n = context.l10n;
    // #814 — the gate the app's surfaces ask, asked at the wall too.
    final gate = bookingGateOf(ref);
    final granularity = ref.read(bookingGranularityProvider).value ??
        BookingGranularity.flexible;
    return showKioskActSheet(
      context,
      targetName: title,
      granularity: granularity,
      now: ref.read(clockProvider).now(),
      reader: ref.read(nfcUidReaderProvider),
      nfcEnabled: ref
          .read(enabledFeaturesSyncProvider)
          .contains(WorkspaceFeature.nfcBadges),
      // Camera QR scanning (K3): the wall tablet reads the printed
      // badge with its camera — the injectable zxing seam keeps tests
      // camera-free.
      scanBuilder:
          qrScanSupported ? ref.read(qrScanWidgetBuilderProvider) : null,
      explainNoCamera: !qrScanSupported,
      refusalOf: gate == null
          ? null
          : (choice) => gate.refusalFor(
                start: choice.start,
                end: choice.end,
                walkUp: choice.action == SpaceAction.checkIn ||
                    choice.checkInNow,
              ),
      refusalTextOf: gate == null
          ? null
          : (refusal) => bookingRefusalText(
                l10n,
                refusal,
                policies: gate.policies,
                stepMinutes: granularity.stepMinutes,
              ),
    );
  }

  /// Identifies the badge and acts in one go; the plan it carried out and
  /// who acted, or null once the refusal has been told on the wall.
  Future<(KioskActPlan, KioskIdentity)?> _perform(
    String workspaceId,
    KioskActRequest request, {
    required String title,
    String? seatId,
    String? levelId,
  }) async {
    final l10n = context.l10n;
    // A reservation made standing at the kiosk can start checked in —
    // one badge presentation covers both.
    final plan = kioskActPlan(request.action, checkInNow: request.checkInNow);
    final effective = plan.action;
    final booksWindow = plan.booksWindow;

    // Identify + act in one go: the badge IS the confirmation. The
    // success card below names WHO acted — the wrong-badge guard
    // without an extra mandatory tap.
    final KioskIdentity identity;
    try {
      identity =
          await ref.read(reservationRepositoryProvider).kioskIdentify(
                workspaceId: workspaceId,
                badgeToken: request.badgeToken,
              );
      // #970 — demo mode blurs the name the badge resolved to.
      await ref.read(reservationRepositoryProvider).kioskAct(
            workspaceId: workspaceId,
            badgeToken: request.badgeToken,
            action: effective.wireName,
            seatId: seatId,
            levelId: levelId,
            startsAt: booksWindow ? request.start : null,
            endsAt: booksWindow ? request.end : null,
          );
    } on Object catch (e, st) {
      debugPrint('kiosk act failed: $e\n$st');
      TraceLogger.instance
          .error('kiosk', 'kiosk act failed', error: e, stackTrace: st);
      if (!mounted) return null;
      // #430: bookingErrorText is THE mapper; kiosk cases stay.
      var message = switch (e is ReservationRefused ? e.refusal.kind : null) {
        ReservationRefusalKind.badgeRejected => l10n.kioskBadgeRejected,
        ReservationRefusalKind.notCheckedIn => l10n.kioskNotCheckedIn,
        _ => bookingErrorText(l10n, e, l10n.workspaceGenericError),
      };
      // #622 — an occupancy refusal NAMES the holder and points to the
      // app: the wall device cannot write messages as the member, but
      // the member's own phone can.
      if (isBlockedByOtherError(e)) {
        final holder = _blockingHolderName(
          seatId: seatId,
          levelId: levelId,
          start: request.start,
          end: request.end,
        );
        if (holder != null) {
          message = '$message\n'
              '${l10n.kioskBlockedContactHint(holder)}';
        }
      }
      AppSnack.error(context, message, replace: true);
      return null;
    }
    return (plan, identity);
  }

  /// The member whose reservation blocks the requested window on the
  /// tapped seat/level, resolved CLIENT-SIDE from the day's
  /// reservations (#622) — null when nothing matches or has no name.
  String? _blockingHolderName({
    String? seatId,
    String? levelId,
    required DateTime start,
    required DateTime end,
  }) {
    final now = ref.read(clockProvider).now();
    final reservations =
        ref.read(reservationsForDayProvider(
            dayKeyOf(ref.read(businessDateOfProvider)(now)))).value ??
            const <Reservation>[];
    final blocking = blockingReservation(
      reservations,
      seatId: seatId,
      levelId: levelId,
      start: start,
      end: end,
    );
    if (blocking == null) return null;
    final names = ref.read(memberNamesProvider).value ?? const {};
    final name = names[blocking.memberId] ?? '';
    return name.isEmpty ? null : name;
  }

  /// What a shell would arm, armed here; the badge flow's inputs kept warm.
  void _watchAmbient() {
    // #430: no shell on kiosk devices — arm realtime here.
    ref.watch(realtimeInvalidatorProvider(RealtimeTarget.workspace));
    // #446: same out-of-shell rule for the ambient working day — the
    // walk-up windows this screen books derive from it.
    WorkHours.install(ref.watch(workHoursProvider).value);
    // #1277 — same out-of-shell rule for the workspace's own words: a
    // kiosk that calls a seat «une place» must say so on its own route.
    Lexicon.install(ref.watch(lexiconProvider).value);
    // #814 — the gate reads the policies synchronously at badge time.
    ref
      ..watch(bookingPoliciesProvider)
    // #519 — keep the granularity warm: the period step reads it
    // synchronously when a seat is tapped.
      ..watch(bookingGranularityProvider)
    // Closed-day inputs: WATCH so the banner appears once they load
    // (and flips at midnight with the minute tick).
      ..watch(openWeekdaysProvider)
      ..watch(closureDaysProvider);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    _watchAmbient();
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final levels = ref.watch(levelsProvider).value;
    if (levels == null) {
      return const Scaffold(body: LoadingView());
    }
    if (levels.isEmpty) {
      return Scaffold(
        body: EmptyState(
          icon: Icons.map_outlined,
          title: l10n.planNoLevels,
        ),
      );
    }
    final level =
        levels.where((l) => l.id == _levelId).firstOrNull ?? levels.first;
    final planAsync = ref.watch(floorPlanProvider(level.id));
    final wall = _wallInputs();

    // canPop:false — the back button/gesture never leaves kiosk mode.
    return PopScope(
      canPop: false,
      child: Scaffold(
        body: SafeArea(
          child: Column(
          children: [
            _header(workspace?.name ?? '', levels, level),
            // Closed today (open weekdays / closure days): said UP FRONT.
            if (_closedToday())
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                ),
                child: InlineBanner(
                  key: const ValueKey('kiosk-closed-banner'),
                  icon: Icons.event_busy_outlined,
                  text: l10n.kioskClosedToday,
                ),
              ),
            // #3884 — bookings this version cannot read are not on the wall.
            const UnreadableRowsNotice(areas: [reservationsArea]),
            Expanded(
              child: switch (planAsync) {
                AsyncData(value: final plan) =>
                  _planView(plan, level, workspace?.deskOpacity, wall),
                AsyncError(:final error) => ReadFailureBanner(
                  error: error,
                  onRetry: () => ref.invalidate(floorPlanProvider(level.id)),
                ),
                _ => const LoadingView(),
              },
            ),
            ],
          ),
        ),
      ),
    );
  }

  /// ONE header row (field report: three stacked rows — title, level
  /// chips, "This level" — ate a third of a small wall tablet). Title,
  /// chips, the level button and the hint share a single 48dp line; the
  /// plan gets the rest.
  Widget _header(String workspaceName, List<Level> levels, Level level) {
    final l10n = context.l10n;
    return Padding(
              padding: const EdgeInsets.only(
                  left: AppSpacing.lg, top: AppSpacing.sm, right: AppSpacing.lg),
              child: Row(
                children: [
                  Icon(
                    Icons.tablet_mac_outlined,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      workspaceName,
                      key: const ValueKey('kiosk-title'),
                      style: Theme.of(context).textTheme.titleLarge,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  // Scrolls when tight; renders nothing with one level.
                  Expanded(
                    flex: 2,
                    child: LevelChipRow(
                      key: const ValueKey('kiosk-level-chip-row'),
                      levels: levels,
                      selectedLevelId: level.id,
                      onSelected: (id) => setState(() => _levelId = id),
                    ),
                  ),
                  // Whole-level booking at the wall (0050): tap → pick
                  // the action → authenticate with the RFID/NFC card, a
                  // scanned badge, or the typed code — like a seat.
                  if (level.bookableAsWhole &&
                      ref
                          .watch(enabledFeaturesSyncProvider)
                          .contains(WorkspaceFeature.levelBooking))
                    Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.md),
                      child: OutlinedButton.icon(
                        key: const ValueKey('kiosk-level-button'),
                        onPressed: () => _onLevelTap(level),
                        icon: const Icon(Icons.layers_outlined),
                        label: Text(l10n.kioskLevelButton),
                      ),
                    ),
                  Flexible(
                    child: Text(
                      l10n.kioskTapHint,
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
            );
  }

  /// The wall plan's other inputs; (#618) photos follow the receipt's toggle.
  _WallInputs _wallInputs() {
    final now = ref.read(clockProvider).now();
    return (
      now: now,
      reservations:
          ref.watch(reservationsForDayProvider(
              dayKeyOf(ref.watch(businessDateOfProvider)(now)))).value ??
              const <Reservation>[],
      names: ref.watch(memberNamesProvider).value ?? const {},
      photosOn: ref
          .watch(enabledFeaturesSyncProvider)
          .contains(WorkspaceFeature.kioskMemberPhotos),
      memberUserIds: {
        for (final m in ref.watch(workspaceMembersProvider).value ?? <Member>[])
          m.id: m.userId,
      },
      memberProfiles:
          ref.watch(memberProfilesProvider).value ?? const <String, Profile>{},
    );
  }

  /// The photo [userId]'s profile names, from the wall's member profiles.
  String? _photoPathOf(String userId) {
    final profiles = ref.read(memberProfilesProvider).value;
    return profiles == null ? null : profiles[userId]?.avatarPath;
  }

  /// #618 — the seats whose current occupant shows a profile photo, with
  /// the photo's path.
  Map<String, String> _seatPhotoPaths(FloorPlan plan, _WallInputs wall) => {
        for (final seat in plan.seats)
          if (occupantOnSeat(
                plan: plan,
                seat: seat,
                reservations: wall.reservations,
                from: wall.now,
              )?.memberId
              case final memberId?)
            if (wall.memberUserIds[memberId] case final userId?)
              if (wall.memberProfiles[userId]?.avatarPath
                  case final path? when path.isNotEmpty)
                seat.id: path,
      };

  /// The live wall plan of [level].
  Widget _planView(
      FloorPlan plan, Level level, int? deskOpacity, _WallInputs wall) {
    final (now, reservations, names) = (wall.now, wall.reservations, wall.names);
    return SeatPhotoLoader(
                  seatPhotoPaths:
                      !wall.photosOn ? const {} : _seatPhotoPaths(plan, wall),
                  builder: (context, seatPhotos) => PlanCanvas(
                    officePalette: ref.watch(workspaceOfficePaletteProvider),
                    seatPhotos: seatPhotos,
                    singleRoomByLevel: namesSingleRoomsByLevel(ref),
                    paintKey: const ValueKey('kiosk-plan-canvas'),
                    plan: plan,
                    // Live "now" occupancy — a wall display's one job.
                    seatStates: seatStatesFor(
                      plan: plan,
                      reservations: reservations,
                      myMemberId: null,
                      from: now,
                    ),
                    // #575 — the wall display answers the same glance:
                    // served / running / still ahead today.
                    seatDayPhases: seatDayPhasesFor(
                      plan: plan,
                      reservations: reservations,
                      at: now,
                    ),
                    seatLabels: {
                      for (final seat in plan.seats)
                        seat.id: occupantLabelFor(
                          plan: plan,
                          seat: seat,
                          reservations: reservations,
                          names: names,
                          from: now,
                        ),
                    },
                    // #462: whole-space bookings mark the room/table
                    // itself on the wall display too.
                    spaceOverlays: spaceOverlaysFor(
                      plan: plan,
                      reservations: reservations,
                      names: names,
                      myMemberId: null,
                      from: now,
                    ),
                    onlineSeatIds: onlineSeatIdsFor(
                      plan: plan,
                      reservations: reservations,
                      members: ref.watch(workspaceMembersProvider).value ??
                          const [],
                      profiles: ref.watch(memberProfilesProvider).value ??
                          const {},
                      window: (from: now, to: null, now: now),
                      onlineWindow: ref.watch(directoryWindowsProvider).onlineWindow,
                    ),
                    deskOpacity: (deskOpacity ?? 100) / 100,
                    background:
                        ref.watch(levelBackgroundProvider(level.id)).value,
                    images: {
                      for (final image in plan.images.where(isPhotoImage))
                        // Single watch per image (perf audit): the double watch
                        // subscribed twice per image on every rebuild.
                        image.id: ?ref.watch(planImageProvider(image.id)).value,
                    },
                    onSeatTap: (s) => _act(title: s.name, seatId: s.id),
                  ),
                );
  }
}

typedef _WallInputs = ({
  DateTime now,
  List<Reservation> reservations,
  Map<String, String> names,
  bool photosOn,
  Map<String, String> memberUserIds,
  Map<String, Profile> memberProfiles,
});

/// A wall display redraws the seat states once a minute, following the clock.
const Duration _clockTick = Duration(minutes: 1);

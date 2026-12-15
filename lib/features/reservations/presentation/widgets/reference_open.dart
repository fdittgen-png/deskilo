// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/l10n/context_l10n.dart';
import '../../../../core/trace/trace_logger.dart';
import '../../../../core/ui/app_snack.dart';
import '../../../../core/ui/open_modal.dart';
import '../../../../core/ui/prepare_modal.dart';
import '../../../workspace/providers/workspace_providers.dart';
import '../../../plan/domain/desk.dart';
import '../../../plan/domain/floor_plan.dart';
import '../../../plan/domain/level.dart';
import '../../../plan/domain/office.dart';
import '../../../plan/domain/seat.dart';
import '../../../plan/providers/floor_plan_providers.dart';
import '../../domain/reservation.dart';
import '../../domain/reservation_repository.dart' show ReservationUnreadable;
import '../../domain/space_bookability.dart';
import '../../domain/space_code.dart';
import '../../providers/reservation_providers.dart';
import '../space_subjects.dart';
import 'reservation_detail_sheet.dart';
import 'space_scan.dart';

/// Resolves a space id against the current floor plans — the same walk
/// the QR scan performs, shared so message references (#523) and any
/// future deep link open spaces one way. Returns null when the space
/// no longer exists (deleted since the reference was written).
Future<ResolvedSpace?> resolveSpaceById(
  WidgetRef ref,
  SpaceKind kind,
  String id,
) async {
  final levels = await ref.read(levelsProvider.future);
  if (!ref.context.mounted) return null;
  if (kind == SpaceKind.level) {
    final level = levels.where((l) => l.id == id).firstOrNull;
    if (level == null) return null;
    return (level: level, office: null, desk: null, seat: null, plan: null);
  }
  final plans = await Future.wait([
    for (final candidate in levels)
      ref
          .read(floorPlanProvider(candidate.id).future)
          .then<({Level level, FloorPlan plan})?>(
            (p) => (level: candidate, plan: p),
            onError: (_, _) => null,
          ),
  ]);
  for (final entry in plans.whereType<({Level level, FloorPlan plan})>()) {
    final p = entry.plan;
    Office? office;
    Desk? desk;
    Seat? seat;
    switch (kind) {
      case SpaceKind.office:
        office = p.offices.where((o) => o.id == id).firstOrNull;
      case SpaceKind.desk:
        desk = p.desks.where((d) => d.id == id).firstOrNull;
      case SpaceKind.seat:
        seat = p.seats.where((s) => s.id == id).firstOrNull;
        desk = seat == null
            ? null
            : p.desks.where((d) => d.id == seat!.deskId).firstOrNull;
      case SpaceKind.level:
        break;
    }
    if (office != null || desk != null || seat != null) {
      office ??= p.offices.where((o) => o.id == desk?.officeId).firstOrNull;
      return (
        level: entry.level,
        office: office,
        desk: desk,
        seat: seat,
        plan: p,
      );
    }
  }
  return null;
}

/// Opens the booking sheet for a referenced SPACE — tapping a
/// `[space:…]` link in a message. A vanished space reports like a
/// stale QR card instead of crashing.
Future<void> openSpaceById(
  BuildContext context,
  WidgetRef ref, {
  required SpaceKind kind,
  required String id,
}) async {
  await _openReference<ResolvedSpace>(
    context, ref, (kind, id),
    read: () => resolveSpaceById(ref, kind, id),
    present: (resolved) => _presentSpace(context, ref, kind, resolved),
  );
}

Future<void> _presentSpace(BuildContext context, WidgetRef ref, SpaceKind kind, ResolvedSpace? resolved) async {
  final l10n = context.l10n;
  if (!context.mounted) return;
  if (resolved == null) {
    AppSnack.error(
      context,
      l10n.spaceScanUnknown,
    );
    return;
  }
  await showSpaceSheet(
    context,
    kind: kind,
    space: resolved,
    // #687 — the same roster every other whole-space path
    // offers. Without it, a space reached by REFERENCE could only be
    // booked for yourself while the same room double-tapped on the
    // plan could be assigned.
    members: spaceAssignmentCandidates(ref),
  );
}

/// Opens the detail sheet of a referenced RESERVATION — tapping a
/// `[res:…]` link in a message. Resolves live by id, so the sheet
/// always shows the reservation's CURRENT state (moved, checked in,
/// cancelled-and-gone).
Future<void> openReservationById(
  BuildContext context,
  WidgetRef ref,
  String reservationId,
) async {
  await _openReference<Reservation>(
    context, ref, (#reservation, reservationId),
    read: () => ref.read(reservationRepositoryProvider).fetchById(reservationId),
    present: (reservation) async {
      if (reservation == null) {
        AppSnack.error(context, context.l10n.noteRefGone);
        return;
      }
      await showReservationDetail(context, ref, reservation);
    },
  );
}

Future<void> _openReference<T>(
  BuildContext context,
  WidgetRef ref,
  Object target, {
  required Future<T?> Function() read,
  required Future<void> Function(T?) present,
}) {
  // A cold deep link can finish loading the initial workspace mid-read.
  // Its future stays the same. Switching workspace replaces that future.
  final workspace = ref.read(currentWorkspaceProvider.future)..ignore();
  final l10n = context.l10n;
  bool current() => ref.context.mounted && identical(ref.read(currentWorkspaceProvider.future), workspace);
  return runModalAction(context, (workspace, target), () async {
    while (context.mounted && current()) {
      final (T?,)? result;
      try {
        result = await prepareModal<T?>(
          context,
          read: read,
          stillCurrent: current,
          loadingLabel: l10n.myReservationsLoadingMore,
        );
      } on ReservationUnreadable catch (error, stack) {
        TraceLogger.instance.log(TraceLevel.info, 'reservations', 'reference unreadable', error: error, stackTrace: stack);
        if (context.mounted && current()) AppSnack.error(context, l10n.reservationUnreadable);
        return;
      } on Object catch (error, stack) {
        TraceLogger.instance.error('reservations', 'reference read failed', error: error, stackTrace: stack);
        if (!context.mounted || !current()) return;
        // Keep the deep-link host alive until the user decides whether to retry.
        final retry = await showAppDialog<bool>(
          context: context,
          builder: (dialog) => AlertDialog(
            content: Text(l10n.workspaceGenericError),
            actions: [
              TextButton(
                key: const ValueKey('reference-read-cancel'),
                onPressed: () => Navigator.of(dialog).pop(false),
                child: Text(MaterialLocalizations.of(dialog).cancelButtonLabel),
              ),
              FilledButton(
                key: const ValueKey('reference-read-retry'),
                onPressed: () => Navigator.of(dialog).pop(true),
                child: Text(l10n.commonRetry),
              ),
            ],
          ),
        );
        if (retry != true) return;
        continue;
      }
      if (result != null && context.mounted && current()) await present(result.$1);
      return;
    }
  });
}

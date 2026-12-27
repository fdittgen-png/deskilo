// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'desk.dart';
import 'floor_plan.dart';
import 'floor_sites.dart';
import 'grid_geometry.dart';
import 'level.dart';
import 'office.dart';
import 'seat.dart';
import 'seat_context.dart';

// what the repository answers with, for those who stand in for it
export 'floor_sites.dart' show FloorSiteSpan, FloorSites;

/// Pure-Dart floor-plan boundary. Writes are owner-only (enforced by RLS;
/// the UI additionally hides editor affordances from non-owners).
abstract class FloorPlanRepository {
  /// Drops every locally cached plan read (#572) — called when what RLS
  /// lets this user see may have CHANGED (membership approved), so the
  /// next fetch is network-true instead of a replay of the old horizon.
  Future<void> invalidateCache();

  Future<List<Level>> fetchLevels(String workspaceId);
  Future<Level> createLevel(String workspaceId, String name, int sortOrder);
  Future<void> renameLevel(String levelId, String name);

  /// The site a floor belongs to from the day [from] on, today when it is not given; null for the default site.
  Future<void> setLevelSite(String levelId, String? siteId, {DateTime? from});

  /// The sites the floors of the business had, for whoever sets them.
  Future<FloorSites> fetchFloorSites(String workspaceId);

  /// Owner-only (0050): mark a level bookable as a whole and price it per
  /// half-day (cents, >= 0).
  Future<void> setLevelBooking(
    String levelId, {
    required bool bookableAsWhole,
    required int priceCents,
  });
  Future<void> deleteLevel(String levelId);

  /// #2010 — persists a new level order in ONE command: [orderedLevelIds]
  /// is the whole permutation (index becomes sort_order) and [expected] is
  /// the order it was made from. A stale [expected] is a conflict and a
  /// list that is not a permutation is refused; neither writes anything.
  Future<LevelReorderOutcome> reorderLevels(
    String workspaceId,
    List<String> orderedLevelIds, {
    required List<String> expected,
  });

  /// Owner-only: set a level's background image (0036) — uploads [bytes]
  /// to the floor-plans bucket at `<workspaceId>/<levelId>` and records
  /// the path. [contentType] is the image MIME (e.g. image/png).
  Future<void> setLevelBackground(
    String workspaceId,
    String levelId, {
    required Uint8List bytes,
    required String contentType,
  });

  /// Owner-only: remove a level's background image and its stored object.
  Future<void> clearLevelBackground(String workspaceId, String levelId);

  /// The level's background image bytes (0036), or null when none is set
  /// or it can't be fetched. Cached by the provider that decodes it.
  Future<Uint8List?> fetchLevelBackground(String workspaceId, String levelId);

  // ── illustration images (0037) ──

  /// Owner-only: place a new illustration image on [levelId] at [rect];
  /// uploads [bytes] to the floor-plans bucket. Returns the created row.
  ///
  /// [imageId] is the operation's identity (#2012): a retry with the same
  /// id after a failed or lost answer converges on ONE image, never a
  /// second row.
  Future<PlanImage> createPlanImage({
    required String workspaceId,
    required String levelId,
    required GridRect rect,
    required Uint8List bytes,
    required String contentType,
    String? imageId,
  });

  /// Owner-only: draw a [kind] symbol (wall, door, table …) on [levelId] at
  /// [rect]; no object is stored. [imageId] keeps a retry to one row.
  Future<PlanImage> createPlanDecor({
    required String workspaceId,
    required String levelId,
    required GridRect rect,
    required PlanDecorKind kind,
    String? imageId,
  });

  /// Owner-only: turn a symbol to [quarterTurns] (0..3).
  Future<void> setPlanDecorTurns(String imageId, int quarterTurns);

  /// Owner-only: move/resize an illustration image.
  Future<void> updatePlanImageRect(String imageId, GridRect rect);

  /// Owner-only: remove an illustration image and its stored object.
  Future<void> deletePlanImage(String imageId);

  /// The image's bytes (0037), or null when it can't be fetched. Cached
  /// by the provider that decodes it.
  Future<Uint8List?> fetchPlanImageBytes(String imageId);

  /// seat/office id → display name across the whole workspace (calendar and
  /// event lists label bookings without loading every level's plan).
  Future<Map<String, String>> fetchTargetNames(String workspaceId);

  /// seat/desk/office id → the id of the level it stands on, across the
  /// whole workspace, so a list of bookings can be narrowed to one level.
  Future<Map<String, String>> fetchTargetLevels(String workspaceId);

  /// Resolves where [seatId] lives (#182): level · office · desk · seat
  /// names for the reservation detail sheet. Null when the seat (or any
  /// link of its chain) no longer exists.
  Future<SeatContext?> fetchSeatContext(String seatId);

  /// [fetchSeatContext] for a whole-office reservation: level + office
  /// names only ([SeatContext.deskName]/[SeatContext.seatName] null).
  Future<SeatContext?> fetchOfficeContext(String officeId);

  Future<FloorPlan> fetchPlan(String levelId);

  Future<Office> createOffice({
    required String workspaceId,
    required String levelId,
    required String name,
    required int color,
    required bool bookableAsWhole,
    required GridRect rect,
  });
  Future<void> updateOffice(Office office);
  Future<void> deleteOffice(String officeId);

  Future<Desk> createDesk({
    required String workspaceId,
    required String officeId,
    required String name,
    required GridRect rect,
  });
  Future<void> updateDesk(Desk desk);
  Future<void> deleteDesk(String deskId);

  Future<Seat> createSeat({
    required String workspaceId,
    required String deskId,
    required String name,
    required int x,
    required int y,
    required SeatOrientation orientation,
  });
  Future<void> updateSeat(Seat seat);
  Future<void> deleteSeat(String seatId);

  /// Sets or clears the seat's maintenance block (#161). [from] set with
  /// [to] null blocks open-endedly; both null makes the seat reservable
  /// again. Permission (owner, or admin with the adminSeatBlocking
  /// feature) is enforced server-side by the set_seat_block RPC.
  Future<void> setSeatBlock(String seatId, {DateTime? from, DateTime? to});

  /// #585 — the seat carrying NFC tag [uid] (normalized lowercase hex)
  /// in [workspaceId], or null when the tag is linked to no chair.
  Future<String?> seatIdForNfcUid(String workspaceId, String uid);
}

/// #2010 — what a level reorder did: saved whole, or nothing.
enum LevelReorderOutcome {
  saved,

  /// The levels moved since the editor read them.
  conflict,

  /// Not a permutation of the workspace's levels.
  refused;

  bool get isSaved => this == saved;

  static LevelReorderOutcome fromJson(Object? json) =>
      switch (json is Map ? json['status'] : null) {
        'saved' => saved,
        'conflict' => conflict,
        _ => refused,
      };
}

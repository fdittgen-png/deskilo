// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:meta/meta.dart';
import '../../plan/domain/floor_plan_rules.dart';
import '../../plan/domain/grid_geometry.dart';
import 'configuration_refusal.dart';
import 'workspace_xml.dart';

/// The exact message the `import_floor_plan` RPC (migration 0023) raises
/// when the workspace already has reservation rows. Reservations reference
/// seats (0005, on delete RESTRICT) and billing counts them, so v1 only
/// imports into reservation-free workspaces. The UI maps this to its own
/// localized explanation instead of the generic error.
const String kWorkspaceHasReservationsError = 'workspace has reservations';

/// jsonb keys of the `import_floor_plan_v2` payload (migration 0027,
/// shape-compatible with 0023's `import_floor_plan`). The plan mirrors
/// the XML schema (#164/#180): an array of levels, each nesting
/// offices[desks[seats[amenities, accessories]]] — no ids, import
/// regenerates them. A seat's `accessories` are catalog NAMES; the
/// catalog itself travels as the separate `p_accessories` array.
@visibleForTesting
abstract final class WorkspaceImportPlanKeys {
  static const String name = 'name';
  static const String sortOrder = 'sort_order';
  static const String offices = 'offices';
  static const String color = 'color';
  static const String bookableAsWhole = 'bookable_as_whole';
  static const String x = 'x';
  static const String y = 'y';
  static const String w = 'w';
  static const String h = 'h';
  static const String desks = 'desks';
  static const String seats = 'seats';
  static const String orientation = 'orientation';
  static const String chair = 'chair';
  static const String amenities = 'amenities';
  static const String blockedFrom = 'blocked_from';
  static const String blockedTo = 'blocked_to';

  // v2 (#180): per-seat catalog references + the p_accessories entries.
  static const String accessories = 'accessories';
  static const String supplementCents = 'supplement_cents';
  static const String active = 'active';

  // v3 (#916): prices, whole-booking, the level's site, seat tags and the
  // accessory's VAT rate — every one by name/label, resolved by
  // import_floor_plan_v3 (migration 0177).
  static const String priceCents = 'price_cents';
  static const String site = 'site';
  static const String nfcUid = 'nfc_uid';
  static const String vatRate = 'vat_rate';

  // v5 (#3074): the level's drawn symbols, written by import_floor_plan_v3
  // (migration 0624) into plan_images.
  static const String decor = 'decor';
  static const String kind = 'kind';
  static const String quarterTurns = 'quarter_turns';

  // v4 (#2860): the kind of place, read by import_floor_plan_v3 since 0538.
  static const String resourceKind = 'resource_kind';
  static const String capacity = 'capacity';
  static const String parkingKind = 'parking_kind';
  static const String slotMinutes = 'slot_minutes';
  static const String areaKind = 'area_kind';
}

/// Owner-only import boundary (#165). Separate from [WorkspaceRepository]
/// so the shared test fake keeps compiling untouched; Supabase impl in
/// data/, fakes in the import tests.
abstract interface class WorkspaceImportRepository {
  /// Transactionally replaces the workspace's floor plan with the parsed
  /// file's levels and upserts its accessory catalog via the
  /// `import_floor_plan_v3` RPC (migration 0177, v2's shape plus the
  /// #916 attributes). Throws the backend's
  /// [kWorkspaceHasReservationsError] when any reservation exists.
  Future<void> importFloorPlan(String workspaceId, WorkspaceXmlData data);

  /// The workspace's configuration tree (#916, migration 0177): every
  /// configuration domain beyond settings and plan, ids left out,
  /// references by name. Owner-only.
  Future<Map<String, Object?>> exportConfiguration(String workspaceId);

  /// Applies a configuration tree (#916). Unlike the floor plan this is
  /// never refused over reservations — nothing transactional is
  /// touched. Owner-only. #4028 — answers what it left out: prices from
  /// another currency, tax rates from another country.
  Future<List<ConfigurationRefusal>> importConfiguration(
      String workspaceId, Map<String, Object?> configuration);

  /// What [importConfiguration] would leave out of the same tree, without
  /// changing anything. Owner-only.
  Future<List<ConfigurationRefusal>> previewConfiguration(
      String workspaceId, Map<String, Object?> configuration);
}

/// Converts the parsed floor plan to the `p_plan` jsonb payload of
/// `import_floor_plan_v2` (also the exact `import_floor_plan` v1 shape
/// plus the seats' `accessories` name arrays). Pure so unit tests can
/// round-trip it against the codec.
List<Map<String, Object?>> workspaceXmlPlanToJson(
  List<WorkspaceXmlLevel> levels,
) {
  return [
    for (final level in levels)
      {
        WorkspaceImportPlanKeys.name: level.name,
        WorkspaceImportPlanKeys.sortOrder: level.sortOrder,
        WorkspaceImportPlanKeys.priceCents: level.priceCents,
        WorkspaceImportPlanKeys.bookableAsWhole: level.bookableAsWhole,
        if (level.site.isNotEmpty) WorkspaceImportPlanKeys.site: level.site,
        if (level.decor.isNotEmpty)
          WorkspaceImportPlanKeys.decor: [
            for (final d in level.decor)
              {
                WorkspaceImportPlanKeys.kind: d.kind,
                WorkspaceImportPlanKeys.x: d.rect.x,
                WorkspaceImportPlanKeys.y: d.rect.y,
                WorkspaceImportPlanKeys.w: d.rect.w,
                WorkspaceImportPlanKeys.h: d.rect.h,
                WorkspaceImportPlanKeys.quarterTurns: d.quarterTurns,
              },
          ],
        WorkspaceImportPlanKeys.offices: [
          for (final office in level.offices)
            {
              WorkspaceImportPlanKeys.name: office.name,
              WorkspaceImportPlanKeys.color: office.color,
              WorkspaceImportPlanKeys.bookableAsWhole: office.bookableAsWhole,
              WorkspaceImportPlanKeys.x: office.rect.x,
              WorkspaceImportPlanKeys.y: office.rect.y,
              WorkspaceImportPlanKeys.w: office.rect.w,
              WorkspaceImportPlanKeys.h: office.rect.h,
              WorkspaceImportPlanKeys.priceCents: office.priceCents,
              WorkspaceImportPlanKeys.areaKind: office.areaKind,
              WorkspaceImportPlanKeys.desks: [
                for (final desk in office.desks)
                  {
                    WorkspaceImportPlanKeys.name: desk.name,
                    WorkspaceImportPlanKeys.x: desk.rect.x,
                    WorkspaceImportPlanKeys.y: desk.rect.y,
                    WorkspaceImportPlanKeys.w: desk.rect.w,
                    WorkspaceImportPlanKeys.h: desk.rect.h,
                    WorkspaceImportPlanKeys.priceCents: desk.priceCents,
                    WorkspaceImportPlanKeys.bookableAsWhole:
                        desk.bookableAsWhole,
                    WorkspaceImportPlanKeys.seats: [
                      for (final seat in desk.seats)
                        {
                          WorkspaceImportPlanKeys.name: seat.name,
                          WorkspaceImportPlanKeys.x: seat.x,
                          WorkspaceImportPlanKeys.y: seat.y,
                          WorkspaceImportPlanKeys.orientation:
                              seat.orientation.name,
                          WorkspaceImportPlanKeys.chair: seat.chair,
                          WorkspaceImportPlanKeys.amenities: seat.amenities,
                          WorkspaceImportPlanKeys.accessories:
                              seat.accessoryNames,
                          WorkspaceImportPlanKeys.blockedFrom: seat.blockedFrom
                              ?.toUtc()
                              .toIso8601String(),
                          WorkspaceImportPlanKeys.blockedTo:
                              seat.blockedTo?.toUtc().toIso8601String(),
                          if (seat.nfcUid.isNotEmpty)
                            WorkspaceImportPlanKeys.nfcUid: seat.nfcUid,
                          WorkspaceImportPlanKeys.resourceKind:
                              seat.resourceKind.name,
                          WorkspaceImportPlanKeys.capacity: seat.capacity,
                          WorkspaceImportPlanKeys.parkingKind:
                              seat.parkingKind?.name,
                          WorkspaceImportPlanKeys.slotMinutes:
                              seat.slotMinutes,
                        },
                    ],
                  },
              ],
            },
        ],
      },
  ];
}

/// Converts the parsed accessory catalog to the `p_accessories` jsonb
/// payload of `import_floor_plan_v2` (migration 0027). A v1 file has an
/// empty catalog → empty array → the RPC behaves exactly like the v1
/// import. Pure so unit tests can round-trip it against the codec.
List<Map<String, Object?>> workspaceXmlAccessoriesToJson(
  List<WorkspaceXmlAccessory> accessories,
) {
  return [
    for (final accessory in accessories)
      {
        WorkspaceImportPlanKeys.name: accessory.name,
        WorkspaceImportPlanKeys.supplementCents: accessory.supplementCents,
        WorkspaceImportPlanKeys.active: accessory.active,
        WorkspaceImportPlanKeys.sortOrder: accessory.sortOrder,
        if (accessory.vatRate.isNotEmpty)
          WorkspaceImportPlanKeys.vatRate: accessory.vatRate,
      },
  ];
}

/// Simple counts for the confirm-dialog summary ("2 levels, 3 offices,
/// 8 desks, 14 seats" + "3 accessories", #180).
({int levels, int offices, int desks, int seats, int accessories})
    workspaceXmlPlanCounts(WorkspaceXmlData data) {
  var offices = 0;
  var desks = 0;
  var seats = 0;
  for (final level in data.levels) {
    offices += level.offices.length;
    for (final office in level.offices) {
      desks += office.desks.length;
      for (final desk in office.desks) {
        seats += desk.seats.length;
      }
    }
  }
  return (
    levels: data.levels.length,
    offices: offices,
    desks: desks,
    seats: seats,
    accessories: data.accessories.length,
  );
}

/// Runs the editor's placement rules (spec §10, floor_plan_rules.dart)
/// over a parsed file BEFORE the preview: overlapping offices/desks/seats
/// and out-of-parent geometry are rejected client-side with one localized
/// message; [detail] names the offending item for the trace log only.
///
/// The parsed structure carries no ids, so the rules run on geometry
/// alone: each item against the rects already placed in its scope.
({PlacementProblem problem, String detail})? validateWorkspaceXmlPlan(
  WorkspaceXmlData data,
) {
  for (final level in data.levels) {
    final placedOffices = <GridRect>[];
    // Desks are checked against ALL desks placed on the level so far —
    // the same sibling scope the editor uses (floor_plan_rules.dart).
    final placedLevelDesks = <GridRect>[];
    for (final office in level.offices) {
      final officeProblem = validateOfficeRect(office.rect, placedOffices);
      if (officeProblem != null) {
        return (
          problem: officeProblem,
          detail: 'office "${office.name}" on level "${level.name}"',
        );
      }
      placedOffices.add(office.rect);
      for (final desk in office.desks) {
        final deskProblem =
            validateDeskRect(desk.rect, office.rect, placedLevelDesks);
        if (deskProblem != null) {
          return (
            problem: deskProblem,
            detail: 'desk "${desk.name}" in office "${office.name}"',
          );
        }
        placedLevelDesks.add(desk.rect);
        final seatProblem = _validateXmlSeats(desk);
        if (seatProblem != null) return seatProblem;
      }
    }
  }
  return null;
}

/// The seat rule over one desk's seats, each against the footprints of the
/// seats placed before it on the same desk.
({PlacementProblem problem, String detail})? _validateXmlSeats(
  WorkspaceXmlDesk desk,
) {
  final placedSeats = <GridRect>[];
  for (final seat in desk.seats) {
    final footprint = seat.footprint;
    final seatProblem = validateSeatRect(footprint, desk.rect, placedSeats);
    if (seatProblem != null) {
      return (
        problem: seatProblem,
        detail: 'seat "${seat.name}" on desk "${desk.name}"',
      );
    }
    placedSeats.add(footprint);
  }
  return null;
}

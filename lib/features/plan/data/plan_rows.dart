// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plan's rows read as its domain: a level, an office, a desk, a seat, a
// rect, and a level's whole plan from the bundle its read caches. Pure: a row
// in, a value out; an unknown enum reads as its default (#1148).
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../../../core/data/enum_wire.dart';
import '../domain/desk.dart';
import '../domain/floor_plan.dart';
import '../domain/grid_geometry.dart';
import '../domain/level.dart';
import '../domain/office.dart';
import '../domain/seat.dart';

Level levelFromRow(Map<String, dynamic> row) => Level(
  system: SystemColumns.fromRow(row),
  id: row['id'] as String,
  workspaceId: row['workspace_id'] as String,
  name: row['name'] as String,
  sortOrder: row['sort_order'] as int,
  siteId: row['site_id'] as String?,
  backgroundPath: row['background_path'] as String?,
  bookableAsWhole: row['bookable_as_whole'] as bool? ?? false,
  priceCents: (row['price_cents'] as num?)?.toInt() ?? 0,
);

GridRect _rectFromRow(Map<String, dynamic> row) => GridRect(
  x: row['x'] as int,
  y: row['y'] as int,
  w: row['w'] as int,
  h: row['h'] as int,
);

Office officeFromRow(Map<String, dynamic> row) => Office(
  system: SystemColumns.fromRow(row),
  id: row['id'] as String,
  workspaceId: row['workspace_id'] as String,
  levelId: row['level_id'] as String,
  name: row['name'] as String,
  color: row['color'] as int,
  bookableAsWhole: row['bookable_as_whole'] as bool,
  priceCents: (row['price_cents'] as num?)?.toInt() ?? 0,
  rect: _rectFromRow(row),
  areaKind: enumOr(
    AreaKind.values,
    row['area_kind'] as String?,
    AreaKind.workspace,
    area: 'plan',
  ),
);

Desk deskFromRow(Map<String, dynamic> row) => Desk(
  system: SystemColumns.fromRow(row),
  id: row['id'] as String,
  workspaceId: row['workspace_id'] as String,
  officeId: row['office_id'] as String,
  name: row['name'] as String,
  bookableAsWhole: row['bookable_as_whole'] as bool? ?? false,
  priceCents: (row['price_cents'] as num?)?.toInt() ?? 0,
  rect: _rectFromRow(row),
);

DateTime? _instant(Object? v) => v == null ? null : DateTime.parse(v as String);

Seat seatFromRow(Map<String, dynamic> row) => Seat(
  system: SystemColumns.fromRow(row),
  id: row['id'] as String,
  workspaceId: row['workspace_id'] as String,
  deskId: row['desk_id'] as String,
  name: row['name'] as String,
  x: row['x'] as int,
  y: row['y'] as int,
  // #1148 — an unknown orientation draws north rather than emptying the plan.
  orientation: enumOr(
    SeatOrientation.values,
    row['orientation'] as String?,
    SeatOrientation.n,
    area: 'plan',
  ),
  chair: row['chair'] as String,
  amenities: (row['amenities'] as List<dynamic>).cast<String>(),
  blockedFrom: _instant(row['blocked_from']),
  blockedTo: _instant(row['blocked_to']),
  nfcUid: row['nfc_uid'] as String?,
  slotMinutes: row['slot_minutes'] as int?,
  capacity: row['capacity'] as int?,
  resourceKind: enumOr(
    ResourceKind.values,
    row['resource_kind'] as String?,
    ResourceKind.seat,
    area: 'plan',
  ),
  parkingKind: row['parking_kind'] == null
      ? null
      : enumOr(
          ParkingKind.values,
          row['parking_kind'] as String?,
          ParkingKind.standard,
          area: 'plan',
        ),
);

/// A `plan_images` row as a photo or a symbol.
PlanImage planImageFromRow(Map<String, dynamic> row) => PlanImage(
  system: SystemColumns.fromRow(row),
  id: row['id'] as String,
  levelId: row['level_id'] as String,
  rect: _rectFromRow(row),
  storagePath: row['storage_path'] as String?,
  kind: PlanDecorKind.fromWire(row['kind'] as String?),
  quarterTurns: (row['quarter_turns'] as num?)?.toInt() ?? 0,
);

/// A level's plan from the bundle its read caches: offices, desks, seats and
/// images, each section possibly absent.
FloorPlan planFromRows(String levelId, Map<String, dynamic> rows) {
  List<Map<String, dynamic>> section(String name) => [
    for (final row in (rows[name] as List? ?? const []))
      Map<String, dynamic>.from(row as Map),
  ];
  return FloorPlan(
    levelId: levelId,
    offices: section('offices').map(officeFromRow).toList(),
    desks: section('desks').map(deskFromRow).toList(),
    seats: section('seats').map(seatFromRow).toList(),
    images: section('images').map(planImageFromRow).toList(),
  );
}

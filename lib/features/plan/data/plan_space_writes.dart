// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plan's spaces written: offices, desks and seats created, changed and
// deleted (#587 through the owner-only RPC), a seat found by its NFC tag, and a
// seat blocked for maintenance (#161). Every write drops the cached plan.
import '../../../core/data/server_names.dart';
import '../domain/desk.dart';
import '../domain/grid_geometry.dart';
import '../domain/office.dart';
import '../domain/seat.dart';
import 'plan_rows.dart';
import 'plan_write_seam.dart';

mixin PlanSpaceWrites on PlanWriteSeam {
  /// #587 — the owner-only RPC that snapshots referencing reservations before
  /// the delete cascades.
  Future<void> _deletePlanObject(String kind, String id) async {
    await planClient.rpc<void>(
      'delete_plan_object',
      params: {'p_kind': kind, 'p_id': id},
    );
    await bustPlanCache();
  }

  Map<String, int> _rect(GridRect rect) => {
    'x': rect.x,
    'y': rect.y,
    'w': rect.w,
    'h': rect.h,
  };

  Future<Office> createOffice({
    required String workspaceId,
    required String levelId,
    required String name,
    required int color,
    required bool bookableAsWhole,
    required GridRect rect,
  }) async {
    final row = await planClient
        .from(ServerTable.offices)
        .insert({
          'workspace_id': workspaceId,
          'level_id': levelId,
          'name': name,
          'color': color,
          'bookable_as_whole': bookableAsWhole,
          ..._rect(rect),
        })
        .select()
        .single();
    await bustPlanCache();
    return officeFromRow(row);
  }

  Future<void> updateOffice(Office office) async {
    await planClient
        .from(ServerTable.offices)
        .update({
          'name': office.name,
          'color': office.color,
          'bookable_as_whole': office.bookableAsWhole,
          'price_cents': office.priceCents,
          ..._rect(office.rect),
        })
        .eq('id', office.id);
    await bustPlanCache();
  }

  Future<void> deleteOffice(String officeId) =>
      _deletePlanObject('office', officeId);

  Future<Desk> createDesk({
    required String workspaceId,
    required String officeId,
    required String name,
    required GridRect rect,
  }) async {
    final row = await planClient
        .from('desks')
        .insert({
          'workspace_id': workspaceId,
          'office_id': officeId,
          'name': name,
          ..._rect(rect),
        })
        .select()
        .single();
    await bustPlanCache();
    return deskFromRow(row);
  }

  Future<void> updateDesk(Desk desk) async {
    await planClient
        .from('desks')
        .update({
          'name': desk.name,
          'bookable_as_whole': desk.bookableAsWhole,
          'price_cents': desk.priceCents,
          ..._rect(desk.rect),
        })
        .eq('id', desk.id);
    await bustPlanCache();
  }

  Future<void> deleteDesk(String deskId) => _deletePlanObject('desk', deskId);

  Future<Seat> createSeat({
    required String workspaceId,
    required String deskId,
    required String name,
    required int x,
    required int y,
    required SeatOrientation orientation,
  }) async {
    final row = await planClient
        .from(ServerTable.seats)
        .insert({
          'workspace_id': workspaceId,
          'desk_id': deskId,
          'name': name,
          'x': x,
          'y': y,
          'orientation': orientation.name,
        })
        .select()
        .single();
    await bustPlanCache();
    return seatFromRow(row);
  }

  Future<void> updateSeat(Seat seat) async {
    await planClient
        .from(ServerTable.seats)
        .update({
          'name': seat.name,
          'x': seat.x,
          'y': seat.y,
          'orientation': seat.orientation.name,
          'chair': seat.chair,
          'amenities': seat.amenities,
          'blocked_from': seat.blockedFrom?.toUtc().toIso8601String(),
          'blocked_to': seat.blockedTo?.toUtc().toIso8601String(),
          'nfc_uid': seat.nfcUid,
          'slot_minutes': seat.slotMinutes,
          'capacity': seat.capacity,
          'parking_kind': seat.parkingKind?.name,
        })
        .eq('id', seat.id);
    await bustPlanCache();
  }

  Future<String?> seatIdForNfcUid(String workspaceId, String uid) async {
    final rows = await planClient
        .from(ServerTable.seats)
        .select('id')
        .eq('workspace_id', workspaceId)
        .eq('nfc_uid', uid)
        .limit(1);
    return (rows as List).isEmpty ? null : (rows.first as Map)['id'] as String;
  }

  Future<void> deleteSeat(String seatId) => _deletePlanObject('seat', seatId);

  Future<void> setSeatBlock(
    String seatId, {
    DateTime? from,
    DateTime? to,
  }) async {
    await planClient.rpc<dynamic>(
      'set_seat_block',
      params: {
        'p_seat_id': seatId,
        'p_blocked_from': from?.toUtc().toIso8601String(),
        'p_blocked_to': to?.toUtc().toIso8601String(),
      },
    );
    await bustPlanCache();
  }
}

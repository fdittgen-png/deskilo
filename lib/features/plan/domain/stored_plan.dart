// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plan a template stores (levels, offices, desks, seats) read as the plan a level draws. Pure: what has no place on
// the grid, or a direction this version does not know, is left out, so a plan of a newer version still draws. So is
// what is larger than a level can be.
import 'desk.dart';
import 'floor_plan.dart';
import 'grid_geometry.dart';
import 'office.dart';
import 'seat.dart';

/// The cells a level has at most from left to right and from top to bottom: an object that ends beyond is not drawn.
const int storedLevelMaxCells = 1000;

/// The rooms, desks, seats and symbols a level draws at most, so that no stored plan holds up the page that shows it.
const int storedLevelMaxObjects = 2000;

/// The level of [levels] with the most seats as a [FloorPlan], the first of them when several have as many; null when no
/// level holds anything that can be drawn.
FloorPlan? storedFloorPlan(List<Object?> levels) {
  FloorPlan? fullest;
  for (final (i, level) in levels.indexed) {
    final plan = _levelPlan('level-$i', level);
    final bounds = plan.usedBounds;
    if (bounds == null || bounds.w <= 0 || bounds.h <= 0) continue;
    if (fullest == null || plan.seats.length > fullest.seats.length) fullest = plan;
  }
  return fullest;
}

/// One stored level, up to [storedLevelMaxObjects]: a snapshot has no ids, so each object is named by its place in the
/// list.
FloorPlan _levelPlan(String levelId, Object? level) {
  final offices = <Office>[];
  final desks = <Desk>[];
  final seats = <Seat>[];
  final images = <PlanImage>[];
  bool full() => offices.length + desks.length + seats.length + images.length >= storedLevelMaxObjects;
  for (final office in _rows(level, 'offices')) {
    if (full()) break;
    final officeRect = _rect(office);
    if (officeRect == null) continue;
    final officeId = '$levelId-office-${offices.length}';
    offices.add(_office(office, id: officeId, levelId: levelId, rect: officeRect));
    for (final desk in _rows(office, 'desks')) {
      if (full()) break;
      final deskRect = _rect(desk);
      if (deskRect == null) continue;
      final deskId = '$levelId-desk-${desks.length}';
      desks.add(Desk(id: deskId, workspaceId: '', officeId: officeId, name: _text(desk, 'name'), rect: deskRect));
      for (final seat in _rows(desk, 'seats')) {
        if (full()) break;
        final drawn = _seat(seat, id: '$levelId-seat-${seats.length}', deskId: deskId);
        if (drawn != null) seats.add(drawn);
      }
    }
  }
  for (final (i, image) in _rows(level, 'images').indexed) {
    if (full()) break;
    final drawn = _symbol(image, '$levelId-image-$i', levelId);
    if (drawn != null) images.add(drawn);
  }
  return FloorPlan(levelId: levelId, offices: offices, desks: desks, seats: seats, images: images);
}

/// A stored room with its name and its colour.
Office _office(Map<Object?, Object?> row, {required String id, required String levelId, required GridRect rect}) =>
    Office(
      id: id,
      workspaceId: '',
      levelId: levelId,
      name: _text(row, 'name'),
      color: _whole(row, 'color') ?? 0,
      bookableAsWhole: false,
      rect: rect,
    );

/// A stored seat, null when it has no place on a level or no known direction.
Seat? _seat(Map<Object?, Object?> row, {required String id, required String deskId}) {
  final x = _whole(row, 'x'), y = _whole(row, 'y');
  final orientation = SeatOrientation.values.asNameMap()[_word(row, 'orientation')];
  if (x == null || y == null || orientation == null) return null;
  final seat = Seat(
    id: id,
    workspaceId: '',
    deskId: deskId,
    name: _text(row, 'name'),
    x: x,
    y: y,
    orientation: orientation,
    chair: _text(row, 'chair'),
    amenities: const [],
  );
  return _fitsLevel(seat.footprint) ? seat : null;
}

/// A stored wall, door or other symbol; null for a photo, whose file never travels with a template.
PlanImage? _symbol(Map<Object?, Object?> row, String id, String levelId) {
  final kind = PlanDecorKind.fromWire(_word(row, 'kind'));
  final rect = _rect(row);
  if (kind == null || rect == null) return null;
  return PlanImage(id: id, levelId: levelId, rect: rect, kind: kind, quarterTurns: _whole(row, 'quarter_turns') ?? 0);
}

/// The objects listed under [key], none when the list is absent or of another shape. One with a number that is not
/// finite is left out: JSON reads 1e400 as infinity, which is no whole number.
List<Map<Object?, Object?>> _rows(Object? row, String key) => switch (row) {
  final Map<Object?, Object?> m => switch (m[key]) {
    final List<Object?> list => [
      for (final object in list)
        if (object is Map<Object?, Object?> && !object.values.any((v) => v is num && !v.isFinite)) object,
    ],
    _ => const [],
  },
  _ => const [],
};

/// Whether [rect] has a size and lies on a level of [storedLevelMaxCells]. The size is taken from the limit, not added
/// to the place: the sum of two very large numbers would turn negative and pass.
bool _fitsLevel(GridRect rect) =>
    rect.x >= 0 &&
    rect.y >= 0 &&
    rect.w > 0 &&
    rect.h > 0 &&
    rect.x <= storedLevelMaxCells - rect.w &&
    rect.y <= storedLevelMaxCells - rect.h;

/// Where an object stands on a level, null when any side is missing or it does not fit there.
GridRect? _rect(Map<Object?, Object?> row) {
  final x = _whole(row, 'x'), y = _whole(row, 'y'), w = _whole(row, 'w'), h = _whole(row, 'h');
  if (x == null || y == null || w == null || h == null) return null;
  final rect = GridRect(x: x, y: y, w: w, h: h);
  return _fitsLevel(rect) ? rect : null;
}

/// A whole number under [key], null when there is none.
int? _whole(Map<Object?, Object?> row, String key) => switch (row[key]) {
  final num n => n.toInt(),
  _ => null,
};

/// A word under [key], null when there is none.
String? _word(Map<Object?, Object?> row, String key) => switch (row[key]) {
  final String s => s,
  _ => null,
};

/// A name under [key], empty when there is none.
String _text(Map<Object?, Object?> row, String key) => _word(row, key) ?? '';

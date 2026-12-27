// SPDX-License-Identifier: AGPL-3.0-or-later
import 'dart:typed_data';

import 'package:deskilo/features/plan/domain/desk.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/floor_plan_repository.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/level.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:deskilo/features/plan/domain/seat_context.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException;

import '../../codes/dk_code.dart';
import '../../places/plan_places.dart';
import '../demo_names.dart';
import 'demo_workspace_domain.dart';

/// In-memory [FloorPlanRepository] (fakes over mocks).
class FakeFloorPlanRepository implements FloorPlanRepository {
  @override
  Future<void> invalidateCache() async {}

  /// Refuses while a function of the business is off; the Demo wires it, a test that wires none has every function.
  void Function(WorkspaceFeature feature)? requireFunction;

  final levels = <Level>[];
  final offices = <Office>[];
  final desks = <Desk>[];
  final seats = <Seat>[];
  var _nextId = 1;

  String _id(String prefix) => '$prefix-${_nextId++}';

  /// Seeds one level with one office, one desk and one seat.
  void seedSmallPlan({String workspaceId = 'ws-1'}) {
    final level = Level(
      id: _id('level'),
      workspaceId: workspaceId,
      name: DemoNames.of(DemoName.groundFloor), // #4819
      sortOrder: 0,
    );
    levels.add(level);
    final office = Office(
      id: _id('office'),
      workspaceId: workspaceId,
      levelId: level.id,
      name: DemoNames.of(DemoName.mainRoom), // #4819
      color: 0,
      bookableAsWhole: false,
      rect: const GridRect(x: 0, y: 0, w: 30, h: 20),
    );
    offices.add(office);
    final desk = Desk(
      id: _id('desk'),
      workspaceId: workspaceId,
      officeId: office.id,
      name: DemoNames.of(DemoName.windowDesk), // #4819
      rect: const GridRect(x: 2, y: 2, w: 12, h: 4),
    );
    desks.add(desk);
    seats.add(
      Seat(
        id: _id('seat'),
        workspaceId: workspaceId,
        deskId: desk.id,
        name: 'A1',
        x: 2,
        y: 2,
        orientation: SeatOrientation.n,
        chair: 'standard',
        amenities: const ['monitor'],
      ),
    );
  }

  /// What can be booked on the plan: every seat, the meeting [rooms] and the [parking] slots where they are on, and with [whole]
  /// each table, room and floor that is booked as a whole.
  List<PlaceRef> bookable({required bool whole, required bool rooms, required bool parking}) {
    bool isOn(ResourceKind kind) => switch (kind) {
      ResourceKind.seat => true,
      ResourceKind.room => rooms,
      ResourceKind.parking => parking,
    };
    return [
      for (final s in seats)
        if (isOn(s.resourceKind)) (kind: PlaceKind.seat.name, id: s.id),
      if (whole) ...[
        for (final d in desks) if (d.bookableAsWhole) (kind: PlaceKind.desk.name, id: d.id),
        for (final o in offices) if (o.bookableAsWhole) (kind: PlaceKind.office.name, id: o.id),
        for (final l in levels) if (l.bookableAsWhole) (kind: PlaceKind.level.name, id: l.id),
      ],
    ];
  }

  /// #945 — level → site as the fake records it.
  final levelSites = <String, String?>{};

  /// Refuses, by throwing, when a floor cannot stand where it was just put; the Demo wires it to the leases.
  void Function()? floorsMoved;

  /// Gives the floors [levelIds] the site [siteId], all or none: when it is refused each stands where it stood.
  void moveFloors(Iterable<String> levelIds, String? siteId) {
    final had = {for (final id in levelIds) id: levelSites[id] ?? levels.where((l) => l.id == id).firstOrNull?.siteId};
    for (final id in had.keys) {
      _putFloor(id, siteId);
    }
    try {
      floorsMoved?.call();
    } on Object {
      had.forEach(_putFloor);
      rethrow;
    }
  }

  /// Writes the site of one floor.
  void _putFloor(String levelId, String? siteId) {
    levelSites[levelId] = siteId;
    final i = levels.indexWhere((l) => l.id == levelId);
    if (i >= 0) levels[i] = levels[i].copyWith(siteId: siteId);
  }

  /// The days each floor moved on, the oldest first, with the site it had before its first move under no day.
  final _siteDays = <String, List<({DateTime? from, String? siteId})>>{};

  /// The day of the business, the first day its books are open from and the name of a site; the Demo wires them.
  DateTime Function() siteToday = DateTime.now;
  DateTime? Function()? siteOpenFrom;
  String Function(String? siteId)? siteName;

  /// The present day of the business, without its time.
  DateTime _siteDay() {
    final now = siteToday();
    return DateTime(now.year, now.month, now.day);
  }

  /// Refuses a day as the server does: one that lies ahead, and one whose move would change a closed period.
  void _checkSiteDay(DateTime day, DateTime today) {
    final open = siteOpenFrom?.call();
    final refused = day.isAfter(today)
        ? '{"field": "day", "reason": "ahead"}'
        : open != null && day.isBefore(open) && day.isBefore(today)
        ? '{"field": "day", "reason": "closed", "open_from": "${open.toIso8601String().substring(0, 10)}"}'
        : null;
    if (refused != null) {
      throw PostgrestException(message: 'a floor does not move on this day', code: DkCode.dkg11, details: refused);
    }
  }

  @override
  Future<void> setLevelSite(String levelId, String? siteId, {DateTime? from}) async {
    if (siteId != null) requireFunction?.call(WorkspaceFeature.multiSite);
    final today = _siteDay();
    final day = from ?? today;
    _checkSiteDay(day, today);
    final had = levelSites[levelId] ?? levels.where((l) => l.id == levelId).firstOrNull?.siteId;
    moveFloors([levelId], siteId);
    final days = _siteDays.putIfAbsent(levelId, () => [(from: null, siteId: had)])
      ..removeWhere((d) => d.from != null && !d.from!.isBefore(day));
    if (days.last.siteId != siteId) days.add((from: day, siteId: siteId));
  }

  /// The site the floor [levelId] named on [day]; null for the default one. A floor that never moved is where it is now.
  String? siteOn(String levelId, DateTime day) => switch (_siteDays[levelId]) {
    final days? => days.lastWhere((d) => d.from == null || !d.from!.isAfter(day)).siteId,
    null => levels.where((l) => l.id == levelId).firstOrNull?.siteId,
  };

  @override
  Future<FloorSites> fetchFloorSites(String workspaceId) async => FloorSites(
    today: _siteDay(),
    openFrom: siteOpenFrom?.call(),
    spans: {
      for (final level in levelsOf(workspaceId))
        level.id: [
          for (final (i, d) in (_siteDays[level.id] ?? [(from: null, siteId: level.siteId)]).indexed)
            (
              siteId: d.siteId,
              name: siteName?.call(d.siteId) ?? '',
              from: d.from,
              to: switch (_siteDays[level.id]?.elementAtOrNull(i + 1)?.from) {
                final next? => DateTime(next.year, next.month, next.day - 1),
                null => null,
              },
              takenOver: null,
            ),
        ],
    },
  );

  @override
  Future<List<Level>> fetchLevels(String workspaceId) async => levelsOf(workspaceId);

  /// The floors of the space [workspaceId] in their order.
  List<Level> levelsOf(String workspaceId) =>
      levels.where((l) => l.workspaceId == workspaceId).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));

  @override
  Future<Level> createLevel(
    String workspaceId,
    String name,
    int sortOrder,
  ) async {
    final level = Level(
      id: _id('level'),
      workspaceId: workspaceId,
      name: name,
      sortOrder: sortOrder,
    );
    levels.add(level);
    return level;
  }

  @override
  @override
  Future<void> setLevelBooking(
    String levelId, {
    required bool bookableAsWhole,
    required int priceCents,
  }) async {
    final i = levels.indexWhere((l) => l.id == levelId);
    if (i != -1) {
      levels[i] = levels[i].copyWith(
        bookableAsWhole: bookableAsWhole,
        priceCents: priceCents,
      );
    }
  }

  @override
  Future<void> renameLevel(String levelId, String name) async {
    final i = levels.indexWhere((l) => l.id == levelId);
    if (i >= 0) levels[i] = levels[i].copyWith(name: name);
  }

  @override
  Future<void> deleteLevel(String levelId) async {
    levels.removeWhere((l) => l.id == levelId);
    final officeIds =
        offices.where((o) => o.levelId == levelId).map((o) => o.id).toSet();
    offices.removeWhere((o) => o.levelId == levelId);
    final deskIds = desks
        .where((d) => officeIds.contains(d.officeId))
        .map((d) => d.id)
        .toSet();
    desks.removeWhere((d) => officeIds.contains(d.officeId));
    seats.removeWhere((s) => deskIds.contains(s.deskId));
  }

  @override
  Future<Map<String, String>> fetchTargetNames(String workspaceId) async => {
        for (final s in seats.where((s) => s.workspaceId == workspaceId))
          s.id: s.name,
        for (final o in offices.where((o) => o.workspaceId == workspaceId))
          o.id: o.name,
      };

  @override
  Future<Map<String, String>> fetchTargetLevels(String workspaceId) async {
    final officeLevel = {
      for (final o in offices.where((o) => o.workspaceId == workspaceId))
        o.id: o.levelId,
    };
    final deskLevel = {
      for (final d in desks)
        d.id: ?officeLevel[d.officeId],
    };
    return {
      ...officeLevel,
      ...deskLevel,
      for (final s in seats)
        s.id: ?deskLevel[s.deskId],
    };
  }

  @override
  Future<SeatContext?> fetchSeatContext(String seatId) async {
    final seat = seats.where((s) => s.id == seatId).firstOrNull;
    if (seat == null) return null;
    final desk = desks.where((d) => d.id == seat.deskId).firstOrNull;
    if (desk == null) return null;
    final officeContext = await fetchOfficeContext(desk.officeId);
    if (officeContext == null) return null;
    return SeatContext(
      levelId: officeContext.levelId,
      levelName: officeContext.levelName,
      officeName: officeContext.officeName,
      deskName: desk.name,
      seatName: seat.name,
    );
  }

  @override
  Future<SeatContext?> fetchOfficeContext(String officeId) async {
    final office = offices.where((o) => o.id == officeId).firstOrNull;
    if (office == null) return null;
    final level = levels.where((l) => l.id == office.levelId).firstOrNull;
    if (level == null) return null;
    return SeatContext(
      levelId: level.id,
      levelName: level.name,
      officeName: office.name,
    );
  }

  @override
  Future<LevelReorderOutcome> reorderLevels(
    String workspaceId,
    List<String> orderedLevelIds, {
    required List<String> expected,
  }) async {
    reorderCalls++;
    // #2010 — the server's contract: the whole permutation, from the order
    // it was made from, or nothing.
    final current = (levels.where((l) => l.workspaceId == workspaceId).toList()
          ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
        .map((l) => l.id)
        .toList();
    if (current.join(',') != expected.join(',')) {
      return LevelReorderOutcome.conflict;
    }
    if (orderedLevelIds.toSet().length != orderedLevelIds.length ||
        orderedLevelIds.toSet().difference(current.toSet()).isNotEmpty ||
        orderedLevelIds.length != current.length) {
      return LevelReorderOutcome.refused;
    }
    for (var i = 0; i < orderedLevelIds.length; i++) {
      final idx = levels.indexWhere((l) => l.id == orderedLevelIds[i]);
      levels[idx] = levels[idx].copyWith(sortOrder: i);
    }
    return LevelReorderOutcome.saved;
  }

  /// #2010 — how many reorder commands were sent (one per save).
  int reorderCalls = 0;

  /// levelId → background image bytes (0036).
  final backgrounds = <String, Uint8List>{};

  @override
  Future<void> setLevelBackground(
    String workspaceId,
    String levelId, {
    required Uint8List bytes,
    required String contentType,
  }) async {
    backgrounds[levelId] = bytes;
    final idx = levels.indexWhere((l) => l.id == levelId);
    if (idx >= 0) {
      levels[idx] =
          levels[idx].copyWith(backgroundPath: '$workspaceId/$levelId');
    }
  }

  @override
  Future<void> clearLevelBackground(
    String workspaceId,
    String levelId,
  ) async {
    backgrounds.remove(levelId);
    final idx = levels.indexWhere((l) => l.id == levelId);
    if (idx >= 0) {
      levels[idx] = levels[idx].copyWith(backgroundPath: null);
    }
  }

  @override
  Future<Uint8List?> fetchLevelBackground(
    String workspaceId,
    String levelId,
  ) async =>
      backgrounds[levelId];

  /// Illustration images (0037) and their bytes.
  final planImages = <PlanImage>[];
  final imageBytes = <String, Uint8List>{};
  var _imgSeq = 1;

  /// #2012 — the next N creates commit, then lose their answer.
  int loseCreateAnswers = 0;

  @override
  Future<PlanImage> createPlanImage({
    required String workspaceId,
    required String levelId,
    required GridRect rect,
    required Uint8List bytes,
    required String contentType,
    String? imageId,
  }) async {
    final existing = planImages.where((im) => im.id == imageId);
    if (existing.isNotEmpty) return existing.first;
    final image = PlanImage(
      id: imageId ?? 'img-${_imgSeq++}',
      levelId: levelId,
      rect: rect,
      storagePath: '$workspaceId/img/img-$_imgSeq',
    );
    planImages.add(image);
    imageBytes[image.id] = bytes;
    if (loseCreateAnswers > 0) {
      loseCreateAnswers--;
      throw StateError('answer lost'); // #2012: committed, answer lost
    }
    return image;
  }

  @override
  Future<PlanImage> createPlanDecor({
    required String workspaceId,
    required String levelId,
    required GridRect rect,
    required PlanDecorKind kind,
    String? imageId,
  }) async {
    final existing = planImages.where((im) => im.id == imageId);
    if (existing.isNotEmpty) return existing.first;
    final image = PlanImage(
      id: imageId ?? 'img-${_imgSeq++}',
      levelId: levelId,
      rect: rect,
      kind: kind,
    );
    planImages.add(image);
    return image;
  }

  @override
  Future<void> setPlanDecorTurns(String imageId, int quarterTurns) async {
    final i = planImages.indexWhere((im) => im.id == imageId);
    if (i >= 0) {
      planImages[i] = planImages[i].copyWith(quarterTurns: quarterTurns);
    }
  }

  @override
  Future<void> updatePlanImageRect(String imageId, GridRect rect) async {
    final i = planImages.indexWhere((im) => im.id == imageId);
    if (i >= 0) planImages[i] = planImages[i].copyWith(rect: rect);
  }

  @override
  Future<void> deletePlanImage(String imageId) async {
    planImages.removeWhere((im) => im.id == imageId);
    imageBytes.remove(imageId);
  }

  @override
  Future<Uint8List?> fetchPlanImageBytes(String imageId) async =>
      imageBytes[imageId];

  /// #2011 — a test that proves the unavailable state: every plan read
  /// fails until it is switched off.
  bool failPlanReads = false;

  @override
  Future<FloorPlan> fetchPlan(String levelId) async {
    if (failPlanReads) throw StateError('the plan read failed');
    return planOf(levelId);
  }

  /// What is drawn on the floor [levelId] now.
  FloorPlan planOf(String levelId) {
    final levelOffices = offices.where((o) => o.levelId == levelId).toList();
    final officeIds = levelOffices.map((o) => o.id).toSet();
    final levelDesks =
        desks.where((d) => officeIds.contains(d.officeId)).toList();
    final deskIds = levelDesks.map((d) => d.id).toSet();
    return FloorPlan(
      levelId: levelId,
      offices: levelOffices,
      desks: levelDesks,
      seats: seats.where((s) => deskIds.contains(s.deskId)).toList(),
      images:
          planImages.where((im) => im.levelId == levelId).toList(),
    );
  }

  @override
  Future<Office> createOffice({
    required String workspaceId,
    required String levelId,
    required String name,
    required int color,
    required bool bookableAsWhole,
    required GridRect rect,
  }) async {
    final office = Office(
      id: _id('office'),
      workspaceId: workspaceId,
      levelId: levelId,
      name: name,
      color: color,
      bookableAsWhole: bookableAsWhole,
      rect: rect,
    );
    offices.add(office);
    return office;
  }

  @override
  Future<void> updateOffice(Office office) async {
    final i = offices.indexWhere((o) => o.id == office.id);
    if (i >= 0) offices[i] = office;
  }

  @override
  Future<void> deleteOffice(String officeId) async {
    offices.removeWhere((o) => o.id == officeId);
    final deskIds =
        desks.where((d) => d.officeId == officeId).map((d) => d.id).toSet();
    desks.removeWhere((d) => d.officeId == officeId);
    seats.removeWhere((s) => deskIds.contains(s.deskId));
  }

  @override
  Future<Desk> createDesk({
    required String workspaceId,
    required String officeId,
    required String name,
    required GridRect rect,
  }) async {
    final desk = Desk(
      id: _id('desk'),
      workspaceId: workspaceId,
      officeId: officeId,
      name: name,
      rect: rect,
    );
    desks.add(desk);
    return desk;
  }

  @override
  Future<void> updateDesk(Desk desk) async {
    final i = desks.indexWhere((d) => d.id == desk.id);
    if (i >= 0) desks[i] = desk;
  }

  @override
  Future<void> deleteDesk(String deskId) async {
    desks.removeWhere((d) => d.id == deskId);
    seats.removeWhere((s) => s.deskId == deskId);
  }

  @override
  Future<Seat> createSeat({
    required String workspaceId,
    required String deskId,
    required String name,
    required int x,
    required int y,
    required SeatOrientation orientation,
  }) async {
    final seat = Seat(
      id: _id('seat'),
      workspaceId: workspaceId,
      deskId: deskId,
      name: name,
      x: x,
      y: y,
      orientation: orientation,
      chair: '',
      amenities: const [],
    );
    seats.add(seat);
    return seat;
  }

  @override
  Future<void> updateSeat(Seat seat) async {
    // #585 — mirror the partial unique index (workspace_id, nfc_uid).
    if (seat.nfcUid != null &&
        seats.any((s) =>
            s.id != seat.id &&
            s.workspaceId == seat.workspaceId &&
            s.nfcUid == seat.nfcUid)) {
      throw const PostgrestException(
        message: 'duplicate key value violates unique constraint '
            '"seats_nfc_uid_unique"',
      );
    }
    final i = seats.indexWhere((s) => s.id == seat.id);
    if (i >= 0) seats[i] = seat;
  }

  @override
  Future<String?> seatIdForNfcUid(String workspaceId, String uid) async =>
      seats
          .where((s) => s.workspaceId == workspaceId && s.nfcUid == uid)
          .firstOrNull
          ?.id;

  @override
  Future<void> deleteSeat(String seatId) async {
    seats.removeWhere((s) => s.id == seatId);
  }

  /// Arguments of the last [setSeatBlock] call, for assertions (#161).
  ({String seatId, DateTime? from, DateTime? to})? lastSeatBlock;

  @override
  Future<void> setSeatBlock(
    String seatId, {
    DateTime? from,
    DateTime? to,
  }) async {
    lastSeatBlock = (seatId: seatId, from: from, to: to);
    final i = seats.indexWhere((s) => s.id == seatId);
    if (i < 0) throw StateError('unknown seat $seatId');
    seats[i] = seats[i].copyWith(blockedFrom: from, blockedTo: to);
  }
}

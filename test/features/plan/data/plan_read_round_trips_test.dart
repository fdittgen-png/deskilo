// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4822 — the plan loads fast: one level is four tables read, and a second
// open of the same level is answered from the cache without a read.
//
// #5277 — each table that fits in one page is ONE read: the first page
// carries the server's count, so no empty page is asked for; a server that
// caps below the page size still yields every row (#1848). And no read waits
// for another: each filters by the level itself, so the four reads run at
// the same time and the plan is one round trip deep instead of three. A read
// that fails, alone or beside the others, fails the whole plan.
import 'dart:convert';

import 'package:deskilo/core/demo/data/floor_plan_repository.dart';
import 'package:deskilo/core/demo/data/stores.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_names.dart';
import 'package:deskilo/features/plan/data/supabase_floor_plan_repository.dart';
import 'package:deskilo/features/plan/domain/desk.dart';
import 'package:deskilo/features/plan/domain/floor_plan.dart';
import 'package:deskilo/features/plan/domain/grid_geometry.dart';
import 'package:deskilo/features/plan/domain/office.dart';
import 'package:deskilo/features/plan/domain/seat.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../helpers/screens/reserve_hub.dart' show pumpHub;

const _tables = <String, List<Map<String, Object?>>>{
  'offices': [
    {
      'id': 'o1',
      'workspace_id': 'ws-1',
      'level_id': 'l1',
      'name': 'Room',
      'color': 0,
      'bookable_as_whole': false,
      'x': 0,
      'y': 0,
      'w': 30,
      'h': 20,
    },
  ],
  'desks': [
    {
      'id': 'd1',
      'workspace_id': 'ws-1',
      'office_id': 'o1',
      'name': 'Desk',
      'x': 2,
      'y': 2,
      'w': 12,
      'h': 4,
    },
  ],
  'seats': [
    {
      'id': 's1',
      'workspace_id': 'ws-1',
      'desk_id': 'd1',
      'name': 'A1',
      'x': 2,
      'y': 2,
      'orientation': 'n',
      'chair': 'standard',
      'amenities': <String>[],
    },
  ],
  'plan_images': [],
};

/// The column a child row names its parent by, per parent table: how the
/// fake follows an embedded filter such as `desks.offices.level_id`.
const _parentKey = {'offices': 'office_id', 'desks': 'desk_id'};

/// A fake PostgREST over the plan's tables: it applies the `eq` and `in` filters
/// (embedded paths included), embeds what an inner join selects, pages,
/// counts, and records when each read starts and how deep it sits in the
/// chain of reads before it.
class _Server {
  _Server([this.tables = _tables, Set<String>? failing])
    : failing = failing ?? <String>{};

  /// The rows a fake floor plan holds, as the server's tables.
  factory _Server.of(FakeFloorPlanRepository plans, {Set<String>? failing}) =>
      _Server({
        'offices': [for (final o in plans.offices) _officeRow(o)],
        'desks': [for (final d in plans.desks) _deskRow(d)],
        'seats': [for (final s in plans.seats) _seatRow(s)],
        'plan_images': [for (final i in plans.planImages) _imageRow(i)],
      }, failing);

  final Map<String, List<Map<String, Object?>>> tables;

  /// Tables whose reads answer with an error.
  final Set<String> failing;

  /// The table of every read, in the order the reads started.
  final requests = <String>[];

  /// Each read's place in the chain: 1 + the deepest read that had already
  /// answered when it started. The most of them is the critical path.
  final depths = <int>[];
  int _answeredDepth = 0;
  int inFlight = 0;
  int mostInFlight = 0;

  /// The server's row cap per response, below the client's page size.
  int? cap;

  /// The longest chain of reads where each started after the one before it
  /// answered: the round trips the plan waits for in a row.
  int get criticalPath =>
      depths.fold(0, (deepest, d) => d > deepest ? d : deepest);

  SupabaseClient client() => SupabaseClient(
    'https://plan.example',
    'sb_publishable_plan',
    authOptions: const AuthClientOptions(autoRefreshToken: false),
    httpClient: MockClient((request) async {
      final table = request.url.pathSegments.last;
      requests.add(table);
      final depth = _answeredDepth + 1;
      depths.add(depth);
      inFlight++;
      if (inFlight > mostInFlight) mostInFlight = inFlight;
      // Let every read that is already started overlap with this one.
      await Future<void>.delayed(Duration.zero);
      inFlight--;
      if (depth > _answeredDepth) _answeredDepth = depth;
      if (failing.contains(table)) {
        return http.Response('{"message":"down"}', 400, request: request);
      }
      return _answer(request, table);
    }),
  );

  /// One page of [table]'s rows that pass the request's filters.
  http.Response _answer(http.BaseRequest request, String table) {
    final query = request.url.queryParameters;
    final select = query['select'] ?? '*';
    final filters = <List<String>, Set<String>>{
      for (final MapEntry(:key, :value) in query.entries)
        if (value.startsWith('eq.'))
          key.split('.'): {value.substring(3)}
        else if (value.startsWith('in.('))
          key.split('.'): value.substring(4, value.length - 1).replaceAll('"', '').split(',').toSet(),
    };
    for (final path in filters.keys) {
      // An embedded filter narrows the top rows only under an inner join.
      if (path.length > 1 && !select.contains('${path.first}!inner')) {
        return http.Response('{"message":"not inner"}', 400, request: request);
      }
    }
    final rows = [
      for (final row in tables[table] ?? const <Map<String, Object?>>[])
        if (filters.entries.every((f) => f.value.contains(_resolve(row, f.key))))
          {
            ...row,
            for (final path in filters.keys)
              if (path.length > 1) ..._embedded(row, path),
          },
    ]..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
    final offset = int.parse(query['offset'] ?? '0');
    var page = offset >= rows.length
        ? const <Map<String, Object?>>[]
        : rows.sublist(offset);
    final limit = cap;
    if (limit != null && page.length > limit) page = page.sublist(0, limit);
    final counted = (request.headers['Prefer'] ?? '').contains('count=exact');
    return http.Response(
      jsonEncode(page),
      200,
      headers: {
        'content-type': 'application/json',
        if (counted)
          'content-range': page.isEmpty
              ? '*/${rows.length}'
              : '$offset-${offset + page.length - 1}/${rows.length}',
      },
      request: request,
    );
  }

  /// The row of [table] that [row] names as its parent, if any.
  Map<String, Object?>? _parent(Map<String, Object?> row, String table) {
    final key = row[_parentKey[table]];
    for (final parent in tables[table] ?? const <Map<String, Object?>>[]) {
      if (parent['id'] == key) return parent;
    }
    return null;
  }

  /// The value [path] reaches from [row], following parents through
  /// their id columns.
  Object? _resolve(Map<String, Object?> row, List<String> path) {
    if (path.length == 1) return row[path.single];
    final parent = _parent(row, path.first);
    return parent == null ? null : _resolve(parent, path.sublist(1));
  }

  /// What an inner embed along [path] adds to [row], as PostgREST nests it.
  Map<String, Object?> _embedded(Map<String, Object?> row, List<String> path) {
    if (path.length == 1) return {path.single: row[path.single]};
    final parent = _parent(row, path.first);
    return {
      path.first: parent == null ? null : _embedded(parent, path.sublist(1)),
    };
  }
}

Map<String, Object?> _rect(GridRect r) => {
  'x': r.x,
  'y': r.y,
  'w': r.w,
  'h': r.h,
};

Map<String, Object?> _officeRow(Office o) => {
  'id': o.id,
  'workspace_id': o.workspaceId,
  'level_id': o.levelId,
  'name': o.name,
  'color': o.color,
  'bookable_as_whole': o.bookableAsWhole,
  'price_cents': o.priceCents,
  'area_kind': o.areaKind.name,
  ..._rect(o.rect),
};

Map<String, Object?> _deskRow(Desk d) => {
  'id': d.id,
  'workspace_id': d.workspaceId,
  'office_id': d.officeId,
  'name': d.name,
  'bookable_as_whole': d.bookableAsWhole,
  'price_cents': d.priceCents,
  ..._rect(d.rect),
};

Map<String, Object?> _seatRow(Seat s) => {
  'id': s.id,
  'workspace_id': s.workspaceId,
  'desk_id': s.deskId,
  'name': s.name,
  'x': s.x,
  'y': s.y,
  'orientation': s.orientation.name,
  'chair': s.chair,
  'amenities': s.amenities,
  'blocked_from': s.blockedFrom?.toIso8601String(),
  'blocked_to': s.blockedTo?.toIso8601String(),
  'nfc_uid': s.nfcUid,
  'slot_minutes': s.slotMinutes,
  'capacity': s.capacity,
  'resource_kind': s.resourceKind.name,
  'parking_kind': s.parkingKind?.name,
};

Map<String, Object?> _imageRow(PlanImage i) => {
  'id': i.id,
  'level_id': i.levelId,
  'storage_path': i.storagePath,
  'kind': i.kind?.name,
  'quarter_turns': i.quarterTurns,
  ..._rect(i.rect),
};

/// [plan] with every list in id order, the order the server read returns.
FloorPlan _byId(FloorPlan plan) => plan.copyWith(
  offices: [...plan.offices]..sort((a, b) => a.id.compareTo(b.id)),
  desks: [...plan.desks]..sort((a, b) => a.id.compareTo(b.id)),
  seats: [...plan.seats]..sort((a, b) => a.id.compareTo(b.id)),
  images: [...plan.images]..sort((a, b) => a.id.compareTo(b.id)),
);

/// A fake floor plan whose plan reads go through the server read instead,
/// so a screen shows what [SupabaseFloorPlanRepository] returns. The fake
/// server is built at the first read, from the rows seeded by then.
class _ServerPlans extends FakeFloorPlanRepository {
  /// Tables whose reads fail, shared with the fake server.
  final failing = <String>{};
  SupabaseFloorPlanRepository? _server;

  @override
  @override
  Future<FloorPlan> fetchPlan(String levelId) {
    return (_server ??= SupabaseFloorPlanRepository(
      _Server.of(this, failing: failing).client(),
      InMemoryCacheStore(),
    )).fetchPlan(levelId);
  }
}

/// Lets the plan read and every retry of it answer, then the screen settle.
///
/// The test scope keeps the provider's default retry of a failed read (up to
/// ten, the longest 6.4 s apart), so a failure shows once those are spent.
Future<void> _settleReads(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(seconds: 7));
  }
  await tester.pumpAndSettle();
}

void main() {
  test('one level: four tables read at once, one round trip deep', () async {
    final server = _Server();
    final repo = SupabaseFloorPlanRepository(
      server.client(),
      InMemoryCacheStore(),
    );
    final plan = await repo.fetchPlan('l1');
    expect(plan.seats.single.id, 's1');
    expect(plan.desks.single.id, 'd1');
    // One read per table: the first page's count ends it, no empty page.
    expect(server.requests, hasLength(4));
    expect(server.requests.toSet(), {
      'offices',
      'desks',
      'seats',
      'plan_images',
    });
    // No read waited for another's answer: all four were in flight together
    // and the plan waited for one round trip, not rooms → desks → seats.
    expect(server.mostInFlight, 4);
    expect(server.depths, [1, 1, 1, 1]);
    expect(server.criticalPath, 1);
  });

  test('the embedded room and desk never reach the cached plan rows', () async {
    final server = _Server();
    final cache = InMemoryCacheStore();
    final repo = SupabaseFloorPlanRepository(server.client(), cache);
    await repo.fetchPlan('l1');
    final cached = (await cache.get('plan:l1'))!.payload as Map;
    expect((cached['desks'] as List).single, _tables['desks']!.single);
    expect((cached['seats'] as List).single, _tables['seats']!.single);
  });

  test(
    "another level's rooms, desks and seats are not read into this one",
    () async {
      final server = _Server({
        for (final MapEntry(:key, :value) in _tables.entries)
          key: [
            ...value,
            for (final row in value)
              {
                ...row,
                'id': '${row['id']}-other',
                if (row.containsKey('level_id')) 'level_id': 'l2',
                if (row.containsKey('office_id')) 'office_id': 'o1-other',
                if (row.containsKey('desk_id')) 'desk_id': 'd1-other',
              },
          ],
      });
      final repo = SupabaseFloorPlanRepository(
        server.client(),
        InMemoryCacheStore(),
      );
      final plan = await repo.fetchPlan('l1');
      expect(plan.offices.map((o) => o.id), ['o1']);
      expect(plan.desks.map((d) => d.id), ['d1']);
      expect(plan.seats.map((s) => s.id), ['s1']);
    },
  );

  test(
    'a server capping below the page size still yields every room',
    () async {
      final server = _Server({
        ..._tables,
        'offices': [
          for (final id in ['o1', 'o2'])
            {..._tables['offices']!.single, 'id': id},
        ],
      })..cap = 1;
      final repo = SupabaseFloorPlanRepository(
        server.client(),
        InMemoryCacheStore(),
      );
      final plan = await repo.fetchPlan('l1');
      expect(plan.offices.map((o) => o.id), ['o1', 'o2']);
      // The short first page is not the end: the count asks for the second.
      expect(server.requests.where((t) => t == 'offices'), hasLength(2));
    },
  );

  test('the second open of a level reads nothing', () async {
    final server = _Server();
    final repo = SupabaseFloorPlanRepository(
      server.client(),
      InMemoryCacheStore(),
    );
    await repo.fetchPlan('l1');
    server.requests.clear();
    final again = await repo.fetchPlan('l1');
    expect(again.seats.single.id, 's1');
    expect(server.requests, isEmpty);
  });

  for (final table in ['offices', 'desks', 'seats', 'plan_images']) {
    test('a failed $table read, beside the others, fails the whole plan and '
        'caches no part of it', () async {
      final server = _Server()..failing.add(table);
      final repo = SupabaseFloorPlanRepository(
        server.client(),
        InMemoryCacheStore(),
      );
      await expectLater(
        repo.fetchPlan('l1'),
        throwsA(isA<PostgrestException>()),
      );
      // It failed while the other three were in flight with it.
      expect(server.mostInFlight, 4);
      // Nothing partial was kept: the next open reads all four again.
      server
        ..failing.clear()
        ..requests.clear();
      final plan = await repo.fetchPlan('l1');
      expect(server.requests, hasLength(4));
      expect(plan.seats.single.id, 's1');
    });
  }

  test(
    'two reads failing together fail the plan once, nothing unhandled',
    () async {
      // A second error among parallel reads must not escape as an uncaught
      // async error: the test zone would fail this test if it did.
      final server = _Server()..failing.addAll({'offices', 'seats'});
      final repo = SupabaseFloorPlanRepository(
        server.client(),
        InMemoryCacheStore(),
      );
      await expectLater(
        repo.fetchPlan('l1'),
        throwsA(isA<PostgrestException>()),
      );
      await Future<void>.delayed(Duration.zero);
    },
  );

  test('every floor of a business asked for at once is four reads, and each floor gets what stands on it', () async {
    final demo = DemoFixture.build().floorPlan;
    expect(demo.levels.length, greaterThan(1));
    final server = _Server.of(demo);
    final cache = InMemoryCacheStore();
    final repo = SupabaseFloorPlanRepository(server.client(), cache);
    final read = await Future.wait([for (final level in demo.levels) repo.fetchPlan(level.id)]);
    for (final (at, level) in demo.levels.indexed) {
      expect(read[at], _byId(await demo.fetchPlan(level.id)), reason: level.name);
    }
    expect(server.requests, hasLength(4));
    expect(server.criticalPath, 1);
    // Each floor is kept by itself, without what was embedded: opened again, none is read.
    server.requests.clear();
    await Future.wait([for (final level in demo.levels) repo.fetchPlan(level.id)]);
    expect(server.requests, isEmpty);
    final kept = (await cache.get('plan:${demo.levels.first.id}'))!.payload as Map;
    expect((kept['seats'] as List).where((s) => (s as Map).containsKey('desks')), isEmpty);
  });

  test('a failed read of several floors fails each of them, and each can be read again by itself', () async {
    final demo = DemoFixture.build().floorPlan;
    final server = _Server.of(demo, failing: {'desks'});
    final repo = SupabaseFloorPlanRepository(server.client(), InMemoryCacheStore());
    await Future.wait([
      for (final level in demo.levels) expectLater(repo.fetchPlan(level.id), throwsA(isA<PostgrestException>())),
    ]);
    server
      ..failing.clear()
      ..requests.clear();
    final first = demo.levels.first.id;
    expect(await repo.fetchPlan(first), _byId(await demo.fetchPlan(first)));
    expect(server.requests, hasLength(4));
  });

  test(
    'the Demo ground floor reads with the same content the Demo shows',
    () async {
      final demo = DemoFixture.build().floorPlan;
      final ground = demo.levels.firstWhere(
        (l) => l.name == DemoNames.of(DemoName.groundFloor),
      );
      final shown = await demo.fetchPlan(ground.id);
      expect(shown.seats, isNotEmpty);
      // Every level of the Demo on the server: the level filters must pick
      // exactly the ground floor's rooms, desks, seats and images.
      expect(demo.levels.length, greaterThan(1));
      final server = _Server.of(demo);
      final repo = SupabaseFloorPlanRepository(
        server.client(),
        InMemoryCacheStore(),
      );
      final read = await repo.fetchPlan(ground.id);
      expect(read, _byId(shown));
      expect(server.criticalPath, 1);
    },
  );

  testWidgets('a plan read that fails beside the others shows its banner, '
      'and Try again shows the plan', (tester) async {
    final plans = _ServerPlans()..failing.add('seats');
    await pumpHub(tester, floorPlans: plans);
    await _settleReads(tester);
    const banner = ValueKey('reserve-plan-unavailable');
    expect(find.byKey(banner), findsOneWidget);
    expect(find.byKey(const ValueKey('reserve-plan-canvas')), findsNothing);
    plans.failing.clear();
    await tester.tap(
      find.descendant(of: find.byKey(banner), matching: find.text('Try again')),
    );
    await _settleReads(tester);
    expect(find.byKey(banner), findsNothing);
    expect(find.byKey(const ValueKey('reserve-plan-canvas')), findsOneWidget);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4822 — the plan loads fast: one level is four tables read, the images read
// beside the rooms rather than after the seats, and a second open of the
// same level is answered from the cache without a read.
import 'dart:convert';

import 'package:deskilo/core/demo/data/stores.dart';
import 'package:deskilo/features/plan/data/supabase_floor_plan_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _tables = <String, List<Map<String, Object?>>>{
  'offices': [
    {
      'id': 'o1', 'workspace_id': 'ws-1', 'level_id': 'l1', 'name': 'Room',
      'color': 0, 'bookable_as_whole': false, 'x': 0, 'y': 0, 'w': 30, 'h': 20,
    },
  ],
  'desks': [
    {
      'id': 'd1', 'workspace_id': 'ws-1', 'office_id': 'o1', 'name': 'Desk',
      'x': 2, 'y': 2, 'w': 12, 'h': 4,
    },
  ],
  'seats': [
    {
      'id': 's1', 'workspace_id': 'ws-1', 'desk_id': 'd1', 'name': 'A1',
      'x': 2, 'y': 2, 'orientation': 'n', 'chair': 'standard',
      'amenities': <String>[],
    },
  ],
  'plan_images': [],
};

class _Server {
  final requests = <String>[];
  int inFlight = 0;
  int mostInFlight = 0;
  bool failImages = false;

  SupabaseClient client() => SupabaseClient(
        'https://plan.example',
        'sb_publishable_plan',
        authOptions: const AuthClientOptions(autoRefreshToken: false),
        httpClient: MockClient((request) async {
          final table = request.url.pathSegments.last;
          requests.add(table);
          inFlight++;
          if (inFlight > mostInFlight) mostInFlight = inFlight;
          // Let every read that is already started overlap with this one.
          await Future<void>.delayed(Duration.zero);
          inFlight--;
          if (failImages && table == 'plan_images') {
            return http.Response('{"message":"down"}', 400, request: request);
          }
          final offset =
              int.parse(request.url.queryParameters['offset'] ?? '0');
          final rows = _tables[table] ?? const <Map<String, Object?>>[];
          final page = offset >= rows.length
              ? const <Map<String, Object?>>[]
              : rows.sublist(offset);
          return http.Response(jsonEncode(page), 200,
              headers: {'content-type': 'application/json'},
              request: request);
        }),
      );
}

void main() {
  test('one level: four tables, the images beside the rooms', () async {
    final server = _Server();
    final repo =
        SupabaseFloorPlanRepository(server.client(), InMemoryCacheStore());
    final plan = await repo.fetchPlan('l1');
    expect(plan.seats.single.id, 's1');
    // One page and the empty page that ends it per table with rows; the
    // empty image table ends on its first page.
    expect(server.requests, hasLength(7));
    expect(server.requests.toSet(),
        {'offices', 'desks', 'seats', 'plan_images'});
    // The images did not wait for the seats: two reads were in flight.
    expect(server.mostInFlight, 2);
    expect(server.requests.indexOf('plan_images'),
        lessThan(server.requests.indexOf('seats')));
  });

  test('the second open of a level reads nothing', () async {
    final server = _Server();
    final repo =
        SupabaseFloorPlanRepository(server.client(), InMemoryCacheStore());
    await repo.fetchPlan('l1');
    server.requests.clear();
    final again = await repo.fetchPlan('l1');
    expect(again.seats.single.id, 's1');
    expect(server.requests, isEmpty);
  });

  test('a failed image read fails the plan read, never a plan without '
      'its images', () async {
    final server = _Server()..failImages = true;
    final repo =
        SupabaseFloorPlanRepository(server.client(), InMemoryCacheStore());
    await expectLater(repo.fetchPlan('l1'), throwsA(isA<PostgrestException>()));
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The categories of a business against its server: the activity and its two lists are read, a list that fails is not taken
// for an empty one, a server from before the activities still gives the names, and a rename or a move sends the name and the
// place alone.
import 'dart:convert';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/money/data/supabase_service_category_repository.dart';
import 'package:deskilo/features/money/domain/service_category.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _row = {'id': 'c1', 'code': 'c_1', 'label': 'Lessons', 'sort_order': 10, 'built_in': false, 'retired_at': null};

void main() {
  late List<Map<String, Object?>> sent;

  /// The repository against a server that answers each table or function by its name.
  SupabaseServiceCategoryRepository answering((int, Object?) Function(String name, String? columns) answer) {
    sent = [];
    final client = SupabaseClient(
      'http://localhost:54321',
      'anon',
      httpClient: MockClient((request) async {
        if (request.method == 'POST') sent.add((jsonDecode(request.body) as Map).cast());
        final (status, body) = answer(request.url.pathSegments.last, request.url.queryParameters['select']);
        return http.Response(jsonEncode(body), status, request: request, headers: {
          'content-type': 'application/json',
          // the server's own count of the rows, which ends the read of a list
          if (body is List) 'content-range': body.isEmpty ? '*/0' : '0-${body.length - 1}/${body.length}',
        });
      }),
    );
    addTearDown(client.dispose);
    return SupabaseServiceCategoryRepository(client);
  }

  const activity = {
    ..._row,
    'variant': 'languages',
    'words': {'en': {'sessionPractitionersTitle': 'Tutors'}},
    'session_cancel_hours': 24,
  };

  test('reads the activity with its rooms and its teachers', () async {
    final repo = answering((name, _) => (200, switch (name) {
      'service_categories' => [activity, {..._row, 'id': 'c2', 'code': 'c_2', 'label': 'Yoga'}],
      'service_category_rooms' => [{'category_id': 'c1', 'room_id': 'r1'}, {'category_id': 'c1', 'room_id': 'r2'}],
      _ => [{'category_id': 'c1', 'practitioner_id': 'p1'}],
    }));
    final [lessons, yoga] = await repo.categories('ws');
    expect(lessons.activity.variant, 'languages');
    expect(lessons.activity.words, {'en': {'sessionPractitionersTitle': 'Tutors'}});
    expect(lessons.activity.rules, {ActivityRule.cancelHours: 24});
    expect(lessons.activity.roomIds, {'r1', 'r2'});
    expect(lessons.activity.practitionerIds, {'p1'});
    expect(yoga.activity.roomIds, isEmpty);
    expect(yoga.activity.practitionerIds, isEmpty);
  });

  test('a list that fails is unknown, not empty', () async {
    final repo = answering((name, _) => switch (name) {
      'service_categories' => (200, [activity]),
      'service_category_rooms' => (500, {'message': 'down', 'code': 'XX000'}),
      _ => (200, <Object?>[]),
    });
    final lessons = (await repo.categories('ws')).single;
    expect(lessons.activity.roomIds, isNull);
    expect(lessons.activity.practitionerIds, isEmpty);
  });

  test('a server from before the activities gives the names', () async {
    final repo = answering((name, columns) => columns!.contains('variant')
        ? (400, {'message': 'column service_categories.variant does not exist', 'code': PgCode.undefinedColumn})
        : (200, [_row]));
    final lessons = (await repo.categories('ws')).single;
    expect(lessons.label, 'Lessons');
    expect((lessons.activity.variant, lessons.activity.roomIds), (null, null));
  });

  test('a rename and a move send the name and the place alone, an activity what changed', () async {
    final repo = answering((_, _) => (200, activity));
    await repo.save('ws', id: 'c1', label: 'Courses', requestId: 'r');
    await repo.save('ws', id: 'c1', label: 'Courses', sortOrder: 20, requestId: 'r');
    await repo.save('ws', id: 'c1', label: 'Courses', activity: {'variant': null, 'room_ids': <String>[]}, requestId: 'r');
    expect([for (final s in sent) s['p_category']], [
      {'id': 'c1', 'label': 'Courses'},
      {'id': 'c1', 'label': 'Courses', 'sort_order': 20},
      {'id': 'c1', 'label': 'Courses', 'variant': null, 'room_ids': <Object?>[]},
    ]);
  });
}

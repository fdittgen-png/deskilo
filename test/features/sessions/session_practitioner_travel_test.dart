// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The minutes a practitioner needs between two places are read from their own table: who is answered no row has none, a
// server from before the table still lists the practitioners, and any other failure of the reading is a failure.
import 'dart:convert';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/sessions/data/supabase_session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException, SupabaseClient;

/// The practitioners read from a server that has Ana and Tom and answers the reading of the minutes with [status] and [body].
Future<Map<String, int>> _read(Object body, {int status = 200}) async {
  final client = SupabaseClient(
    'http://localhost',
    'key',
    httpClient: MockClient((request) async {
      http.Response answer(Object body, int status) => http.Response(jsonEncode(body), status,
          request: request, headers: {'content-type': 'application/json; charset=utf-8', 'content-range': '0-1/2'});
      return switch (request.url.pathSegments.last) {
        'session_practitioners' => answer(const [
            {'id': 'p-ana', 'display_name': 'Ana', 'public_consent': true, 'revision': 1},
            {'id': 'p-tom', 'display_name': 'Tom', 'public_consent': true, 'revision': 1},
          ], 200),
        'session_practitioner_travel' => answer(body, status),
        _ => answer(const <Object>[], 200),
      };
    }),
  );
  addTearDown(client.dispose);
  final people = await SupabaseSessionResources(client).practitioners('w-1');
  return {for (final p in people) p.id: p.travelMinutes};
}

void main() {
  test('a practitioner has the minutes of their row, and none without one', () async {
    expect(await _read(const [{'practitioner_id': 'p-ana', 'minutes': 45}]), {'p-ana': 45, 'p-tom': 0});
  });

  test('whoever is answered no row reads the practitioners without minutes', () async {
    expect(await _read(const <Object>[]), {'p-ana': 0, 'p-tom': 0});
  });

  test('a server from before the table lists the practitioners', () async {
    for (final code in [PgCode.pgrstTableNotFound, PgCode.undefinedTable]) {
      expect(await _read({'code': code, 'message': 'no table', 'details': null, 'hint': null}, status: 404), {'p-ana': 0, 'p-tom': 0});
    }
  });

  test('a save names the minutes only when they are given', () async {
    final sent = <Map<String, Object?>>[];
    final client = SupabaseClient(
      'http://localhost',
      'key',
      httpClient: MockClient((request) async {
        final saving = request.url.pathSegments.last == 'session_practitioner_save_v1';
        if (saving) sent.add(jsonDecode(request.body) as Map<String, Object?>);
        final Object body = saving
            ? 'p-ana'
            : [
                if (request.url.pathSegments.last == 'session_practitioners')
                  {'id': 'p-ana', 'display_name': 'Ana', 'public_consent': true, 'revision': 1},
              ];
        return http.Response(jsonEncode(body), 200,
            request: request, headers: {'content-type': 'application/json; charset=utf-8', 'content-range': '0-0/1'});
      }),
    );
    addTearDown(client.dispose);
    final repository = SupabaseSessionResources(client);
    await repository.savePractitioner('w-1', const PractitionerDraft(displayName: 'Ana'), id: 'p-ana');
    await repository.savePractitioner('w-1', const PractitionerDraft(displayName: 'Ana', travelMinutes: 0), id: 'p-ana');
    expect(sent.first.containsKey('p_travel_minutes'), isFalse, reason: 'a server from before the minutes takes this save');
    expect(sent.last['p_travel_minutes'], 0, reason: 'taken back to none');
  });

  test('another failure of the reading is not taken for no minutes', () async {
    await expectLater(_read({'code': PgCode.insufficientPrivilege, 'message': 'refused', 'details': null, 'hint': null}, status: 403),
        throwsA(isA<PostgrestException>()));
  });
}

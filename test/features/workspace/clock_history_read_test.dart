// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the date reads its history as a plain read: right after a new date the call may still carry the one before
// it, and the server lets only reads through with an older date.
import 'package:deskilo/features/workspace/data/supabase_workspace_clock_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  test('the history of a business is asked for with GET', () async {
    final asked = <http.Request>[];
    final client = SupabaseClient('http://localhost', 'key', httpClient: MockClient((request) async {
      asked.add(request);
      return http.Response('{"days": [], "changes": []}', 200, headers: {'content-type': 'application/json'}, request: request);
    }));
    addTearDown(client.dispose);

    final history = await SupabaseWorkspaceClockRepository((_) => client).history('ws-1');

    expect(history.changes, isEmpty);
    expect(asked.single.method, 'GET');
    expect(asked.single.url.path, endsWith('/rpc/workspace_clock_days_v1'));
    expect(asked.single.url.queryParameters, {'p_workspace_id': 'ws-1'});
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the sale of a pass sends to the server: `settled` without a reason, `credit` with the reason of a pass that is
// valid at once and paid later.
import 'dart:convert';

import 'package:deskilo/features/sessions/data/supabase_session_desk_tasks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  for (final (reason, policy, sent) in const [
    (null, 'settled', null),
    (' Pays at the end of the month ', 'credit', 'Pays at the end of the month'),
  ]) {
    test('a pass is sold $policy', () async {
      final bodies = <Object?>[];
      final client = SupabaseClient(
        'http://localhost',
        'key',
        httpClient: MockClient((request) async {
          bodies.add(jsonDecode(request.body));
          return http.Response('{}', 200, headers: {'content-type': 'application/json'}, request: request);
        }),
      );
      addTearDown(client.dispose);
      await SupabaseDeskTasks(client).sell('ws', requestId: 'r', holderId: 'h', productId: 'p', creditReason: reason);
      expect(bodies.single, {
        'p_workspace_id': 'ws',
        'p_request_id': 'r',
        'p_holder': 'h',
        'p_product_id': 'p',
        'p_policy': policy,
        'p_reason': sent,
      });
    });
  }
}

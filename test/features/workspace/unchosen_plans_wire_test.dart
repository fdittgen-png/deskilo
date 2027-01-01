// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The plans nobody chose and the plan of a person the desk adds, as they cross
// the wire: what is sent is what was seen and chosen.
import 'dart:convert';

import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/workspace/data/supabase_workspace_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// A repository whose server gives [answer] to every call and keeps what was
/// sent, by function.
({SupabaseWorkspaceRepository repository, Map<String, Object?> sent}) _wire(
  Object answer,
) {
  final sent = <String, Object?>{};
  final client = SupabaseClient(
    'https://canonical.example',
    'test-key',
    httpClient: MockClient((request) async {
      sent[request.url.pathSegments.last] = jsonDecode(request.body);
      return http.Response(
        jsonEncode(answer),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      );
    }),
  );
  addTearDown(client.dispose);
  return (repository: SupabaseWorkspaceRepository(client), sent: sent);
}

void main() {
  test('the list is read, and taking it away sends the list that was seen',
      () async {
    final read = _wire({
      'people': [
        {'member_id': 'm-1', 'share': 100, 'monthly_minor': 25000},
      ],
      'monthly_minor': 25000,
      'revision': 'r-7',
    });
    final seen = await read.repository.fetchUnchosenPlans('ws-1');
    expect(read.sent['unchosen_plans_v1'], {'p_workspace_id': 'ws-1'});
    expect(seen.people.single.memberId, 'm-1');
    expect(seen.people.single.share, 100);
    expect(seen.people.single.monthlyMinor, 25000);
    expect(seen.monthlyMinor, 25000);

    final clear = _wire({'changed': 1, 'waiting': 0, 'replayed': false});
    final done = await clear.repository.clearUnchosenPlans('ws-1', seen);
    expect(done, (changed: 1, waiting: 0));
    expect(clear.sent['unchosen_plans_clear_v1'], {
      'p_workspace_id': 'ws-1',
      'p_revision': 'r-7',
      'p_members': ['m-1'],
    });
  });

  test('a person the desk adds is sent with the chosen share, else none',
      () async {
    final f = _wire('m-9');
    await f.repository.createManagedMember('ws-1', PersonalInfo.empty, requestId: 'r-1');
    expect((f.sent['create_managed_member']! as Map)['p_share'], 0);
    await f.repository
        .createManagedMember('ws-1', PersonalInfo.empty, share: 50, requestId: 'r-2');
    expect((f.sent['create_managed_member']! as Map)['p_share'], 50);
  });
}

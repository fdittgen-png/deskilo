// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A change of a member's status as it crosses the wire: with its request id, and as the released apps send it to a server
// that takes none yet. The Demo answers a repeated request as the server does.
import 'dart:convert';

import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/core/validation/pending_validation.dart';
import 'package:deskilo/features/workspace/data/supabase_workspace_repository.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../helpers/mock_providers.dart';

/// A repository whose server answers a call with [answer], and what was sent to it in order.
({SupabaseWorkspaceRepository repository, List<Map<String, Object?>> sent}) _wire(
  http.Response Function(Map<String, Object?> sent) answer,
) {
  final sent = <Map<String, Object?>>[];
  final client = SupabaseClient(
    'https://canonical.example',
    'test-key',
    httpClient: MockClient((request) async {
      expect(request.url.pathSegments.last, 'request_member_status_change');
      final body = (jsonDecode(request.body) as Map).cast<String, Object?>();
      sent.add(body);
      final given = answer(body);
      return http.Response(given.body, given.statusCode, headers: {'content-type': 'application/json'}, request: request);
    }),
  );
  addTearDown(client.dispose);
  return (repository: SupabaseWorkspaceRepository(client), sent: sent);
}

/// The two parameters every released app sends.
const _released = {'p_member_id': 'ben', 'p_status': 'exited'};

void main() {
  test('the request id goes along', () async {
    final w = _wire((_) => http.Response('{"pending": false}', 200));
    await w.repository.updateMemberStatus('ben', MemberStatus.exited, requestId: 'r-1');
    expect(w.sent, [
      {..._released, 'p_request_id': 'r-1'},
    ]);
  });

  test('a server that takes no request id yet gets the released call', () async {
    final w = _wire(
      (sent) => sent.containsKey('p_request_id')
          ? http.Response('{"code": "PGRST202", "message": "no such function"}', 404)
          : http.Response('{"pending": true, "event_id": "e-1"}', 200),
    );
    await expectLater(
      w.repository.updateMemberStatus('ben', MemberStatus.exited, requestId: 'r-1'),
      throwsA(isA<PendingValidationException>()),
    );
    expect(w.sent, [
      {..._released, 'p_request_id': 'r-1'},
      _released,
    ]);
  });

  test('a refusal is passed on and not sent a second time', () async {
    final w = _wire((_) => http.Response('{"code": "DKG30", "message": "this request id already holds another request"}', 400));
    await expectLater(
      w.repository.updateMemberStatus('ben', MemberStatus.exited, requestId: 'r-1'),
      throwsA(isA<PostgrestException>()),
    );
    expect(w.sent, hasLength(1));
  });

  test('the Demo answers a repeated request as before and refuses its id for another change', () async {
    final space = FakeWorkspaceRepository.withWorkspace()
      ..otherMembers.add(
        const Member(
          id: 'ben',
          workspaceId: 'ws-1',
          userId: 'user-ben',
          isAdmin: false,
          isOwner: false,
          status: MemberStatus.active,
        ),
      );
    MemberStatus status() => space.otherMembers.firstWhere((m) => m.id == 'ben').status;
    await space.updateMemberStatus('ben', MemberStatus.exited, requestId: 'r-1');
    await space.updateMemberStatus('ben', MemberStatus.active, requestId: 'r-2');
    await space.updateMemberStatus('ben', MemberStatus.exited, requestId: 'r-1');
    expect(status(), MemberStatus.active);
    await expectLater(
      space.updateMemberStatus('ben', MemberStatus.paused, requestId: 'r-1'),
      throwsA(isA<Refusal>()),
    );
    expect(status(), MemberStatus.active);
  });
}

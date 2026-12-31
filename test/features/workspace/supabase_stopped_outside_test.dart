// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sources that ask together are one request to the server, each gets its own rows, and an older server has nothing to tell.
import 'dart:convert';

import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/features/workspace/data/supabase_stopped_outside.dart';
import 'package:deskilo/features/workspace/domain/stopped_outside.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show AuthClientOptions, SupabaseClient;

/// A client whose server answers [status] with [body] and notes each request in [asked].
SupabaseClient _client(int status, Object? body, List<Object?> asked) => SupabaseClient(
  'https://stopped.example',
  'sb_publishable_stopped',
  authOptions: const AuthClientOptions(autoRefreshToken: false),
  httpClient: MockClient((request) async {
    asked.add(jsonDecode(request.body));
    return http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: request);
  }),
);

void main() {
  test('two sources are one request, and each has its own rows', () async {
    final asked = <Object?>[];
    final repository = SupabaseStoppedOutside(_client(200, {
      'cardPayments': [
        {'id': 'p-1', 'what': 'requested', 'since': '2026-12-10T08:00:00Z', 'minor': 2400, 'currency': 'EUR', 'count': 1, 'target': null},
        {'id': 'p-2', 'what': 'a word of a newer server', 'since': null, 'count': 1},
      ],
    }, asked));
    final [cards, mails] = await Future.wait([
      repository.of('ws-1', StoppedSource.cardPayments),
      repository.of('ws-1', StoppedSource.invoiceMails),
    ]);
    expect(asked, [
      {'p_workspace_id': 'ws-1', 'p_sources': ['cardPayments', 'invoiceMails']},
    ]);
    expect(cards.map((r) => (r.id, r.what, r.minor)), [('p-1', StoppedKind.requested, 2400), ('p-2', StoppedKind.unknown, null)]);
    expect(cards.first.since, DateTime.utc(2026, 12, 10, 8));
    expect(mails, isEmpty);
    await repository.of('ws-1', StoppedSource.cardPayments);
    expect(asked, hasLength(2), reason: 'a later question is a request of its own');
  });

  test('a refused membership is read apart from an ended one, and what was settled by its kind', () {
    Map<String, Object?> row({required bool ended}) => {
      'server': 'https://home.example', 'ended': ended, 'since': '2026-12-10T08:00:00Z', 'count': 2, 'messages': ['r-1', 'r-2'],
    };
    final [goesOn, ended] = [
      for (final e in [false, true]) RefusedStatuses.membership(JsonReader.of(row(ended: e), context: 'test')),
    ];
    expect((goesOn.kind, goesOn.count, goesOn.again), (ServerMessageKind.membership, 2, false));
    expect(goesOn.messages, ['r-1', 'r-2']);
    expect((ended.kind, ended.since), (ServerMessageKind.endedMembership, DateTime.utc(2026, 12, 10, 8)));
    ServerMessageKind? settled(String? kind) => SettledStatuses.fromJson(
      JsonReader.of({'server': 'https://home.example', 'count': 1, 'note': 'x', 'kind': ?kind}, context: 'test'),
    ).kind;
    expect([settled('endedMembership'), settled(null)], [ServerMessageKind.endedMembership, null]);
  });

  test('a server without the read has nothing to tell', () async {
    final repository = SupabaseStoppedOutside(_client(404, {'code': PgCode.pgrstFunctionNotFound, 'message': 'no such function'}, []));
    expect(await repository.of('ws-1', StoppedSource.cardPayments), isEmpty);
    expect(await repository.refused(), isEmpty);
  });
}

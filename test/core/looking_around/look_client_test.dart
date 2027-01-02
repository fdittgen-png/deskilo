// SPDX-License-Identifier: AGPL-3.0-or-later
//
// How a visitor's calls leave: without an account, with the header, three at a time, and never to change anything.
import 'dart:async';
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/core/looking_around/data/look_client.dart';
import 'package:deskilo/core/looking_around/data/look_scenario.dart';
import 'package:deskilo/core/looking_around/data/look_visit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import 'look_samples.dart';

http.Response _refused(String reason, int status) => http.Response(
  jsonEncode({'code': DkCode.dkr38, 'message': 'no', 'details': '{"reason" : "$reason"}'}),
  status,
  headers: const {'content-type': 'application/json'},
);

void main() {
  final sent = <http.Request>[];
  final ends = <LookEnd>[];
  setUp(() {
    sent.clear();
    ends.clear();
  });

  SupabaseClient client(Future<http.Response> Function(http.Request) answer, {LookVisit? visit}) => lookSupabaseClient(
    origin: 'https://server.example',
    publicKey: 'public-key',
    visit: visit ?? sampleVisit(),
    transport: MockClient((request) {
      sent.add(request);
      return answer(request);
    }),
    onEnd: ends.add,
  );

  Future<http.Response> nothing(http.Request r) async =>
      http.Response('[]', 200, headers: const {'content-type': 'application/json'}, request: r);

  test('the app takes the visitor for the person whose sight they have, and no account leaves it', () async {
    final c = client(nothing);
    expect(c.auth.currentUser?.id, sampleOwner);
    expect(c.auth.currentSession?.isExpired, isFalse);
    await c.from('invoices').select();
    expect(sent.single.headers[lookHeader], '$sampleMill/owner/visit-1');
    expect(sent.single.headers['Authorization'], 'Bearer public-key');
    expect(sent.single.headers.values.join(), isNot(contains(c.auth.currentSession!.accessToken)));
  });

  test('a change of a table does not leave, and says why', () async {
    final c = client(nothing);
    for (final write in [
      () => c.from('invoices').insert({'a': 1}),
      () => c.from('invoices').update({'a': 1}).eq('id', 1),
      () => c.from('invoices').upsert({'a': 1}),
      () => c.from('invoices').delete().eq('id', 1),
    ]) {
      Object? said;
      try {
        await write();
      } on Object catch (e) {
        said = e;
      }
      expect(serverErrorCode(said!), DkCode.dkr38);
      expect(lookReasonOf(serverErrorDetails(said)), LookReason.lookOnly);
    }
    expect(sent, isEmpty);
  });

  test('files, sign-in and the functions of the server are not asked', () async {
    final c = client(nothing);
    await expectLater(c.storage.from('logos').download('a.png'), throwsA(anything));
    await expectLater(c.auth.signInWithPassword(email: 'a@b.example', password: 'x'), throwsA(anything));
    await expectLater(c.functions.invoke('send-mail'), throwsA(anything));
    expect(sent, isEmpty);
  });

  test('no more than three calls are under way, and the others follow', () async {
    final gates = <Completer<http.Response>>[];
    final c = client((_) {
      gates.add(Completer());
      return gates.last.future;
    });
    final calls = [for (var i = 0; i < 7; i++) c.from('t$i').select()];
    final all = Future.wait(calls.map((call) => call.then((rows) => rows.length)));
    await pumpEventQueue();
    expect(gates, hasLength(lookCallsAtOnce));
    for (var done = 0; done < 7; done++) {
      gates[done].complete(await nothing(sent[done]));
      await pumpEventQueue();
      expect(gates.length, (done + 1 + lookCallsAtOnce).clamp(0, 7));
    }
    expect(await all, List.filled(7, 0));
  });

  test('a call the server had no room for goes again with the same words, and then gives up', () async {
    final waits = <Duration>[];
    var busy = 2;
    final asked = <String>[];
    Future<http.Response> answer(http.Request r) async {
      asked.add(r.body);
      return busy-- > 0 ? _refused('busy', 429) : http.Response('{"a":1}', 200);
    }

    final c = LookClient(MockClient(answer), says: 'x', pause: (wait) async => waits.add(wait));
    http.Request call() => http.Request('POST', Uri.parse('https://server.example/rest/v1/rpc/read_v1'))..body = '{"p":1}';
    expect((await c.send(call())).statusCode, 200);
    expect(asked, List.filled(3, '{"p":1}'));
    expect(waits, hasLength(2));
    expect(waits.last, greaterThan(waits.first));

    busy = 1000;
    final gaveUp = await c.send(call());
    expect(gaveUp.statusCode, 429);
    expect(await gaveUp.stream.bytesToString(), contains('busy'));
  });

  test('the end of a visit is told, by its reason; another refusal is none', () async {
    for (final (reason, status, end) in [
      ('visit_over', 401, LookEnd.over),
      ('not_shown', 403, LookEnd.closed),
      ('not_listed', 403, null),
    ]) {
      ends.clear();
      await expectLater(client((_) async => _refused(reason, status)).rpc<Object?>('read_v1'), throwsA(anything));
      expect(ends, [?end], reason: reason);
    }
  });

  test('an answer of the gateway without a reason is handed on', () async {
    await expectLater(client((_) async => http.Response('<html>', 403)).from('t').select(), throwsA(anything));
    expect(ends, isEmpty);
  });

  test('the header of the visitor is written in one place only', () {
    // look_visit.dart names it, and look_client.dart is the only one that sends it
    expect(lookHeader, 'x-deskilo-look');
    expect(sampleVisit().at(sampleScenario().businesses.last).header, '$sampleForge/owner/visit-1');
    expect(sampleVisit().at(sampleScenario().businesses.first, sight: LookSight.member).person, sampleMember);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A save names what its form showed: the same save after a lost answer is the same request, a refusal names the values that
// moved, and a server without the function gets the save of the last release.
import 'dart:convert';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/data/seen_saver.dart';
import 'package:deskilo/core/failure/saved_as_seen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  const changes = SeenChanges(seen: {'city': 'Paris'}, changed: {'city': 'Lyon'});

  /// Saves [changes] against a server that gives [answers] one after the other; what was sent is added to [sent].
  SeenSaver saver(List<http.Response Function()> answers, List<Map<String, Object?>> sent) => SeenSaver(
    SupabaseClient('http://localhost', 'key', httpClient: MockClient((request) async {
      sent.add((jsonDecode(request.body) as Map).cast<String, Object?>());
      return answers.removeAt(0)();
    })),
  );
  Future<Object?> save(SeenSaver saver) =>
      saver.save('save_supplier_v2', record: const {'p_supplier_id': 's'}, changes: changes, released: () async => 'released');
  http.Response said(int status, Object body) => http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json'}, request: http.Request('POST', Uri.parse('http://localhost')));

  test('the same save after a lost answer is the same request, the one after an answer is not', () async {
    final sent = <Map<String, Object?>>[];
    final it = saver([() => throw http.ClientException('lost'), () => said(200, {'id': 's'}), () => said(200, {'id': 's'})], sent);
    await expectLater(save(it), throwsA(anything));
    await save(it);
    await save(it);
    expect(sent.first, containsPair('p_seen', {'city': 'Paris'}));
    expect(sent.first, containsPair('p_changes', {'city': 'Lyon'}));
    expect(sent[1]['p_request_id'], sent[0]['p_request_id']);
    expect(sent[2]['p_request_id'], isNot(sent[0]['p_request_id']));
  });

  test('a refusal names the value, who changed it and what counts with it', () async {
    final detail = jsonEncode({
      'reason': 'changed_meanwhile',
      'fields': [{'field': 'city', 'now': 'Metz', 'changed_by': 'Ada', 'changed_at': '2026-12-24T10:00:00Z', 'also': {'x': 1}}],
    });
    final it = saver([() => said(409, {'code': DkCode.dk409, 'message': 'changed', 'details': detail})], []);
    await expectLater(
      save(it),
      throwsA(isA<ValuesChangedMeanwhile>().having((e) => (e.values.single.seen, e.values.single.now, e.values.single.changedBy, e.values.single.also['x']), 'value', ('Paris', 'Metz', 'Ada', 1))),
    );
  });

  test('a server without the function gets the save of the last release', () async {
    final it = saver([() => said(404, {'code': PgCode.pgrstFunctionNotFound, 'message': 'no function'})], []);
    expect(await save(it), 'released');
  });
}

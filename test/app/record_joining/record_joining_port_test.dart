// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Joining two records: the app has words for all the server can say, and the Demo refuses as the server does.
import 'dart:io';

import 'package:deskilo/app/record_joining/record_join_words.dart';
import 'package:deskilo/core/demo/data/demo_record_joinings.dart';
import 'package:deskilo/core/parties/record_joining.dart';
import 'package:deskilo/features/money/data/supabase_record_joinings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

/// A customer without anything that speaks against a joining.
DemoJoinRecord record({String number = '1', Map<String, String> fields = const {}, bool isMember = false}) => (
  number: number,
  fields: fields,
  moves: const {'passes': 2},
  invoices: 14,
  pastClasses: 3,
  hasLogin: false,
  isMember: isMember,
);

/// Matches a call the server refused, where [says] holds for what it answered.
Matcher refusedWith(bool Function(({List<String> reasons, bool stale, List<String> used}) answer) says) =>
    throwsA(predicate<Object>((e) => switch (recordJoinRefusalOf(e)) { final r? => says(r), null => false }));

void main() {
  test('every reason and every kind of the migration is known here, and none besides', () {
    final sql = File('supabase/migrations/1441_records_join.sql').readAsStringSync();
    String rowsOf(String text) =>
        text.substring(text.indexOf('-- BEGIN MEMBER COLUMN ROWS'), text.indexOf('-- END MEMBER COLUMN ROWS'));
    // the connections with businesses on other servers came later, with rows of their own
    final rows = rowsOf(sql) + rowsOf(File('supabase/migrations/1490_links_across_servers.sql').readAsStringSync());
    Set<String> found(String text, String pattern) => {for (final m in RegExp(pattern).allMatches(text)) m[1]!};
    final reasons = {
      ...found(sql, r"v_no := v_no \|\| '([a-z_]+)'"),
      ...found(sql, r"'refused', jsonb_build_array\('([a-z_]+)'\)"),
      ...found(rows, r"'(?:goes|either)', '(?:[^']|'')*', '([a-z_]+)'"),
      ...found(rows, r", '([a-z_]+)', '(?:goes|either)'\)"),
      // the two details that are compared name themselves
      ...RegExp('[a-z_]+').allMatches(RegExp(r"v_key in array array\[([^\]]+)\]").firstMatch(sql)![1]!).map((m) => m[0]!),
    };
    expect(recordJoinReasonWords.keys.toSet(), reasons);
    // a table that came later brings its row with it
    final later = [
      for (final f in Directory('supabase/migrations').listSync().whereType<File>())
        if (f.path.endsWith('_goods_free_of_vat.sql')) f.readAsStringSync(),
    ].single;
    expect(recordJoinKinds, {...found(rows, r"'moves', '([a-z_]+)'"), ...found(later, r"'member_id', 'moves', '([a-z_]+)'")});
  });

  test('the answer of the server is read, and what the reader does not see stays unsaid', () {
    final way = {
      'refused': <String>[], 'moves': {'passes': 2, 'bookings': 1}, 'open': null, 'revision': 'r1',
      'stay': {'invoices': null, 'past_classes': 4},
    };
    final read = RecordJoinPreview.fromJson({
      'one': 'a', 'other': 'b', 'numbers': {'a': 12, 'b': 9}, 'not_shown': ['email'],
      'differs': {'city': {'one': 'Lyon', 'other': ''}}, 'one_stays': way, 'other_stays': {...way, 'refused': ['vat_id']},
    });
    expect((read.preselected, read.differs['city']), ('a', (one: 'Lyon', other: '')));
    expect(read.notShown, ['email']);
    expect((read.oneStays.effect.moves['passes'], read.oneStays.effect.invoices, read.oneStays.open), (2, null, null));
  });

  test('a refusal of the server keeps every reason, also one this app does not know', () async {
    final client = SupabaseClient('http://localhost', 'k', httpClient: MockClient((request) async => Response(
      '{"code": "DKU22", "message": "no", "details": "{\\"reasons\\": [\\"vat_id\\", \\"new_reason\\"]}", "hint": null}',
      400,
      headers: const {'content-type': 'application/json'},
      request: request,
    )));
    await expectLater(
      SupabaseRecordJoinings(client).join('w', stays: 'a', goes: 'b', revision: 'r', requestId: 'q'),
      refusedWith((r) => r.reasons.join(' ') == 'vat_id new_reason'),
    );
  });

  test('with both ways free the older number stays', () async {
    final demo = DemoRecordJoinings(recordOf: (_, id) => record(number: id == 'a' ? '12' : '9'));
    expect((await demo.preview('w', one: 'a', other: 'b')).preselected, 'b');
  });

  test('the same request joins once, a changed record is read again, and a used pass keeps the two together', () async {
    var city = 'Lyon';
    final demo = DemoRecordJoinings(recordOf: (_, id) => record(fields: {'city': id == 'a' ? city : 'Paris'}));
    final read = await demo.preview('w', one: 'a', other: 'b');
    Future<RecordJoined> join(String revision) =>
        demo.join('w', stays: 'a', goes: 'b', revision: revision, requestId: 'q');
    city = 'Nice';
    await expectLater(join(read.oneStays.revision), refusedWith((r) => r.stale));
    final fresh = (await demo.preview('w', one: 'a', other: 'b')).oneStays.revision;
    final done = await join(fresh);
    expect((await join(fresh)).id, done.id);
    expect(await demo.joinedInto('w'), {'b': 'a'});
    demo.usedSince[done.id] = ['session_entitlements'];
    await expectLater(
      demo.separate('w', joiningId: done.id, requestId: 's'),
      refusedWith((r) => r.used.single == 'session_entitlements'),
    );
    demo.usedSince.clear();
    await demo.separate('w', joiningId: done.id, requestId: 's');
    expect(await demo.open('w'), isEmpty);
  });

  test('a member that would go and two VAT numbers are refused with both reasons', () async {
    final demo = DemoRecordJoinings(
      recordOf: (_, id) => record(isMember: id == 'b', fields: {'vat_id': id == 'a' ? 'FR 1' : 'FR2'}),
    );
    final read = await demo.preview('w', one: 'a', other: 'b');
    expect(read.oneStays.refused, ['member_goes', 'vat_id']);
    expect(read.otherStays.refused, ['vat_id']);
  });
}

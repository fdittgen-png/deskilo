// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The numbers of two records that are joined: what the one that stays has none of is taken over and given back, a login keeps
// its own profile, and the page says which of the two happens.
import 'package:deskilo/app/record_joining/record_join_words.dart';
import 'package:deskilo/core/demo/data/demo_record_joinings.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/parties/record_joining.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';
import 'record_join_kit.dart';

final _en = AppLocalizationsEn();

/// Two records kept in memory, a without numbers and b with both; a has a login when [login] is set.
({DemoRecordJoinings joinings, Map<String, Map<String, String>> records}) _two({bool login = false}) {
  final records = {
    'a': <String, String>{'last_name': 'Martin'},
    'b': <String, String>{'last_name': 'Martin', 'vat_id': 'FR11111111111', 'legal_id': '111111111'},
  };
  return (
    records: records,
    joinings: DemoRecordJoinings(
      recordOf: (_, id) => (
        number: id, fields: Map.of(records[id]!), moves: const {}, invoices: 0, pastClasses: 0,
        hasLogin: login && id == 'a', isMember: false,
      ),
      enter: (_, id, numbers) => records[id]!.addAll(numbers),
    ),
  );
}

/// Joins b into a.
Future<RecordJoined> _join(DemoRecordJoinings joinings) async {
  final seen = await joinings.preview('ws', one: 'a', other: 'b');
  return joinings.join('ws', stays: 'a', goes: 'b', revision: seen.oneStays.revision, requestId: 'r-1');
}

void main() {
  test('the record that stays takes the numbers it has none of, and a separation gives them back', () async {
    final (:joinings, :records) = _two();
    final seen = await joinings.preview('ws', one: 'a', other: 'b');
    expect(seen.differs['vat_id'], (one: '', other: 'FR11111111111'));
    expect(seen.oneStays.effect.takes, ['legal_id', 'vat_id']);
    expect(seen.otherStays.effect.takes, isEmpty, reason: 'b has its own');
    final done = await _join(joinings);
    expect((records['a']!['vat_id'], records['b']!['vat_id']), ('FR11111111111', 'FR11111111111'));
    await joinings.separate('ws', joiningId: done.id, requestId: 's-1');
    expect((records['a']!['vat_id'], records['a']!['legal_id']), ('', ''));
  });

  test('a number that was corrected since stays after a separation', () async {
    final (:joinings, :records) = _two();
    final done = await _join(joinings);
    records['a']!['vat_id'] = 'FR22222222222';
    await joinings.separate('ws', joiningId: done.id, requestId: 's-1');
    expect((records['a']!['vat_id'], records['a']!['legal_id']), ('FR22222222222', ''));
  });

  test('a record with a login takes nothing: its number stays apart', () async {
    final (:joinings, :records) = _two(login: true);
    final done = await _join(joinings);
    expect(done.effect.takes, isEmpty);
    expect(done.effect.apart, ['legal_id', 'vat_id']);
    expect(records['a']!.containsKey('vat_id'), isFalse);
  });

  test('the answer of the server is read, and one of an older server names no numbers', () {
    Map<String, Object?> done(Map<String, Object?> more) => {'id': 'j', 'stays': 'a', 'goes': 'b', 'moves': <String, Object?>{}, ...more};
    final now = RecordJoined.fromJson(done({'takes': ['vat_id'], 'apart': ['legal_id']})).effect;
    expect([now.takes, now.apart], [['vat_id'], ['legal_id']]);
    final before = RecordJoined.fromJson(done(const {})).effect;
    expect([...before.takes, ...before.apart], isEmpty);
  });

  test('two records whose details are not all shown come without a revision, and with the reason', () {
    final way = RecordJoinWay.fromJson(
      JsonReader.of(const {'refused': ['details_not_seen'], 'moves': <String, Object?>{}, 'stay': {'invoices': null}, 'open': null, 'revision': null}, context: 'test'),
    );
    expect((way.revision, way.refused.single), ('', 'details_not_seen'));
  });

  testWidgets('what is taken over is said in words', (tester) async {
    late List<String> said;
    await pumpApp(
      tester,
      Builder(
        builder: (context) {
          said = recordJoinStayTexts(
            _en,
            personalFormatOf(context),
            const RecordJoinWay(
              refused: [], open: null, revision: '',
              effect: RecordJoinEffect(moves: {}, invoices: 0, pastClasses: 0, takes: ['vat_id']),
            ),
          );
          return const SizedBox.shrink();
        },
      ),
    );
    expect(said, [_en.recordJoinTakes(recordFieldLabel(_en, 'vat_id'))]);
  });

  testWidgets('the page shows the number on one side, none on the other, and that it stays with the record that goes', (tester) async {
    await JoinKit(annaFields: const {'city': 'Paris'}, customerFields: const {'city': 'Paris', 'vat_id': 'FR 7'}).pump(tester);
    await tapAndSettle(tester, find.byKey(const ValueKey('record-join-open')));
    await tapAndSettle(tester, find.byKey(const ValueKey('record-join-choice-c-1')));
    final row = find.byKey(const ValueKey('record-join-field-vat_id'));
    expect(find.descendant(of: row, matching: find.text('FR 7')), findsOneWidget);
    expect(find.descendant(of: row, matching: find.text(recordFieldValue(_en, 'vat_id', ''))), findsOneWidget);
    expect(find.text(_en.recordJoinApart(recordFieldLabel(_en, 'vat_id'))), findsOneWidget);
  });
}

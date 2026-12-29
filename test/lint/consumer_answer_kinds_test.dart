// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The kinds of value of the answers a business cannot do without: sign-in,
// bookings, invoices, the till and the doors. The notes in
// contracts/consumer/answers say for each name of an answer what kind of value
// it has and in which cases it is empty or missing; the database tests
// *_answers_<area>.sql hold real answers to them. Here, without a database:
//
// - the notes in the database tests are those of the JSON files,
// - what a released app reads is still there, of its kind, and not empty or
//   missing where it was not: the notes of today are held against those that
//   stand in the contract of the release,
// - the comparison finds a change that was planted, and passes an addition.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/consumer_contract/answer_blocks.dart';
import '../../tool/consumer_contract/answer_notes.dart';
import '../../tool/consumer_contract/answer_releases.dart';

/// The JSON object in the file at [path].
Map<String, Object?> _object(String path) => jsonDecode(File(path).readAsStringSync()) as Map<String, Object?>;

/// An answer of a function like the state of an invoice's e-mails, before and
/// after a change that a test makes.
Map<String, Object?> _state({String recipient = 'text', List<Map<String, Object?>> sends = const []}) => {
  'available': sends.isNotEmpty,
  'recipient': recipient,
  'sends': sends,
  'left': 3,
};

/// The answers of the two cases, each time made anew: a business without a
/// sender, and one with two sends.
Map<String, Object?> _answers() => {
  'no sender': _state(recipient: ''),
  'two sends': _state(sends: [
    {'id': 'a', 'state': 'sent'},
    {'id': 'b', 'state': 'failed'},
  ]),
};

/// The paths the reader of the planted release reads.
const _read = {'available', 'recipient', 'sends[].id', 'left'};

/// The planted release: its reader and what its own server answered.
Map<String, Object?> _release() => {
  'source': 'v1.0.0+7',
  'answers': {
    'mail_state': {'MailState a.dart': [..._read]},
  },
  'answer_kinds': {'mail_state': AnswerNotes.of(_answers(), _read).toJson()},
};

/// What the planted release finds when [change] was made to the answers.
List<AnswerFinding> _after(void Function(Map<String, Object?> none, Map<String, Object?> two) change) {
  final answers = _answers();
  change(answers['no sender']! as Map<String, Object?>, answers['two sends']! as Map<String, Object?>);
  return differencesFrom(_release(), {'mail_state': AnswerNotes.of(answers, _read)});
}

/// The elements of the list "sends" in [answer].
List<Map<String, Object?>> _sendsOf(Map<String, Object?> answer) => answer['sends']! as List<Map<String, Object?>>;

void main() {
  final notes = notesByFunction();
  final releases = [for (final f in releaseContracts()) _object(f.path)];
  final meant = [
    for (final line in jsonDecode(File('contracts/consumer/answers_meant.json').readAsStringSync()) as List)
      line as Map<String, Object?>,
  ];

  group('the notes', () {
    test('stand for five areas, each with the rule by which its functions were chosen', () {
      expect(noteAreas(), ['accounts', 'bookings', 'doors', 'invoices', 'till']);
      for (final area in noteAreas()) {
        expect((_object('$notesFolder/$area.json')['chosen']! as String).trim(), isNotEmpty, reason: area);
        expect(functionsOf(area).length, greaterThan(7), reason: area);
      }
      final all = [for (final a in noteAreas()) ...functionsOf(a).keys];
      expect(all.toSet(), hasLength(all.length), reason: 'a function stands in one area');
    });

    test('in the database tests are those of the JSON files', () {
      for (final area in noteAreas()) {
        final path = testOfArea(area);
        final sql = File(path).readAsStringSync();
        expect(
          sql == withBlock(sql, blockOf(area)),
          isTrue,
          reason:
              '$path does not hold the notes of $notesFolder/$area.json or the functions of '
              'tool/consumer_contract/answer_notes.sql; write them there: dart run tool/consumer_answers.dart --write',
        );
      }
    });

    test('of a list come from a case with two elements, but for the lists an answer never fills twice', () {
      final short = <String>[
        for (final MapEntry(key: function, value: n) in notes.entries)
          for (final MapEntry(key: path, value: note) in n.paths.entries)
            if (note.kind == 'list' && !note.elementsKnown) '$function $path',
      ];
      expect(
        short,
        ['class_feed_v1 teachers'],
        reason: 'what stands in these lists is not known; ask in a case with two elements',
      );
    });
  });

  test('what a release reads is still there and of its kind, or the difference is meant', () {
    expect(
      judged([for (final r in releases) ...differencesFrom(r, notes)], meant),
      isEmpty,
      reason:
          'an app that is installed would read these answers wrongly. Give the value as it was, beside the new one; '
          'where the difference is meant, contracts/consumer/answers_meant.json has a line for it with release, '
          'function, path, difference (gone, kind, empty or missing) and reason',
    );
  });

  test('each release says of every noted function it calls whether its kinds are known', () {
    for (final r in releases) {
      final known = (r['answer_kinds']! as Map<String, Object?>).keys.toSet();
      final open = (r['answer_kinds_not_known']! as List).cast<String>().toSet();
      final called = (r['functions']! as Map<String, Object?>).keys.toSet();
      expect(known.intersection(open), isEmpty, reason: '${r['source']}');
      expect(
        known.union(open),
        called.intersection(notes.keys.toSet()),
        reason:
            '${r['source']}: ask a database with the migrations of that tag, or put the function under '
            'answer_kinds_not_known (dart run tool/consumer_answers.dart --release)',
      );
    }
  });

  test('the contract of a new release takes the notes of its tree, and of a tree without notes those it had', () {
    final called = {'invoice_email_state_v1': null, 'unknown_v1': null};
    final fresh = <String, Object?>{'functions': called};
    putKinds(fresh, '.', null);
    expect((fresh['answer_kinds']! as Map<String, Object?>).keys, ['invoice_email_state_v1']);
    expect(fresh['answer_kinds_not_known'], isEmpty);

    final old = <String, Object?>{'functions': called};
    putKinds(old, 'test/lint', {'answer_kinds': const {'invoice_email_state_v1': 'kept'}, 'answer_kinds_not_known': const ['unknown_v1']});
    expect(old['answer_kinds'], {'invoice_email_state_v1': 'kept'});
    expect(old['answer_kinds_not_known'], ['unknown_v1']);
  });

  group('the comparison', () {
    test('passes answers that stayed as they were', () {
      expect(_after((none, two) {}), isEmpty);
    });

    test('names release, function, path and reader of a name that moved into the elements of a list', () {
      final found = _after((none, two) {
        none.remove('available');
        two.remove('available');
        for (final s in _sendsOf(two)) {
          s['available'] = true;
        }
      });
      expect(
        '${found.single}',
        'release v1.0.0+7, mail_state, available: was flag, no noted answer has it any more, read by MailState a.dart',
      );
    });

    test('finds a name that only the second element lost', () {
      final found = _after((none, two) => _sendsOf(two)[1].remove('id'));
      expect(
        '${found.single}',
        'release v1.0.0+7, mail_state, sends[].id: was always there, can be missing in "two sends", read by MailState a.dart',
      );
    });

    test('finds a value that is empty in one case only', () {
      final found = _after((none, two) => none['recipient'] = null);
      expect(
        '${found.single}',
        'release v1.0.0+7, mail_state, recipient: was never empty there, can be empty in "no sender", '
        'read by MailState a.dart',
      );
    });

    test('finds a number that became text', () {
      final found = _after((none, two) {
        none['left'] = '3';
        two['left'] = '3';
      });
      expect('${found.single}', 'release v1.0.0+7, mail_state, left: was number, is text, read by MailState a.dart');
    });

    test('finds another kind within a list of plain values', () {
      AnswerNotes missing(Object value) => AnswerNotes.of({
        'only': {
          'missing': [value, value],
        },
      }, {'missing'});
      final release = {
        'source': 'v1.0.0+7',
        'answers': {
          'ready': {'Ready a.dart': ['missing']},
        },
        'answer_kinds': {'ready': missing('text').toJson()},
      };
      expect(differencesFrom(release, {'ready': missing('text')}), isEmpty);
      expect(
        '${differencesFrom(release, {'ready': missing(1)}).single}',
        'release v1.0.0+7, ready, missing[]: was text, is number, read by Ready a.dart',
      );
    });

    test('passes a name that was only added, and one that nobody reads and that went', () {
      expect(
        _after((none, two) {
          none['added'] = 1;
          for (final s in _sendsOf(two)) {
            s
              ..remove('state')
              ..['added'] = null;
          }
        }),
        isEmpty,
      );
    });

    test('finds an answer that has no notes any more', () {
      final found = differencesFrom(_release(), const {});
      expect({for (final f in found) f.difference}, {AnswerDifference.gone});
      expect({for (final f in found) f.path}, containsAll(_read));
    });

    test('a new case may be empty where the release knew an empty value, and nowhere else', () {
      final answers = _answers()..['a new case'] = _state();
      (answers['a new case']! as Map<String, Object?>)['recipient'] = null;
      List<AnswerFinding> against(Map<String, Object?> release) =>
          differencesFrom(release, {'mail_state': AnswerNotes.of(answers, _read)});
      expect(against(_release()).single.difference, AnswerDifference.empty);

      final knew = _answers();
      (knew['no sender']! as Map<String, Object?>)['recipient'] = null;
      (answers['no sender']! as Map<String, Object?>)['recipient'] = null;
      expect(
        against(_release()..['answer_kinds'] = {'mail_state': AnswerNotes.of(knew, _read).toJson()}),
        isEmpty,
      );
    });

    test('a meant difference passes with its line, and a line without a difference fails', () {
      final found = _after((none, two) => none['recipient'] = null);
      final line = {
        'release': 'v1.0.0+7',
        'function': 'mail_state',
        'path': 'recipient',
        'difference': 'empty',
        'reason': 'planted',
      };
      expect(judged(found, [line]), isEmpty);
      expect(judged(const [], [line]).single, startsWith('take the line out'));
      expect(judged(found, [{...line, 'difference': 'missing'}]), hasLength(2), reason: 'another kind of difference');
      expect(judged(const [], [{...line}..remove('difference')]), isEmpty, reason: 'a line about a name is not judged here');
    });
  });
}

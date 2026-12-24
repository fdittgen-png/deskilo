// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The rules of the disposal without a page: what is due by the business's own day and what is to review, a run that
// judges every record again and names each once, one answer for one request id, what an answer that did not come leaves
// open, and the answers of the server read, a newer word among them.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/members/application/client_record_disposal_commands.dart';
import 'package:deskilo/features/members/domain/client_record.dart';
import 'package:deskilo/features/members/domain/client_record_disposal.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import 'client_record_disposal_kit.dart';

/// A refusal with [code] and, when given, [details].
Matcher _refused(String code, [String? details]) => throwsA(
  isA<PostgrestException>().having((e) => e.code, 'code', code).having((e) => e.details, 'details', details ?? anything),
);

void main() {
  late Keeper keeper;
  late DisposalDoor door;
  late DateTime now;
  late bool open;

  setUp(() {
    keeper = Keeper();
    now = DateTime.utc(2026, 12, 24, 12);
    open = true;
    door = DisposalDoor(keeper, now: () => now, mayAdminister: (_) => open);
  });

  /// The records due today, or on [day], as [id: day].
  Future<Map<String, DateTime>> due([DateTime? day]) async => {
    for (final d in (await door.preview('ws-1', day: day)).due) d.record.recordId: d.dueOn,
  };

  /// Why each record to review is.
  Future<Map<String, DisposalReviewReason>> review([DateTime? day]) async => {
    for (final r in (await door.preview('ws-1', day: day)).toReview) r.record.recordId: r.reason,
  };

  group('what is due', () {
    test('counts months from the business day of creation, to the end of a shorter month', () async {
      final erase = policyOf(DisposalAction.erase);
      // half past eleven in the evening of 9 March in London is the tenth in Paris
      keeper
        ..keep(recordOf('late', 'Ada', policy: erase, created: DateTime.utc(2025, 3, 9, 23, 30)))
        ..keep(recordOf('leap', 'Ben', policy: erase, created: DateTime.utc(2024, 2, 29, 12)));
      expect(await due(), {'late': DateTime(2026, 3, 10), 'leap': DateTime(2025, 2, 28)});
    });

    test('starts on its day by the business clock and not before', () async {
      keeper.keep(recordOf('a', 'Ada', policy: policyOf(DisposalAction.erase)));
      now = DateTime.utc(2026, 3, 9, 22, 30);
      expect(await due(), isEmpty);
      now = DateTime.utc(2026, 3, 9, 23, 30);
      expect(await due(), {'a': DateTime(2026, 3, 10)});
    });

    test('counts from the last contact where the policy says so, and waits for a session to come', () async {
      final contact = policyOf(DisposalAction.erase, contact: true);
      keeper
        ..keep(recordOf('seen', 'Ada', policy: contact, contact: DateTime.utc(2025, 6, 1, 12)))
        ..keep(recordOf('never', 'Ben', policy: contact))
        ..keep(recordOf('comes', 'Cleo', policy: contact, toCome: true));
      expect(await due(), {'never': DateTime(2026, 3, 10), 'seen': DateTime(2026, 6)});
    });

    test('an archived record is done where its policy archives, and due where it erases', () async {
      keeper
        ..keep(recordOf('kept', 'Ada', policy: policyOf(DisposalAction.archive), state: ClientRecordState.archived))
        ..keep(recordOf('goes', 'Ben', policy: policyOf(DisposalAction.erase), state: ClientRecordState.archived));
      expect((await due()).keys, ['goes']);
    });

    test('an erased membership is due whatever the policy says, and a held record comes last', () async {
      keeper
        ..keep(recordOf('held', 'Ada', policy: policyOf(DisposalAction.erase), held: true, created: DateTime.utc(2020)))
        ..keep(recordOf('left', '', erased: DateTime.utc(2026, 12, 1, 12)))
        ..keep(recordOf('a', 'Cleo', policy: policyOf(DisposalAction.erase)));
      final preview = await door.preview('ws-1');
      expect([for (final d in preview.due) d.record.recordId], ['a', 'left', 'held']);
      expect(preview.due[1].cause, DisposalCause.membershipErasure);
      expect(preview.due[1].action, DisposalAction.erase);
      expect([for (final d in preview.due) d.choosable], [true, true, false]);
    });

    test('names the reason of each record no policy disposes of', () async {
      keeper
        ..keep(recordOf('none', 'Ada'))
        ..keep(recordOf('retired', 'Ben', policy: policyOf(DisposalAction.erase, retired: true)))
        ..keep(recordOf('later', 'Cleo', policy: policyOf(DisposalAction.erase, from: DateTime(2027))))
        ..keep(recordOf('moved', 'Dan', policy: policyOf(DisposalAction.erase, version: 2)))
        ..keep(recordOf('open', 'Eve', policy: policyOf(DisposalAction.erase, months: null)));
      expect(await review(), {
        'none': DisposalReviewReason.noPolicy,
        'retired': DisposalReviewReason.policyRetired,
        'later': DisposalReviewReason.policyNotInForce,
        'moved': DisposalReviewReason.policyChanged,
        'open': DisposalReviewReason.noPeriod,
      });
      expect(await due(), isEmpty);
      expect((await due(DateTime(2027))).keys, ['later'], reason: 'in force on the later day');
    });

    test('is asked for today or a later day, by whoever administers the records, two hundred at a time', () async {
      for (var i = 0; i < 203; i++) {
        keeper.keep(recordOf('r$i', 'Client $i', policy: policyOf(DisposalAction.erase)));
      }
      final preview = await door.preview('ws-1');
      expect((preview.due.length, preview.dueTotal), (200, 203));
      expect((preview.today, preview.looksAhead), (DateTime(2026, 12, 24), false));
      expect((await door.preview('ws-1', day: DateTime(2026, 12, 25))).looksAhead, isTrue);
      await expectLater(door.preview('ws-1', day: DateTime(2026, 12, 23)), _refused(DkCode.dko01, 'day'));
      open = false;
      await expectLater(door.preview('ws-1'), _refused(DkCode.dkn01));
    });
  });

  group('a run', () {
    test('judges every record again and names each once', () async {
      final erase = policyOf(DisposalAction.erase);
      for (final id in ['done', 'changed', 'held', 'early', 'review', 'gone', 'broken']) {
        keeper.keep(recordOf(id, id, policy: erase));
      }
      final chosen = (await door.preview('ws-1')).due;
      keeper
        ..keep(recordOf('changed', 'changed', policy: erase, revision: 2))
        ..keep(recordOf('held', 'held', policy: erase, held: true))
        ..keep(recordOf('early', 'early', policy: policyOf(DisposalAction.erase, months: 24)))
        ..keep(recordOf('review', 'review', policy: policyOf(DisposalAction.erase, retired: true)))
        ..records.remove('gone')
        ..broken.add('broken');
      final answer = await door.run('ws-1', chosen, requestId: 'r-1');
      DisposalLeftOutReason? left(String id) => switch (answer.of(id)) {
        DisposalLeftOut(:final reason) => reason,
        _ => null,
      };
      expect(answer.results.keys.toSet(), {for (final c in chosen) c.record.recordId});
      expect(answer.of('done'), isA<DisposalDone>().having((d) => d.action, 'action', DisposalAction.erase));
      expect(left('changed'), DisposalLeftOutReason.changed);
      expect(left('held'), DisposalLeftOutReason.held);
      expect(left('early'), DisposalLeftOutReason.notDue);
      expect(left('review'), DisposalLeftOutReason.toReview);
      expect(left('gone'), DisposalLeftOutReason.gone);
      expect(answer.of('broken'), isA<DisposalFailed>());
      expect(answer.of('unasked'), isA<DisposalUntold>());
      expect(keeper.done, {'done': DisposalAction.erase});
    });

    test('has one answer for one request id, and none for a list it does not take', () async {
      keeper
        ..keep(recordOf('a', 'Ada', policy: policyOf(DisposalAction.anonymise)))
        ..keep(recordOf('b', 'Ben', policy: policyOf(DisposalAction.anonymise)));
      final chosen = (await door.preview('ws-1')).due;
      final first = await door.run('ws-1', chosen, requestId: 'r-1');
      expect(await door.run('ws-1', chosen, requestId: 'r-1'), same(first));
      await expectLater(door.run('ws-1', [chosen.first], requestId: 'r-1'), _refused(DkCode.dkg07));
      await expectLater(door.run('ws-1', const [], requestId: 'r-2'), _refused(DkCode.dko01, 'records'));
      await expectLater(door.run('ws-1', [chosen.first, chosen.first], requestId: 'r-3'), _refused(DkCode.dko01, 'records'));
      open = false;
      await expectLater(door.run('ws-1', chosen, requestId: 'r-1'), _refused(DkCode.dkn01));
    });
  });

  group('sending', () {
    /// An intent for one record that is due.
    Future<DisposalIntent> intent() async {
      keeper.keep(recordOf('a', 'Ada', policy: policyOf(DisposalAction.erase)));
      return DisposalIntent((await door.preview('ws-1')).due);
    }

    Future<DisposalSent> send(DisposalIntent intent) => ClientRecordDisposalCommands(door).run('ws-1', intent);

    test('a refusal and a run the server undid did nothing', () async {
      final one = await intent();
      door.stop = 1;
      expect(await send(one), isA<DisposalRefused>().having((r) => r.refusal, 'refusal', DisposalRefusal.notDone));
      open = false;
      expect(await send(one), isA<DisposalRefused>().having((r) => r.refusal, 'refusal', DisposalRefusal.closed));
      expect(keeper.done, isEmpty);
    });

    test('after a lost answer nothing but the first answer settles it', () async {
      final one = await intent();
      door.lose = 1;
      expect(await send(one), isA<DisposalOpen>().having((o) => o.closed, 'closed', isFalse));
      door.stop = 1;
      expect(await send(one), isA<DisposalOpen>(), reason: 'only this sending was undone');
      open = false;
      expect(await send(one), isA<DisposalOpen>().having((o) => o.closed, 'closed', isTrue));
      open = true;
      final sent = await send(one);
      expect(sent, isA<DisposalAnswered>().having((a) => a.answer.of('a'), 'a', isA<DisposalDone>()));
      expect({for (final (id, _) in door.runs) id}, hasLength(1));
    });
  });

  group('the answers of the server', () {
    Map<String, Object?> row(Map<String, Object?> more) => {
      'record_id': 'r-1', 'member_id': 'm-1', 'member_name': null, 'category': 'sensitive', 'state': 'active',
      'created_at': '2025-03-10T11:00:00+00:00', 'revision': 3, 'note_revisions': 2, 'policy_id': 'p-1',
      'policy_name': 'Notes', 'policy_version': 1, 'held': false, ...more,
    };

    test('a preview is read whole', () {
      final read = DisposalPreview.fromJson({
        'today': '2026-12-24', 'day': '2027-01-01', 'due_total': 1, 'to_review_total': 1,
        'due': [row({'action': 'anonymise', 'cause': 'policy', 'due_on': '2026-03-10'})],
        'to_review': [row({'policy_version': null, 'reason': 'policy_changed', 'policy_version_now': 2})],
      });
      expect((read.today, read.day, read.looksAhead), (DateTime(2026, 12, 24), DateTime(2027), true));
      expect((read.due.single.action, read.due.single.dueOn), (DisposalAction.anonymise, DateTime(2026, 3, 10)));
      expect((read.due.single.record.memberName, read.due.single.choosable), ('', true));
      expect(read.toReview.single.reason, DisposalReviewReason.policyChanged);
    });

    test('a word this app does not know is unknown and cannot be chosen, nor a record whose hold is not said', () {
      DueRecord due(Map<String, Object?> more) =>
          DueRecord.fromJson(row({'action': 'erase', 'cause': 'policy', 'due_on': '2026-03-10', ...more}));
      expect(due({}).choosable, isTrue);
      expect(due({'action': 'seal'}).choosable, isFalse);
      expect(due({'cause': 'order'}).choosable, isFalse);
      expect(due({'held': null}).choosable, isFalse);
      expect(ReviewRecord.fromJson(row({'reason': 'paused'})).reason, DisposalReviewReason.unknown);
      final answer = DisposalAnswer.fromJson({
        'day': '2026-12-24',
        'done': [{'record_id': 'a', 'outcome': 'anonymised'}, {'record_id': 'b', 'outcome': 'sealed'}],
        'left_out': [{'record_id': 'c', 'reason': 'not_due'}, {'record_id': 'd', 'reason': 'paused'}],
        'failed': [{'record_id': 'e', 'reason': 'failed'}],
      });
      expect(answer.of('a'), isA<DisposalDone>().having((d) => d.action, 'action', DisposalAction.anonymise));
      expect(answer.of('b'), isA<DisposalDone>().having((d) => d.action, 'action', DisposalAction.unknown));
      expect(answer.of('c'), isA<DisposalLeftOut>().having((l) => l.reason, 'reason', DisposalLeftOutReason.notDue));
      expect(answer.of('d'), isA<DisposalLeftOut>().having((l) => l.reason, 'reason', DisposalLeftOutReason.unknown));
      expect(answer.of('e'), isA<DisposalFailed>());
    });
  });
}

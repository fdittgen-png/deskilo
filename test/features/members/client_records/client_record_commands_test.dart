// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 -- the client record commands, against the server's contract held in memory: a note written and corrected
// over the revision read; a second edit from the same revision refused as changed and the first kept; a page closed to
// the person refused in those words only; a write whose answer was lost sent again with the same request id and
// answered once; a consent checked before it is sent, versioned, and withdrawn by a new version.
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/members/application/client_record_commands.dart';
import 'package:deskilo/features/members/domain/client_consent.dart';
import 'package:deskilo/features/members/domain/client_record.dart';
import 'package:deskilo/features/members/domain/client_record_repository.dart';
import 'package:deskilo/features/members/providers/client_record_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_client_record_repository.dart';

const _ws = 'ws-1';

ClientNoteDraft _note(String record, int expected, String body) => ClientNoteDraft(
  recordId: record,
  noteId: 'note-1',
  expectedRevision: expected,
  category: ClientRecordCategory.operational,
  body: body,
);

void main() {
  late FakeClientRecordRepository repo;
  late ClientRecordCommands commands;
  late String record;

  setUp(() async {
    repo = FakeClientRecordRepository();
    final container = ProviderContainer(overrides: [clientRecordRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(container.dispose);
    commands = container.read(clientRecordCommandsProvider);
    record = (await commands.create(_ws, memberId: 'carla', purpose: ' Follow-up ', category: ClientRecordCategory.operational)
            as CommandDone<String>)
        .value;
  });

  group('notes', () {
    test('a note is written, then corrected over the revision read', () async {
      expect(await commands.writeNote(_ws, _note(record, 0, 'Prefers mornings')), isA<CommandDone<int>>());
      final corrected = await commands.writeNote(_ws, _note(record, 1, 'Prefers afternoons'));
      expect((corrected as CommandDone<int>).value, 2);
      expect(repo.notes['note-1'], ['Prefers mornings', 'Prefers afternoons']);
    });

    test('a second edit from the same revision is refused as changed, and the first stays', () async {
      await commands.writeNote(_ws, _note(record, 0, 'Prefers mornings'));
      await commands.writeNote(_ws, _note(record, 1, 'Prefers afternoons'));
      final late = await commands.writeNote(_ws, _note(record, 1, 'Prefers evenings'));
      expect(ClientRecordCommands.refusalOf(late), ClientRecordRefusal.changed);
      expect(repo.notes['note-1'], ['Prefers mornings', 'Prefers afternoons']);
    });

    test('a page closed to the person is refused as closed, nothing more', () async {
      repo.closedFor.add('carla');
      final outcome = await commands.writeNote(_ws, _note(record, 0, 'Prefers mornings'));
      expect(ClientRecordCommands.refusalOf(outcome), ClientRecordRefusal.closed);
      expect(repo.notes['note-1'] ?? const [], isEmpty);
    });

    test('an empty note is not sent', () async {
      final outcome = await commands.writeNote(_ws, _note(record, 0, '   '));
      expect(outcome, isA<CommandRefused<int>>());
      expect(ClientRecordCommands.refusalOf(outcome), isNull);
      expect(repo.sent, 1, reason: 'only the create reached the server');
    });

    test('a write whose answer was lost is sent again with the same request and answered once', () async {
      final attempt = ClientRecordAttempt();
      repo.loseNextAnswer = true;
      final lost = await commands.writeNote(_ws, _note(record, 0, 'Prefers mornings'), attempt: attempt);
      expect(lost, isA<CommandUnreached<int>>());
      final again = await commands.writeNote(_ws, _note(record, 0, 'Prefers mornings'), attempt: attempt);
      expect((again as CommandDone<int>).value, 1);
      expect(repo.notes['note-1'], ['Prefers mornings'], reason: 'one note, never two');
    });
  });

  test('each write stopped after a lost answer of the same content stays unknown; another content was not saved', () async {
    final attempt = ClientRecordAttempt();
    const given = ConsentDraft(purpose: 'Photos', documentVersion: 'v1', decision: ConsentDecision.given);
    final writes = <String, Future<CommandOutcome<Object>> Function()>{
      'record': () => commands.create(_ws, memberId: 'dan', purpose: 'Care', category: ClientRecordCategory.operational, attempt: attempt),
      'note': () => commands.writeNote(_ws, _note(record, 0, 'Prefers mornings'), attempt: attempt),
      'consent': () => commands.recordConsent(_ws, 'carla', given, byStaff: false, consents: const [], attempt: attempt),
    };
    for (final MapEntry(key: what, value: write) in writes.entries) {
      repo
        ..stop = false
        ..loseNextAnswer = true;
      await write();
      repo.stop = true;
      expect(await write(), isA<CommandUnreached<Object>>().having((u) => u.nothingDone, 'nothing done', isFalse), reason: what);
    }
    expect(
      await commands.writeNote(_ws, _note(record, 1, 'Prefers evenings'), attempt: attempt),
      isA<CommandUnreached<int>>().having((u) => u.nothingDone, 'nothing done', isTrue),
    );
  });

  test('a sensitive record without a policy is refused as needing one', () async {
    final outcome = await commands.create(_ws, memberId: 'carla', purpose: 'Care', category: ClientRecordCategory.sensitive);
    expect(ClientRecordCommands.refusalOf(outcome), ClientRecordRefusal.policyRequired);
  });

  group('consent', () {
    const given = ConsentDraft(purpose: 'Photos', documentVersion: 'v1', decision: ConsentDecision.given);

    test('staff say where it was given before anything is sent', () async {
      final outcome = await commands.recordConsent(_ws, 'dan', given, byStaff: true, consents: const []);
      expect(((outcome as CommandRefused).refusal.cause! as ClientRecordDraftInvalid).consentProblems,
          {ConsentProblem.evidence});
      expect(repo.sent, 1);
    });

    test('given, then withdrawn by a new version that ends it', () async {
      await commands.recordConsent(_ws, 'carla', given, byStaff: false, consents: const []);
      var read = await repo.consentsOf(_ws, 'carla');
      expect(consentGives(read, 'Photos', 'v1'), isTrue);
      expect(consentGives(read, 'Photos', 'v2'), isFalse, reason: 'a new document version is asked again');
      final withdrawn = await commands.recordConsent(_ws, 'carla',
          const ConsentDraft(purpose: 'Photos', documentVersion: 'v1', decision: ConsentDecision.withdrawn),
          byStaff: false, consents: read);
      expect((withdrawn as CommandDone<int>).value, 2);
      read = await repo.consentsOf(_ws, 'carla');
      expect(consentGives(read, 'Photos', 'v1'), isFalse);
      expect(read, hasLength(2), reason: 'the decision it ends stays');
    });

    test('a consent read before another was recorded is refused as changed', () async {
      await commands.recordConsent(_ws, 'carla', given, byStaff: false, consents: const []);
      final stale = await commands.recordConsent(_ws, 'carla',
          const ConsentDraft(purpose: 'Photos', documentVersion: 'v1', decision: ConsentDecision.refused),
          byStaff: false, consents: const []);
      expect(ClientRecordCommands.refusalOf(stale), ClientRecordRefusal.changed);
    });

    test('nothing given is not withdrawn', () async {
      final outcome = await commands.recordConsent(_ws, 'carla',
          const ConsentDraft(purpose: 'Photos', documentVersion: 'v1', decision: ConsentDecision.withdrawn),
          byStaff: false, consents: const []);
      expect(((outcome as CommandRefused).refusal.cause! as ClientRecordDraftInvalid).consentProblems,
          {ConsentProblem.nothingToWithdraw});
    });
  });

  test('a read of a closed page is an error, never an empty list', () async {
    repo.closedFor.add('carla');
    final container = ProviderContainer(overrides: [clientRecordRepositoryProvider.overrideWithValue(repo)]);
    addTearDown(container.dispose);
    await expectLater(container.read(clientRecordsOfProvider(_ws, 'carla').future), throwsA(anything));
  });
}

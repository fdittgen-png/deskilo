// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 -- the Demo's client records keep the server's rules: a note over the revision read, one answer per request
// id, a sensitive record under a policy, a withdrawal only of a consent given.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/members/data/in_memory_client_records.dart';
import 'package:deskilo/features/members/domain/client_consent.dart';
import 'package:deskilo/features/members/domain/client_record.dart';
import 'package:deskilo/features/members/domain/client_record_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

Matcher _refused(String code) => isA<PostgrestException>().having((e) => e.code, 'code', code);

void main() {
  final at = DateTime.utc(2026, 12, 18, 9);
  InMemoryClientRecords fresh() => InMemoryClientRecords(now: () => at, writer: () => 'm-staff');

  test('a record is created once per request id and read with its notes', () async {
    final repo = fresh();
    final id = await repo.create(
      'ws-1',
      memberId: 'm-1',
      purpose: 'Follow-up',
      category: ClientRecordCategory.operational,
      requestId: 'r-1',
    );
    final again = await repo.create(
      'ws-1',
      memberId: 'm-1',
      purpose: 'Follow-up',
      category: ClientRecordCategory.operational,
      requestId: 'r-1',
    );
    expect(again, id);
    expect(await repo.recordsOf('ws-1', 'm-1'), hasLength(1));
    expect(await repo.recordsOf('ws-2', 'm-1'), isEmpty);

    final draft = ClientNoteDraft(
      recordId: id,
      noteId: 'n-1',
      expectedRevision: 0,
      category: ClientRecordCategory.operational,
      body: 'First visit',
    );
    expect(await repo.writeNote('ws-1', draft, requestId: 'r-2'), 1);
    final record = await repo.read('ws-1', id);
    expect(record.memberId, 'm-1');
    expect(record.notes.single.body, 'First visit');
    expect(record.notes.single.writtenAt, at);
    expect(record.notes.single.authorMemberId, 'm-staff');
  });

  test('refusals: a stale revision, a reused request id, a sensitive record without policy, an unknown record',
      () async {
    final repo = fresh();
    final id = await repo.create(
      'ws-1',
      memberId: 'm-1',
      purpose: 'Follow-up',
      category: ClientRecordCategory.operational,
      requestId: 'r-1',
    );
    ClientNoteDraft note(int revision, String body) => ClientNoteDraft(
      recordId: id,
      noteId: 'n-1',
      expectedRevision: revision,
      category: ClientRecordCategory.operational,
      body: body,
    );
    await repo.writeNote('ws-1', note(0, 'One'), requestId: 'r-2');
    await expectLater(repo.writeNote('ws-1', note(0, 'Two'), requestId: 'r-3'), throwsA(_refused(DkCode.dko05)));
    await expectLater(repo.writeNote('ws-1', note(1, 'Two'), requestId: 'r-2'), throwsA(_refused(DkCode.dkg07)));
    expect(await repo.writeNote('ws-1', note(1, 'Two'), requestId: 'r-4'), 2);
    expect((await repo.read('ws-1', id)).notes.single.body, 'Two');

    await expectLater(
      repo.create(
        'ws-1',
        memberId: 'm-1',
        purpose: 'Treatment',
        category: ClientRecordCategory.sensitive,
        requestId: 'r-5',
      ),
      throwsA(_refused(DkCode.dkx06)),
    );
    await expectLater(repo.read('ws-1', 'no-such'), throwsA(_refused(DkCode.dkn01)));
  });

  test('consents are versioned per purpose; only a consent given is withdrawn', () async {
    final repo = fresh();
    const withdraw = ConsentDraft(purpose: 'Photos', documentVersion: 'v1', decision: ConsentDecision.withdrawn);
    await expectLater(
      repo.recordConsent('ws-1', 'm-1', withdraw, expectedVersion: 0, requestId: 'r-1'),
      throwsA(_refused(DkCode.dko01)),
    );
    const give = ConsentDraft(purpose: 'Photos', documentVersion: 'v1', decision: ConsentDecision.given);
    expect(await repo.recordConsent('ws-1', 'm-1', give, expectedVersion: 0, requestId: 'r-2'), 1);
    await expectLater(
      repo.recordConsent('ws-1', 'm-1', withdraw, expectedVersion: 0, requestId: 'r-3'),
      throwsA(_refused(DkCode.dko05)),
    );
    expect(await repo.recordConsent('ws-1', 'm-1', withdraw, expectedVersion: 1, requestId: 'r-4'), 2);
    final consents = await repo.consentsOf('ws-1', 'm-1');
    expect(consentGives(consents, 'Photos', 'v1'), isFalse);
    expect(consents.map((c) => c.source), everyElement(ConsentSource.subject));
  });
}

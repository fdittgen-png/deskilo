// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4182 -- the client record as the server answers it: a word this app does not know is read as unknown and allows no
// action; a refusal is read by its code and detail; the bounds are the columns' own.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/features/members/domain/client_consent.dart';
import 'package:deskilo/features/members/domain/client_record.dart';
import 'package:deskilo/features/members/domain/client_record_repository.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a record is read with its notes; an unknown category stays unknown', () {
    final record = ClientRecord.fromJson({
      'id': 'r1',
      'member_id': 'm1',
      'purpose': 'Follow-up',
      'category': 'operational',
      'state': 'archived',
      'revision': 3,
      'review_needed': true,
      'notes': [
        {
          'note_id': 'n1',
          'revision': 2,
          'category': 'clinical',
          'body': 'Synthetic line',
          'author_member_id': 'a',
          'written_by_member_id': 'b',
          'written_at': '2026-12-14T09:00:00Z',
        },
      ],
    });
    expect(record.summary.state, ClientRecordState.archived);
    expect(record.summary.reviewNeeded, isTrue);
    expect(record.notes.single.category, ClientRecordCategory.unknown);
    expect(record.notes.single.revision, 2);
  });

  test('a refusal is read by its code and detail', () {
    expect(ClientRecordRefusal.of(DkCode.dkn01, null), ClientRecordRefusal.closed);
    expect(ClientRecordRefusal.of(DkCode.dko05, 'note_changed'), ClientRecordRefusal.changed);
    expect(ClientRecordRefusal.of(DkCode.dkx06, 'policy_required'), ClientRecordRefusal.policyRequired);
    expect(ClientRecordRefusal.of(DkCode.dko01, 'record_archived'), ClientRecordRefusal.archived);
    expect(ClientRecordRefusal.of(DkCode.dko01, 'body'), ClientRecordRefusal.invalid);
    expect(ClientRecordRefusal.of(DkCode.dkg07, null), ClientRecordRefusal.other);
  });

  test('a note in an unknown category or beyond the bound is not sendable', () {
    ClientNoteDraft draft(String body, ClientRecordCategory c) =>
        ClientNoteDraft(recordId: 'r', noteId: 'n', expectedRevision: 0, category: c, body: body);
    expect(draft('ok', ClientRecordCategory.operational).sendable, isTrue);
    expect(draft('ok', ClientRecordCategory.unknown).sendable, isFalse);
    expect(draft('x' * (ClientRecordLimits.noteBody + 1), ClientRecordCategory.sensitive).sendable, isFalse);
  });

  test('the bounds are the columns\' checks of the client record tables', () {
    expect(
      [ClientRecordLimits.purpose, ClientRecordLimits.noteBody, ClientRecordLimits.documentVersion, ClientRecordLimits.evidence],
      [200, 20000, 100, 500],
    );
  });

  test('the latest decision decides, and only for its document version', () {
    const v1 = ClientConsent(purpose: 'Photos', documentVersion: 'v1', version: 1, decision: ConsentDecision.given,
        source: ConsentSource.staff, evidence: 'Paper form');
    const v2 = ClientConsent(purpose: 'Photos', documentVersion: 'v1', version: 2, decision: ConsentDecision.refused,
        source: ConsentSource.subject);
    expect(consentGives([v1], 'Photos', 'v1'), isTrue);
    expect(consentGives([v1], 'Photos', 'v2'), isFalse);
    expect(consentGives([v2, v1], 'Photos', 'v1'), isFalse);
    expect(ConsentSource.fromWire('robot'), ConsentSource.unknown);
  });
}

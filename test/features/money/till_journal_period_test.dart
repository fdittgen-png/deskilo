// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 -- what the server answers for a period close and an archive is read as it is, and an archive read back from
// the server's answer verifies: the server's chain and the app's verifier agree.
import 'dart:convert';

import 'package:deskilo/features/money/domain/till_journal.dart';
import 'package:deskilo/features/money/domain/till_journal_archive.dart';
import 'package:deskilo/features/money/domain/till_journal_period.dart';
import 'package:flutter_test/flutter_test.dart';

/// Entries as the server's chain writes them (counter_journal_append), from [from] on [previous].
List<Map<String, Object?>> serverEntries(
  String stream,
  List<(String, String)> kindsAndBodies, {
  int from = 1,
  String previous = tillJournalGenesis,
}) {
  final out = <Map<String, Object?>>[];
  var prev = previous;
  var position = from;
  for (final (kind, body) in kindsAndBodies) {
    final hash = tillJournalHash(
      position: position,
      previousHash: prev,
      kind: kind,
      body: body,
    );
    out.add({
      'stream': stream,
      'position': position,
      'kind': kind,
      'body': body,
      'previous_hash': prev,
      'hash': hash,
      'signature': '',
      'signature_algo': 0,
    });
    prev = hash;
    position++;
  }
  return out;
}

void main() {
  test('a period kind names its label and its entry', () {
    expect(TillPeriodKind.month.periodOf(DateTime(2026, 3, 31)), '2026-03');
    expect(TillPeriodKind.year.periodOf(DateTime(2026, 3, 31)), '2026');
    expect(TillPeriodKind.month.entryKind, TillJournalKind.monthClose);
    expect(TillPeriodKind.ofEntry('year_close'), TillPeriodKind.year);
    expect(TillPeriodKind.ofEntry('receipt'), isNull);
  });

  test("the close's answer, and a close read back from the journal", () {
    final close = TillPeriodClose.fromAnswer({
      'entry_id': 'e9',
      'position': 7,
      'hash': 'a' * 64,
      'body': {'period': '2026-11'},
      'replayed': true,
    }, TillPeriodKind.month);
    expect(
      (close.entryId, close.period, close.position, close.replayed),
      ('e9', '2026-11', 7, true),
    );
    final row = TillPeriodClose.fromRow({
      'id': 'e9',
      'kind': 'year_close',
      'body': jsonEncode({'period': '2025'}),
      'position': 8,
      'hash': 'b' * 64,
      'signature': 'sig',
    })!;
    expect(
      (row.kind, row.period, row.signed),
      (TillPeriodKind.year, '2025', true),
    );
    expect(
      TillPeriodClose.fromRow({
        'id': 'x',
        'kind': 'receipt',
        'body': '{}',
        'position': 1,
        'hash': '',
      }),
      isNull,
    );
  });

  test(
    "an archive from the server's answer verifies, mid-chain start included",
    () {
      final till = serverEntries('till:A', [
        ('till_opened', '{}'),
        ('receipt', '{"total_minor":1250}'),
        ('till_closed', '{}'),
      ]);
      final business = serverEntries('business', [
        ('day_close', '{"business_date":"2026-11-30"}'),
        ('month_close', '{"period":"2026-11"}'),
      ]);
      final data = TillJournalArchiveData.fromAnswer({
        'period': '2026-11',
        'public_key': '',
        'starts_at': {
          'till:A': {'position': 1, 'hash': till.first['hash']},
        },
        'entries': [...till.skip(1), ...business],
      });
      expect(data.entries, hasLength(4));
      final check = verifyTillJournalArchive(data.toBytes());
      expect(
        check.verified,
        isTrue,
        reason: '${check.archiveFaults} ${check.findings}',
      );
      expect(check.period, '2026-11');
    },
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 — the till journal's verifier: a removed, changed or reordered entry is
// found, in a chain and in an archive read back; the archive is the same bytes
// for the same entries.
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:deskilo/features/money/domain/till_journal.dart';
import 'package:deskilo/features/money/domain/till_journal_archive.dart';
import 'package:flutter_test/flutter_test.dart';

/// A chain as the server writes it: positions from [from], each on the last hash.
List<TillJournalEntry> chain(
  String stream,
  List<(String, String)> kindsAndBodies, {
  int from = 1,
  String previous = tillJournalGenesis,
}) {
  final out = <TillJournalEntry>[];
  var prev = previous;
  var position = from;
  for (final (kind, body) in kindsAndBodies) {
    final hash = tillJournalHash(
      position: position,
      previousHash: prev,
      kind: kind,
      body: body,
    );
    out.add(
      TillJournalEntry(
        stream: stream,
        position: position,
        kind: kind,
        body: body,
        previousHash: prev,
        hash: hash,
      ),
    );
    prev = hash;
    position++;
  }
  return out;
}

TillJournalEntry edited(TillJournalEntry e, String body) => TillJournalEntry(
  stream: e.stream,
  position: e.position,
  kind: e.kind,
  body: body,
  previousHash: e.previousHash,
  hash: e.hash,
);

final day = chain('till:A', [
  ('till_opened', '{"float_minor":10000}'),
  ('receipt', '{"number":"T1-0001","total_minor":1250}'),
  ('duplicata', '{"number":"T1-0001","copy_no":1}'),
  (
    'correction',
    '{"number":"T1-0002","corrects":"T1-0001","total_minor":-1250}',
  ),
  ('till_closed', '{"counted_minor":10000}'),
  ('day_close', '{"business_date":"2026-12-03","grand_total_minor":1250}'),
]);

Set<TillJournalFault> faults(List<TillJournalFinding> f) => {
  for (final x in f) x.fault,
};

void main() {
  test("the app's hash is the database's, byte for byte (counter_journal_hash on dev, accents included)", () {
    expect(
      tillJournalHash(
        position: 1,
        previousHash: tillJournalGenesis,
        kind: 'receipt',
        body: '{"label": "Café", "number": "T1-0001", "total_minor": 1250}',
      ),
      'd8f964507de1a1eccc96bd6a01c76b9d6ca3656bfcf255e04f94485893725776',
    );
  });

  test('a chain as the server writes it verifies', () {
    expect(verifyTillJournal(day), isEmpty);
  });

  test('two streams interleaved verify each on its own', () {
    final other = chain('till:B', [
      ('till_opened', '{}'),
      ('receipt', '{"number":"T2-0001"}'),
    ]);
    expect(
      verifyTillJournal([day[0], other[0], day[1], other[1], ...day.skip(2)]),
      isEmpty,
    );
  });

  test('a removed entry is a gap and a broken link', () {
    final f = verifyTillJournal([...day.take(2), ...day.skip(3)]);
    expect(faults(f), {TillJournalFault.gap, TillJournalFault.broken});
    expect(f.first.position, 4);
  });

  test('a changed body no longer hashes to its hash', () {
    final f = verifyTillJournal([
      day[0],
      edited(day[1], '{"number":"T1-0001","total_minor":125}'),
      ...day.skip(2),
    ]);
    expect(f.map((x) => (x.fault, x.position)), [
      (TillJournalFault.changed, 2),
    ]);
  });

  test('a changed body re-hashed breaks the next link', () {
    final forged = chain(
      'till:A',
      [('receipt', '{"total_minor":125}')],
      from: 2,
      previous: day[0].hash,
    ).single;
    final f = verifyTillJournal([day[0], forged, ...day.skip(2)]);
    expect(f.map((x) => (x.fault, x.position)), [(TillJournalFault.broken, 3)]);
  });

  test('two entries swapped are out of order', () {
    final f = verifyTillJournal([day[0], day[2], day[1], ...day.skip(3)]);
    expect(
      faults(f),
      containsAll([
        TillJournalFault.outOfOrder,
        TillJournalFault.gap,
        TillJournalFault.broken,
      ]),
    );
  });

  test('a journal that starts mid-chain needs its start', () {
    final later = day.skip(3).toList();
    expect(
      faults(verifyTillJournal(later)),
      contains(TillJournalFault.badStart),
    );
    expect(
      verifyTillJournal(
        later,
        startsAt: {'till:A': (position: 3, hash: day[2].hash)},
      ),
      isEmpty,
    );
  });

  test('a kind this build does not know is named', () {
    final odd = chain('till:A', [('drawer_kicked', '{}')]);
    expect(faults(verifyTillJournal(odd)), {TillJournalFault.unknownKind});
  });

  group('archive', () {
    final later = day.skip(3).toList();
    final starts = {'till:A': (position: 3, hash: day[2].hash)};

    test('read back, it verifies and holds the entries', () {
      final check = verifyTillJournalArchive(
        buildTillJournalArchive(
          entries: later,
          period: '2026-12',
          startsAt: starts,
        ),
      );
      expect(check.verified, isTrue);
      expect(check.period, '2026-12');
      expect(check.entries.map((e) => e.hash), later.map((e) => e.hash));
    });

    test('the same entries are the same bytes', () {
      final bytes = buildTillJournalArchive(entries: day, period: '2026-12');
      expect(buildTillJournalArchive(entries: day, period: '2026-12'), bytes);
      // Golden: a change to the format, the notice or the zip layout changes this digest. Move it with the format version
      // (format 2 and notice 1, #4930).
      expect(sha256.convert(bytes).toString(), '07feac671077dfe8dc97efddd02c0dc6f57677638ff0200889ef9865dc01d979');
    });

    test('a journal edited inside the archive is a digest mismatch and a changed entry', () {
      final forged = [
        day[0],
        edited(day[1], '{"number":"T1-0001","total_minor":125}'),
        ...day.skip(2),
      ];
      final good = verifyTillJournalArchive(
        buildTillJournalArchive(entries: day, period: 'p'),
      );
      expect(good.verified, isTrue);
      // The manifest of the real journal over the forged lines: build both, swap the journal.
      final check = verifyTillJournalArchive(_swapJournal(day, forged));
      expect(check.archiveFaults, [TillJournalArchiveFault.digestMismatch]);
      expect(faults(check.findings), {TillJournalFault.changed});
    });

    test('an entry dropped from the archive is a count mismatch and a gap', () {
      final check = verifyTillJournalArchive(
        _swapJournal(day, [...day.take(2), ...day.skip(3)]),
      );
      expect(
        check.archiveFaults,
        containsAll([
          TillJournalArchiveFault.digestMismatch,
          TillJournalArchiveFault.countMismatch,
        ]),
      );
      expect(faults(check.findings), contains(TillJournalFault.gap));
    });

    test('what is not a zip is unreadable', () {
      expect(verifyTillJournalArchive(utf8.encode('not a zip')).archiveFaults, [TillJournalArchiveFault.unreadable]);
    });

    test('a journal line that is not JSON is a format error for the caller to trace', () {
      final bad = Archive()
        ..addFile(ArchiveFile(tillJournalArchiveManifest, 2, utf8.encode('{}')))
        ..addFile(ArchiveFile(tillJournalArchiveJournal, 5, utf8.encode('{oops')));
      expect(() => verifyTillJournalArchive(ZipEncoder().encode(bad)), throwsFormatException);
    });

    test('a zip without the journal is unreadable', () {
      final other = Archive()..addFile(ArchiveFile('notes.txt', 2, utf8.encode('hi')));
      expect(verifyTillJournalArchive(ZipEncoder().encode(other)).archiveFaults, [
        TillJournalArchiveFault.unreadable,
      ]);
    });
  });
}

/// The archive of [real] with its journal replaced by [forged]'s lines.
List<int> _swapJournal(
  List<TillJournalEntry> real,
  List<TillJournalEntry> forged,
) {
  final source = ZipDecoder().decodeBytes(
    buildTillJournalArchive(entries: real, period: 'p'),
  );
  final out = Archive();
  for (final f in source.files) {
    final bytes = f.name == tillJournalArchiveJournal
        ? utf8.encode(tillJournalLines(forged))
        : f.content;
    out.addFile(ArchiveFile(f.name, bytes.length, bytes));
  }
  return ZipEncoder().encode(out);
}

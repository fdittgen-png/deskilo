// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371 — a closed period's journal, kept by the business: a zip with
// `journal.jsonl` (one entry a line, in chain order) and `manifest.json`
// (where each stream starts, what the period holds, the digest of the
// journal). The app writes it from what the server returned and reads it back
// to verify: a removed, changed or reordered entry, or a journal that is not
// the one the manifest names, is a finding. Same entries, same bytes.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';

import 'archive_bundle.dart' show kZipEntryTime;
import 'till_journal.dart';

const String tillJournalArchiveJournal = 'journal.jsonl';
const String tillJournalArchiveManifest = 'manifest.json';

/// The archive format's version, written in the manifest.
const int tillJournalArchiveFormat = 1;

/// The journal's lines, LF-ended, exactly as the archive stores them.
String tillJournalLines(List<TillJournalEntry> entries) =>
    entries.map((e) => '${jsonEncode(e.toJson())}\n').join();

/// The archive of [entries]. [startsAt] names, per stream, the entry the
/// period continues from (absent: the stream starts at its genesis).
/// [period] is a free label (`2026-11`, `2026`), [signature] the server's
/// signature of the journal's digest.
Uint8List buildTillJournalArchive({
  required List<TillJournalEntry> entries,
  required String period,
  Map<String, ({int position, String hash})> startsAt = const {},
  String signature = '',
  int signatureAlgo = 0,
}) {
  final journal = utf8.encode(tillJournalLines(entries));
  final streams = <String>{for (final e in entries) e.stream}.toList()..sort();
  final manifest = <String, Object?>{
    'format': tillJournalArchiveFormat,
    'period': period,
    'entries': entries.length,
    'journal_sha256': sha256.convert(journal).toString(),
    'signature': signature,
    'signature_algo': signatureAlgo,
    'starts_at': {
      for (final s in streams)
        if (startsAt[s] case final p?)
          s: {'position': p.position, 'hash': p.hash},
    },
  };
  final manifestBytes = utf8.encode(
    '${const JsonEncoder.withIndent('  ').convert(manifest)}\n',
  );
  final archive = Archive();
  for (final (path, bytes) in [
    (tillJournalArchiveManifest, manifestBytes),
    (tillJournalArchiveJournal, journal),
  ]) {
    archive.addFile(
      ArchiveFile(path, bytes.length, bytes)..lastModTime = kZipEntryTime,
    );
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}

/// Why an archive itself cannot be read or does not hold together.
enum TillJournalArchiveFault {
  /// Not a zip, or a member is missing or unreadable.
  unreadable,

  /// A format this build does not read.
  unknownFormat,

  /// The journal is not the one the manifest's digest names.
  digestMismatch,

  /// The manifest counts another number of entries.
  countMismatch,
}

/// What reading an archive back found.
class TillJournalArchiveCheck {
  const TillJournalArchiveCheck({
    this.archiveFaults = const [],
    this.findings = const [],
    this.entries = const [],
    this.period = '',
  });

  final List<TillJournalArchiveFault> archiveFaults;
  final List<TillJournalFinding> findings;
  final List<TillJournalEntry> entries;
  final String period;

  bool get verified => archiveFaults.isEmpty && findings.isEmpty;
}

/// Reads [bytes] back and verifies the archive and its chain.
TillJournalArchiveCheck verifyTillJournalArchive(List<int> bytes) {
  const unreadable = TillJournalArchiveCheck(
    archiveFaults: [TillJournalArchiveFault.unreadable],
  );
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } on FormatException {
    // An ArchiveException is a FormatException too.
    return unreadable;
  }
  final manifestFile = archive.findFile(tillJournalArchiveManifest);
  final journalFile = archive.findFile(tillJournalArchiveJournal);
  if (manifestFile == null || journalFile == null) return unreadable;
  final Object? manifestJson;
  final List<Object?> lines;
  final List<int> journal = journalFile.content;
  try {
    manifestJson = jsonDecode(utf8.decode(manifestFile.content));
    lines = [
      for (final line in const LineSplitter().convert(utf8.decode(journal)))
        if (line.isNotEmpty) jsonDecode(line),
    ];
  } on FormatException {
    return unreadable;
  }
  if (manifestJson is! Map || lines.any((l) => l is! Map)) return unreadable;
  final manifest = manifestJson.cast<String, Object?>();
  final entries = [
    for (final l in lines.cast<Map<Object?, Object?>>())
      TillJournalEntry.fromJson(l.cast<String, Object?>()),
  ];
  if (manifest['format'] != tillJournalArchiveFormat) {
    return const TillJournalArchiveCheck(
      archiveFaults: [TillJournalArchiveFault.unknownFormat],
    );
  }
  final faults = <TillJournalArchiveFault>[
    if (manifest['journal_sha256'] != sha256.convert(journal).toString())
      TillJournalArchiveFault.digestMismatch,
    if (manifest['entries'] != entries.length)
      TillJournalArchiveFault.countMismatch,
  ];
  final startsAt = <String, ({int position, String hash})>{
    for (final MapEntry(:key, :value)
        in ((manifest['starts_at'] as Map?) ?? const {}).entries)
      if (value case {
        'position': final num position,
        'hash': final String hash,
      })
        '$key': (position: position.toInt(), hash: hash),
  };
  return TillJournalArchiveCheck(
    archiveFaults: faults,
    findings: verifyTillJournal(entries, startsAt: startsAt),
    entries: entries,
    period: '${manifest['period'] ?? ''}',
  );
}

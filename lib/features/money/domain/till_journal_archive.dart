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
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart' show visibleForTesting;

import 'archive_bundle.dart' show kZipEntryTime;
import 'till_journal.dart';
import 'till_journal_signature.dart';

@visibleForTesting
const String tillJournalArchiveJournal = 'journal.jsonl';
@visibleForTesting
const String tillJournalArchiveManifest = 'manifest.json';

/// The archive format's version, written in the manifest.
const int _format = 1;

/// The journal's lines, LF-ended, exactly as the archive stores them.
@visibleForTesting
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
  String publicKey = '',
}) {
  final journal = utf8.encode(tillJournalLines(entries));
  final streams = <String>{for (final e in entries) e.stream}.toList()..sort();
  final manifest = <String, Object?>{
    'format': _format,
    'period': period,
    'entries': entries.length,
    'journal_sha256': sha256.convert(journal).toString(),
    'signature': signature,
    'signature_algo': signatureAlgo,
    'public_key': publicKey,
    'public_key_sha256': publicKey.isEmpty
        ? ''
        : tillJournalKeyFingerprint(publicKey),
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
@visibleForTesting
enum TillJournalArchiveFault {
  /// Not a zip, or a member is missing or unreadable.
  unreadable,

  /// A format this build does not read.
  unknownFormat,

  /// The journal is not the one the manifest's digest names.
  digestMismatch,

  /// The manifest counts another number of entries.
  countMismatch,

  /// The public key is not the one its fingerprint names.
  keyMismatch,
}

/// What reading an archive back found.
class TillJournalArchiveCheck {
  const TillJournalArchiveCheck({
    this.archiveFaults = const [],
    this.findings = const [],
    this.entries = const [],
    this.period = '',
    this.signatures = const [],
  });

  final List<TillJournalArchiveFault> archiveFaults;
  final List<TillJournalFinding> findings;
  final List<TillJournalEntry> entries;
  final String period;

  /// Each entry's signature state, in entry order; empty when the archive carries no public key.
  final List<TillJournalSignatureState> signatures;

  /// Every entry signed, each signature holding.
  bool get signed =>
      signatures.isNotEmpty &&
      signatures.every((s) => s == TillJournalSignatureState.valid);

  bool get verified => archiveFaults.isEmpty && findings.isEmpty;
}

/// Reads [bytes] back and verifies the archive and its chain. Members that
/// are not UTF-8 JSON throw a [FormatException]
/// for the caller to trace; a missing member or a wrong shape is
/// [TillJournalArchiveFault.unreadable].
TillJournalArchiveCheck verifyTillJournalArchive(List<int> bytes) {
  const unreadable = TillJournalArchiveCheck(
    archiveFaults: [TillJournalArchiveFault.unreadable],
  );
  final archive = ZipDecoder().decodeBytes(bytes);
  final manifestFile = archive.findFile(tillJournalArchiveManifest);
  final journalFile = archive.findFile(tillJournalArchiveJournal);
  if (manifestFile == null || journalFile == null) return unreadable;
  final List<int> journal = journalFile.content;
  final manifestJson = jsonDecode(utf8.decode(manifestFile.content));
  final lines = [
    for (final line in const LineSplitter().convert(utf8.decode(journal)))
      if (line.isNotEmpty) jsonDecode(line),
  ];
  if (manifestJson is! Map || lines.any((l) => l is! Map)) return unreadable;
  // a field of another type than the format's is a shape error, for the caller to trace
  final manifest = JsonReader.of(manifestJson, context: 'till_journal_manifest');
  final entries = [
    for (final l in lines.cast<Map<Object?, Object?>>())
      TillJournalEntry.fromJson(l.cast<String, Object?>()),
  ];
  if (manifest.intOrNull('format') != _format) {
    return const TillJournalArchiveCheck(
      archiveFaults: [TillJournalArchiveFault.unknownFormat],
    );
  }
  final key = manifest.stringOr('public_key');
  final faults = <TillJournalArchiveFault>[
    if (manifest.stringOr('journal_sha256') != sha256.convert(journal).toString())
      TillJournalArchiveFault.digestMismatch,
    if (manifest.intOrNull('entries') != entries.length)
      TillJournalArchiveFault.countMismatch,
    if (key.isNotEmpty &&
        manifest.stringOr('public_key_sha256') != tillJournalKeyFingerprint(key))
      TillJournalArchiveFault.keyMismatch,
  ];
  final starts = manifest.objectOrEmpty('starts_at');
  final startsAt = <String, ({int position, String hash})>{
    for (final stream in starts.keys)
      if (JsonReader.of(starts[stream], context: 'till_journal_start') case final r)
        stream: (position: r.integer('position'), hash: r.string('hash')),
  };
  return TillJournalArchiveCheck(
    archiveFaults: faults,
    findings: verifyTillJournal(entries, startsAt: startsAt),
    entries: entries,
    period: manifest.stringOr('period'),
    signatures: [
      if (key.isNotEmpty)
        for (final e in entries) checkTillJournalSignature(e, key),
    ],
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4371, #4930 — a closed period's journal, kept by the business: a zip with `journal.jsonl` (one entry a line, in
// chain order), `manifest.json` (the period, the close it ends with, each stream's frozen bounds and starting point,
// every public key of the business, the digest of the journal) and the French reader's notice. The app writes it from
// what the server returned and reads it back. Two verdicts stay apart: the structure (the archive holds together: a
// removed, changed or reordered entry, a journal that is not the one the manifest names, a key that is not its
// fingerprint) and the fiscal evidence (till_journal_evidence.dart). Same entries, same bytes.
import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;
import 'package:meta/meta.dart' show visibleForTesting;

import 'archive_bundle.dart' show kZipEntryTime;
import 'till_journal.dart';
import 'till_journal_evidence.dart';
import 'till_journal_manifest.dart';
import 'till_journal_notice.dart';
import 'till_journal_signature.dart';

@visibleForTesting
const String tillJournalArchiveJournal = 'journal.jsonl';
@visibleForTesting
const String tillJournalArchiveManifest = 'manifest.json';

/// The archive format's version, written in the manifest. Format 1 (one key, no close, no bounds) is still read.
const int _format = 2;

/// The journal's lines, LF-ended, exactly as the archive stores them.
@visibleForTesting
String tillJournalLines(List<TillJournalEntry> entries) =>
    entries.map((e) => '${jsonEncode(e.toJson())}\n').join();

/// The archive of [entries]. [startsAt] names, per stream, the entry the period continues from (absent: the stream
/// starts at its genesis); [facts] what the close states beside them (its bounds, itself, every public key of the
/// business). [period] is the close's label (`2026-11`, `2026`).
Uint8List buildTillJournalArchive({
  required List<TillJournalEntry> entries,
  required String period,
  Map<String, TillJournalPoint> startsAt = const {},
  String publicKey = '',
  TillJournalCloseFacts facts = const TillJournalCloseFacts(),
}) {
  final TillJournalCloseFacts(:keys, :close, :streams, :statesBounds, :kind) = facts;
  final journal = utf8.encode(tillJournalLines(entries));
  final named = <String>{for (final e in entries) e.stream}.toList()..sort();
  final manifest = <String, Object?>{
    'format': _format,
    'period': period,
    'kind': kind,
    'entries': entries.length,
    'journal_sha256': sha256.convert(journal).toString(),
    'public_key': publicKey,
    'public_key_sha256': publicKey.isEmpty ? '' : tillJournalKeyFingerprint(publicKey),
    // an answer naming only the active key (a server before key histories) lists it as the one key, unnamed
    'keys': [
      if (keys.isEmpty && publicKey.isNotEmpty)
        TillJournalKey(id: '', version: 1, publicKey: publicKey, fingerprint: tillJournalKeyFingerprint(publicKey)).toJson()
      else
        for (final k in keys) k.toJson(),
    ],
    'close': close?.toJson(),
    'states_bounds': statesBounds,
    'streams': {for (final s in streams.keys.toList()..sort()) s: streams[s]!.toJson()},
    'starts_at': {
      for (final s in named)
        if (startsAt[s] case final p?) s: {'position': p.position, 'hash': p.hash},
    },
    'notice': tillJournalNoticeFile,
    'notice_version': tillJournalNoticeVersion,
  };
  final manifestBytes = utf8.encode('${const JsonEncoder.withIndent('  ').convert(manifest)}\n');
  final archive = Archive();
  for (final (path, bytes) in [
    (tillJournalArchiveManifest, manifestBytes),
    (tillJournalArchiveJournal, journal),
    (tillJournalNoticeFile, utf8.encode(tillJournalNoticeText)),
  ]) {
    archive.addFile(ArchiveFile(path, bytes.length, bytes)..lastModTime = kZipEntryTime);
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

  /// A public key is not the one its fingerprint names.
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
    this.evidence = const TillJournalEvidence([TillJournalEvidenceFault.structure]),
  });

  final List<TillJournalArchiveFault> archiveFaults;
  final List<TillJournalFinding> findings;
  final List<TillJournalEntry> entries;
  final String period;

  /// Each entry's signature state with the key that made it, in entry order; empty when the archive carries no key.
  final List<TillJournalSignatureState> signatures;

  /// The fiscal evidence verdict, apart from the structure.
  final TillJournalEvidence evidence;

  /// Every entry signed, each signature holding.
  bool get signed => signatures.isNotEmpty && signatures.every((s) => s == TillJournalSignatureState.valid);

  /// The structure holds: the chain, the digest, the count and the keys' fingerprints. Not the fiscal evidence.
  bool get verified => archiveFaults.isEmpty && findings.isEmpty;
}

/// Reads [bytes] back and verifies the archive's structure and, apart, its fiscal evidence. [trustedFingerprints], when
/// given, are the key fingerprints the reader trusts from elsewhere (the business's printed or listed keys): a
/// signature by any other key is no evidence. Members that are not UTF-8 JSON throw a [FormatException] for the
/// caller to trace; a missing member or a wrong shape is [TillJournalArchiveFault.unreadable].
TillJournalArchiveCheck verifyTillJournalArchive(List<int> bytes, {Set<String> trustedFingerprints = const {}}) {
  const unreadable = TillJournalArchiveCheck(archiveFaults: [TillJournalArchiveFault.unreadable]);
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
    for (final l in lines.cast<Map<Object?, Object?>>()) TillJournalEntry.fromJson(l.cast<String, Object?>()),
  ];
  final format = manifest.intOrNull('format');
  if (format != 1 && format != _format) {
    return const TillJournalArchiveCheck(archiveFaults: [TillJournalArchiveFault.unknownFormat]);
  }
  final key = manifest.stringOr('public_key');
  // the first format carried one key; the second carries every key of the business
  final keys = format == 1
      ? [
          if (key.isNotEmpty)
            TillJournalKey(id: '', version: 1, publicKey: key, fingerprint: manifest.stringOr('public_key_sha256')),
        ]
      : [for (final k in manifest.list('keys')) TillJournalKey.fromJson(k)];
  final faults = <TillJournalArchiveFault>[
    if (manifest.stringOr('journal_sha256') != sha256.convert(journal).toString())
      TillJournalArchiveFault.digestMismatch,
    if (manifest.intOrNull('entries') != entries.length) TillJournalArchiveFault.countMismatch,
    if (keys.any((k) => k.fingerprint != tillJournalKeyFingerprint(k.publicKey))) TillJournalArchiveFault.keyMismatch,
  ];
  final starts = manifest.objectOrEmpty('starts_at');
  final startsAt = <String, TillJournalPoint>{
    for (final stream in starts.keys)
      if (JsonReader.of(starts[stream], context: 'till_journal_start') case final r)
        stream: (position: r.integer('position'), hash: r.string('hash')),
  };
  final findings = verifyTillJournal(entries, startsAt: startsAt);
  return TillJournalArchiveCheck(
    archiveFaults: faults,
    findings: findings,
    entries: entries,
    period: manifest.stringOr('period'),
    signatures: [
      if (keys.isNotEmpty)
        for (final e in entries) checkTillJournalSignature(e, tillJournalKeyOf(e, keys)?.publicKey ?? ''),
    ],
    evidence: judgeTillJournalEvidence(
      structureHolds: faults.isEmpty && findings.isEmpty,
      entries: entries,
      period: manifest.stringOr('period'),
      facts: TillJournalCloseFacts(
        keys: keys,
        close: TillJournalCloseRef.fromJson(manifest.raw('close')),
        streams: tillJournalBoundsOf(manifest.objectOrEmpty('streams')),
      ),
      trustedFingerprints: trustedFingerprints,
    ),
  );
}

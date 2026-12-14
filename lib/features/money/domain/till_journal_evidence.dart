// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4930 — whether a closed period's archive is fiscal evidence, judged apart from whether it holds together. It is when
// the structure holds and:
//   * every entry is signed, each with a key of the business's history (and one the reader trusts, when it pins any);
//   * the close the manifest names is in the archive, is a month or year close, and its signature holds;
//   * the close states its bounds (#4928), and the manifest's claims are what it states: the period, each stream's
//     bounds; the archive's entries are exactly those bounds, then the close's stream on to the close as proof only;
//   * the period's totals summed from its sales and corrections (proof entries and payments left out) are the close's.
// A signed close states the period, the bounds and the totals, so the manifest's claims are only as good as their
// agreement with it: that agreement is what makes the manifest signed.
import 'dart:convert';

import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show JsonReader;

import 'till_journal.dart';
import 'till_journal_manifest.dart';
import 'till_journal_signature.dart';

/// Why an archive is not fiscal evidence.
enum TillJournalEvidenceFault {
  /// The archive does not hold together (see its structural findings).
  structure,

  /// An entry waits for its signature.
  unsigned,

  /// The close waits for its signature.
  closeUnsigned,

  /// A signature does not hold, or uses a formula this build does not check.
  badSignature,

  /// An entry names a key the archive does not carry.
  unknownKey,

  /// An entry is signed with a key the reader does not trust.
  untrustedKey,

  /// The archive names no close, or not one it holds.
  noClose,

  /// The close was sealed before closes stated their bounds.
  boundsNotStated,

  /// The entries or the manifest's bounds are not the ones the close states.
  boundsMismatch,

  /// The manifest's period is not the close's.
  periodMismatch,

  /// The archive holds more or fewer entries than the close's bounds.
  countMismatch,

  /// The period's totals are not the ones the close states.
  totalsMismatch,
}

/// The fiscal evidence verdict: no fault is evidence.
class TillJournalEvidence {
  const TillJournalEvidence(this.faults);

  final List<TillJournalEvidenceFault> faults;

  bool get holds => faults.isEmpty;
}

/// The key that signed [entry]: the one it names, or the only key of an archive of the first format.
TillJournalKey? tillJournalKeyOf(
  TillJournalEntry entry,
  List<TillJournalKey> keys,
) {
  if (entry.keyId.isEmpty) {
    return keys.length == 1 && keys.single.id.isEmpty ? keys.single : null;
  }
  for (final k in keys) {
    if (k.id == entry.keyId) return k;
  }
  return null;
}

/// Judges an archive read back; see the file's head for what counts. An entry body that is not JSON throws a
/// [FormatException] for the caller to trace, as an archive member that is not JSON does.
TillJournalEvidence judgeTillJournalEvidence({
  required bool structureHolds,
  required List<TillJournalEntry> entries,
  required List<TillJournalKey> keys,
  required String period,
  required TillJournalCloseRef? close,
  required Map<String, TillJournalBounds> streams,
  Set<String> trustedFingerprints = const {},
}) {
  final faults = <TillJournalEvidenceFault>{
    if (!structureHolds) TillJournalEvidenceFault.structure,
  };
  TillJournalEntry? closeEntry;
  for (final e in entries) {
    if (close != null &&
        e.stream == close.stream &&
        e.position == close.position) {
      closeEntry = e;
    }
  }
  for (final e in entries) {
    final key = tillJournalKeyOf(e, keys);
    if (e.signature.isEmpty) {
      faults.add(
        identical(e, closeEntry)
            ? TillJournalEvidenceFault.closeUnsigned
            : TillJournalEvidenceFault.unsigned,
      );
    } else if (key == null) {
      faults.add(TillJournalEvidenceFault.unknownKey);
    } else {
      if (trustedFingerprints.isNotEmpty &&
          !trustedFingerprints.contains(key.fingerprint)) {
        faults.add(TillJournalEvidenceFault.untrustedKey);
      }
      if (checkTillJournalSignature(e, key.publicKey) !=
          TillJournalSignatureState.valid) {
        faults.add(TillJournalEvidenceFault.badSignature);
      }
    }
  }
  if (close == null ||
      closeEntry == null ||
      closeEntry.hash != close.hash ||
      !const {
        TillJournalKind.monthClose,
        TillJournalKind.yearClose,
      }.contains(TillJournalKind.fromWire(closeEntry.kind))) {
    return TillJournalEvidence([...faults, TillJournalEvidenceFault.noClose]);
  }
  final body = JsonReader.orEmpty(
    jsonDecode(closeEntry.body),
    context: 'till_journal_close_body',
  );
  if (body.raw('streams') == null) {
    return TillJournalEvidence([
      ...faults,
      TillJournalEvidenceFault.boundsNotStated,
    ]);
  }
  final stated = tillJournalBoundsOf(body.objectOrEmpty('streams'));
  if (body.stringOr('period') != period) {
    faults.add(TillJournalEvidenceFault.periodMismatch);
  }
  if (!_sameBounds(stated, streams)) {
    faults.add(TillJournalEvidenceFault.boundsMismatch);
  }
  faults.addAll(_spanFaults(entries, stated, close));
  if (!_sameTotals(body.list('period_totals'), _periodTotals(entries))) {
    faults.add(TillJournalEvidenceFault.totalsMismatch);
  }
  return TillJournalEvidence(faults.toList());
}

bool _sameBounds(
  Map<String, TillJournalBounds> a,
  Map<String, TillJournalBounds> b,
) => a.length == b.length && a.entries.every((e) => b[e.key] == e.value);

/// The entries are exactly the stated bounds, then the close's stream on to the close as proof only.
Set<TillJournalEvidenceFault> _spanFaults(
  List<TillJournalEntry> entries,
  Map<String, TillJournalBounds> stated,
  TillJournalCloseRef close,
) {
  final faults = <TillJournalEvidenceFault>{};
  final closeEnd = stated[close.stream]?.end.position ?? 0;
  var expected = close.position - closeEnd;
  for (final MapEntry(key: stream, value: b) in stated.entries) {
    expected += b.count;
    final part = [
      for (final e in entries)
        if (e.stream == stream && !e.proof && e.position <= b.end.position) e,
    ];
    final positions = [for (final e in part) e.position];
    final want = [
      for (var p = b.start.position + 1; p <= b.end.position; p++) p,
    ];
    if (positions.join(',') != want.join(',') ||
        (part.isNotEmpty &&
            (part.first.previousHash != b.start.hash ||
                part.last.hash != b.end.hash))) {
      faults.add(TillJournalEvidenceFault.boundsMismatch);
    }
  }
  for (final e in entries) {
    final b = stated[e.stream];
    final inPeriod =
        b != null &&
        e.position > b.start.position &&
        e.position <= b.end.position;
    final onToClose =
        e.stream == close.stream &&
        e.position > closeEnd &&
        e.position <= close.position;
    final isClose = e.stream == close.stream && e.position == close.position;
    if (!(inPeriod || onToClose) || e.proof != (onToClose && !isClose)) {
      faults.add(TillJournalEvidenceFault.boundsMismatch);
    }
  }
  if (entries.length != expected) {
    faults.add(TillJournalEvidenceFault.countMismatch);
  }
  return faults;
}

typedef _Totals = Map<String, ({int sales, int corrections, int receipts})>;

/// The period's sales and corrections by currency: proof entries and payments are no revenue.
_Totals _periodTotals(List<TillJournalEntry> entries) {
  final out = <String, ({int sales, int corrections, int receipts})>{};
  for (final e in entries) {
    final kind = TillJournalKind.fromWire(e.kind);
    if (e.proof ||
        (kind != TillJournalKind.receipt &&
            kind != TillJournalKind.correction)) {
      continue;
    }
    final body = JsonReader.orEmpty(
      jsonDecode(e.body),
      context: 'till_journal_entry_body',
    );
    final total = body.intOrNull('total_minor') ?? 0;
    final was =
        out[body.stringOr('currency')] ??
        (sales: 0, corrections: 0, receipts: 0);
    out[body.stringOr('currency')] = (
      sales:
          was.sales +
          (kind == TillJournalKind.receipt && total > 0 ? total : 0),
      corrections:
          was.corrections +
          (kind == TillJournalKind.correction ? total.abs() : 0),
      receipts: was.receipts + 1,
    );
  }
  return out;
}

bool _sameTotals(List<Object?> stated, _Totals summed) {
  if (stated.length != summed.length) return false;
  for (final raw in stated) {
    final t = JsonReader.of(raw, context: 'till_journal_period_total');
    final mine = summed[t.stringOr('currency')];
    if (mine == null ||
        mine.sales != (t.intOrNull('sales_minor') ?? -1) ||
        mine.corrections != (t.intOrNull('corrections_minor') ?? -1) ||
        mine.receipts != (t.intOrNull('receipts') ?? -1)) {
      return false;
    }
  }
  return true;
}

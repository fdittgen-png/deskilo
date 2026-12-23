// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The parts in which a credit note is paid back: how much, on which day, which
// way, and whether the part stands or waits for a second person.
import 'package:meta/meta.dart';

/// How a part of a credit note was given back.
enum RefundWay {
  cash('cash'),
  transfer('transfer'),
  card('card'),
  other('other'),

  /// Nothing was paid out: the part is kept as credit for the customer's next invoice.
  credit('credit'),

  /// A way this app does not know; it is told as no way at all.
  unknown('');

  const RefundWay(this.wire);

  /// The value the server keeps.
  final String wire;

  /// The way of [wire]; null where nobody was asked for one.
  static RefundWay? fromWire(String? wire) => wire == null
      ? null
      : values.firstWhere((w) => w.wire == wire, orElse: () => unknown);
}

/// One part of a credit note that was given back, or waits to be.
@immutable
class CreditNoteRefund {
  const CreditNoteRefund({
    required this.invoiceId,
    required this.amountCents,
    required this.paidAt,
    this.id = '',
    this.recordedAt,
    this.way,
    this.note = '',
    this.pending = false,
    this.byName = '',
  });

  /// The part's own id; empty where none was told.
  final String id;

  /// The credit note.
  final String invoiceId;

  /// What was given back, above zero.
  final int amountCents;

  /// The day of the part, as an instant of the business's day.
  final DateTime paidAt;

  /// When the part was recorded, which can be long after its day; null where that is not told.
  final DateTime? recordedAt;

  /// Null on a part whose way is not known.
  final RefundWay? way;
  final String note;

  /// Whether the part waits for a second person.
  final bool pending;

  /// Who recorded it.
  final String byName;

  /// This part with its day told as [day].
  CreditNoteRefund copyOn(DateTime day) => CreditNoteRefund(
    invoiceId: invoiceId,
    amountCents: amountCents,
    paidAt: day,
    id: id,
    recordedAt: recordedAt,
    way: way,
    note: note,
    pending: pending,
    byName: byName,
  );

  /// This part once the second person has approved it.
  CreditNoteRefund confirmed() => CreditNoteRefund(
    invoiceId: invoiceId,
    amountCents: amountCents,
    paidAt: paidAt,
    id: id,
    recordedAt: recordedAt,
    way: way,
    note: note,
    byName: byName,
  );

  /// Whether the part stayed with the business as credit: no money moved.
  bool get keptAsCredit => way == RefundWay.credit;

  @override
  bool operator ==(Object other) =>
      other is CreditNoteRefund &&
      other.invoiceId == invoiceId &&
      other.amountCents == amountCents &&
      other.paidAt == paidAt &&
      other.id == id &&
      other.recordedAt == recordedAt &&
      other.way == way &&
      other.note == note &&
      other.pending == pending &&
      other.byName == byName;

  @override
  int get hashCode => Object.hash(invoiceId, amountCents, paidAt, id, recordedAt, way, note, pending, byName);
}

/// [parts] in the order in which they were recorded, whatever their days. One whose recording is not told comes first,
/// and equal ones follow their ids. A part recorded later is always behind, so the place of a part never changes.
List<CreditNoteRefund> refundsAsRecorded(Iterable<CreditNoteRefund> parts) {
  int byRecording(CreditNoteRefund a, CreditNoteRefund b) => switch ((a.recordedAt, b.recordedAt)) {
    (final x?, final y?) => x.compareTo(y),
    (null, null) => 0,
    (null, _) => -1,
    (_, null) => 1,
  };
  final indexed = parts.indexed.toList()
    ..sort((a, b) {
      final recorded = byRecording(a.$2, b.$2);
      if (recorded != 0) return recorded;
      final id = a.$2.id.compareTo(b.$2.id);
      return id != 0 ? id : a.$1.compareTo(b.$1);
    });
  return [for (final (_, part) in indexed) part];
}

/// [rows] by their credit note, the first day first.
Map<String, List<CreditNoteRefund>> creditNoteRefundsByNote(Iterable<CreditNoteRefund> rows) {
  final out = <String, List<CreditNoteRefund>>{};
  for (final r in rows.toList()..sort((a, b) => a.paidAt.compareTo(b.paidAt))) {
    out.putIfAbsent(r.invoiceId, () => []).add(r);
  }
  return out;
}

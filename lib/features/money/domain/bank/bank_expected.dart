// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5203 -- what a contract of the business expects a debit to be: the rent of
// January, the service charge advance, the telephone. The server proposes them
// for an open debit that carries nothing (bank_statement_lines_v1,
// 'expected_candidates'), of a supplier the line names, due within the
// matching window, matched to no bill yet; the person records the supplier's
// bill from the line and it is matched to them (match_purchase_commitments_v1).
// Pure Dart.
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:meta/meta.dart';

import '../lease_commitment.dart' show CommitmentAllocation;
import '../premises_lease.dart' show LeaseTermKind;

/// How an expected amount fits the debit: alone ([exact]), added to another of
/// the same supplier ([sum]), or not ([differs], with its difference).
enum ExpectedFit { exact, sum, differs }

/// How the line names the contract's supplier: its IBAN, or its name.
enum ExpectedNamedBy { iban, name }

/// One occurrence a contract expects, as a debit's proposal reads it.
@immutable
class ExpectedOccurrence {
  const ExpectedOccurrence({
    required this.id,
    required this.dueOn,
    required this.amountCents,
    required this.supplierId,
    required this.supplier,
    this.termKind,
    this.label = '',
    required this.namedBy,
    required this.fit,
    this.differenceCents = 0,
    this.partner,
  });

  /// A period a person chose for a bill, instead of one a debit proposes: [label] names its contract.
  const ExpectedOccurrence.chosen({
    required this.id,
    required this.dueOn,
    required this.amountCents,
    required this.supplierId,
    required this.supplier,
    required this.label,
  }) : termKind = null,
       namedBy = ExpectedNamedBy.name,
       fit = ExpectedFit.differs,
       differenceCents = 0,
       partner = null;

  /// A row of 'expected_candidates'; null when it says a fit or a naming this build does not know. Its partner
  /// is of the same supplier, named and fitting as it does.
  static ExpectedOccurrence? fromJson(Object? json, {ExpectedOccurrence? of}) {
    final r = JsonReader.of(json, context: 'bank expected');
    final namedBy = of?.namedBy ?? ExpectedNamedBy.values.asNameMap()[r.stringOrNull('named_by')];
    final fit = of?.fit ?? ExpectedFit.values.asNameMap()[r.stringOrNull('fit')];
    if (namedBy == null || fit == null) return null;
    final day = r.dateTime('due_on');
    final kind = r.stringOrNull('term_kind');
    final self = ExpectedOccurrence(
      id: r.string('occurrence_id'),
      dueOn: DateTime.utc(day.year, day.month, day.day),
      amountCents: r.integer('amount_cents'),
      supplierId: of?.supplierId ?? r.string('supplier_id'),
      supplier: of?.supplier ?? r.stringOr('supplier'),
      termKind: kind == null ? null : LeaseTermKind.of(kind),
      label: r.stringOr('label'),
      namedBy: namedBy,
      fit: fit,
      differenceCents: r.intOrNull('difference_cents') ?? 0,
    );
    final partner = of == null ? r.raw('partner') : null;
    final other = partner == null ? null : ExpectedOccurrence.fromJson(partner, of: self);
    return other == null ? self : self.withPartner(other);
  }

  /// The occurrence (expense_occurrences.id).
  final String id;
  final DateTime dueOn;
  final int amountCents;

  /// The contract's supplier, whose bill is matched to it.
  final String supplierId;
  final String supplier;

  /// The term of a lease it was generated from; null for a rented room or a
  /// contract the business pays itself, which [label] names.
  final LeaseTermKind? termKind;
  final String label;

  final ExpectedNamedBy namedBy;
  final ExpectedFit fit;

  /// The debit's amount less this one's: positive when more went out.
  final int differenceCents;

  /// [ExpectedFit.sum]: the other occurrence of the same supplier the debit
  /// pays with this one.
  final ExpectedOccurrence? partner;

  /// The occurrences one bill from the debit is matched to: this one, then
  /// its partner.
  List<ExpectedOccurrence> get together => [this, ?partner];

  ExpectedOccurrence withPartner(ExpectedOccurrence other) => ExpectedOccurrence(
    id: id,
    dueOn: dueOn,
    amountCents: amountCents,
    supplierId: supplierId,
    supplier: supplier,
    termKind: termKind,
    label: label,
    namedBy: namedBy,
    fit: fit,
    differenceCents: differenceCents,
    partner: other,
  );
}

/// What a bill line of [lineGrossCents] (number [lineNo]) is matched to of
/// [together], in order: each occurrence as far as it expects and as far as
/// the line goes, nothing once the line is spent. The server bounds both again.
List<CommitmentAllocation> expectedAllocations(
  List<ExpectedOccurrence> together, {
  required int lineNo,
  required int lineGrossCents,
}) {
  var left = lineGrossCents;
  final out = <CommitmentAllocation>[];
  for (final o in together) {
    final cents = o.amountCents < left ? o.amountCents : left;
    if (cents <= 0) break;
    out.add(CommitmentAllocation(occurrenceId: o.id, lineNo: lineNo, cents: cents));
    left -= cents;
  }
  return out;
}

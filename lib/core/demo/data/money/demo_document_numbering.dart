// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:deskilo/features/money/domain/document_numbering.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';

import '../demo_money.dart';
import '../demo_workspace_domain.dart';

/// #4880 -- the period a number of [s] belongs to on [at]: what makes a reset
/// series start again at 1. Mirrors `number_sequence_period_key` over
/// `number_sequence_effective_reset`.
String _periodKey(NumberSequence s, DateTime at) =>
    switch (NumberSequence.effectiveReset(s.datePart, s.reset)) {
      NumberReset.never => '',
      NumberReset.yearly => '${at.year}',
      NumberReset.monthly => yearMonth(at.year, at.month),
    };

/// #4880 -- the numbers the space already holds in [journal]'s documents, each
/// with the day it was issued: what a seed wrote counts as drawn.
Iterable<({String number, DateTime at})> _issued(DemoMoney m, String journal) =>
    switch (journal) {
      'invoice' || 'credit_note' => [
        for (final i in m.invoices) (number: i.number, at: i.issuedAt),
      ],
      'payment' => [
        for (final p in m.paymentIntents) (number: p.reference, at: p.createdAt),
      ],
      _ => const [],
    };

/// #4996 -- what a space does once before its series are first shown or drawn from: its quotes and orders are seeded,
/// numbered from their series, so a series page never previews a number a seed then takes.
final demoBeforeSeries = Expando<void Function()>('demo series realisation');

void _realize(DemoMoney m) {
  final f = demoBeforeSeries[m];
  if (f == null) return;
  demoBeforeSeries[m] = null;
  f();
}

/// [s] counting on from [nextValue] in the period [periodKey] (copyWith keeps
/// the period).
NumberSequence _at(NumberSequence s, int nextValue, String periodKey) =>
    NumberSequence(
      journal: s.journal,
      prefix: s.prefix,
      suffix: s.suffix,
      datePart: s.datePart,
      digits: s.digits,
      reset: s.reset,
      nextValue: nextValue,
      periodKey: periodKey,
      stored: s.stored,
    );

/// #3292 / #4880 -- the series [journal] numbers by, as the series page shows
/// it and as every issue draws from it: the held one (or the default), its
/// counter started again when its period ended (`number_sequence_restarts`).
/// Until the series is kept (saved, or drawn from once), what the seeds issued
/// in this period counts as drawn, so its next number never repeats one; from
/// then on its own counter is the truth, as the server's row is.
NumberSequence _seriesOf(DemoMoney m, String journal) {
  final held =
      m.numberSequences[journal] ?? NumberSequence.defaultsFor(journal);
  final key = _periodKey(held, m.clock());
  var next = held.periodKey.isEmpty || held.periodKey == key
      ? held.nextValue
      : 1;
  if (held.stored) return _at(held, next, held.periodKey);
  for (final d in _issued(m, journal)) {
    final counter = held.counterOf(d.number);
    if (counter != null && counter >= next && _periodKey(held, d.at) == key) {
      next = counter + 1;
    }
  }
  return _at(held, next, held.periodKey);
}

/// #4880 -- the ONE draw of a Demo document number, as `next_document_number`
/// draws it: the next value of [journal]'s series, the series kept (the
/// server inserts its row on the first draw) one further on.
String demoDrawNumber(DemoMoney m, String journal) {
  final s = _seriesOf(m, journal);
  final at = m.clock();
  m.numberSequences[journal] = _at(
    s.copyWith(stored: true),
    s.nextValue + 1,
    _periodKey(s, at),
  );
  return s.format(s.nextValue, at);
}

/// #2356 -- the series an invoice document of the space draws from: a credit
/// note takes the credit-note series once the space has it, every other
/// document the invoice series (`create_invoice`, `issue_invoice_credit_note_v1`).
String demoInvoiceJournal(DemoMoney m, {required bool credit}) =>
    credit && (m.numberSequences['credit_note']?.stored ?? false)
    ? 'credit_note'
    : 'invoice';

/// #2591 — the demo's number series and the invoice fingerprint, answered
/// from one space's in-memory money store ([DemoMoney]); every other
/// port of that space reads and writes the same store.
class DemoDocumentNumbering implements DocumentNumbering {
  DemoDocumentNumbering(this._m);

  final DemoMoney _m;

  @override
  Future<List<NumberSequence>> fetchNumberSequences(String workspaceId) async {
    _realize(_m);
    return [for (final j in NumberSequence.journals) _seriesOf(_m, j)];
  }

  @override
  Future<String> previewDocumentNumber(
    String workspaceId,
    String journal,
  ) async {
    _realize(_m);
    final s = _seriesOf(_m, journal);
    return s.format(s.nextValue, _m.clock());
  }

  @override
  Future<String> verifyInvoiceSignature(String invoiceId) async =>
      _m.integrity[invoiceId] ?? 'verified';

  /// #4869 -- as `set_number_sequence`: the format changes, the counter stays
  /// where the series stands (raised only on request, never lowered).
  @override
  Future<void> setNumberSequence(
    String workspaceId,
    NumberSequence sequence, {
    int? raiseNextValueTo,
  }) async {
    _m.functions?.require(WorkspaceFeature.numberSequences, workspaceId,
        oneOf: const [WorkspacePermission.manageBilling]);
    final current = _seriesOf(_m, sequence.journal);
    if (raiseNextValueTo != null && raiseNextValueTo < current.nextValue) {
      throw StateError('a sequence never goes backwards');
    }
    _m.lastNumberSequence = _at(
      sequence.copyWith(stored: true),
      raiseNextValueTo ?? current.nextValue,
      current.periodKey,
    );
    _m.numberSequences[sequence.journal] = _m.lastNumberSequence!;
  }
}

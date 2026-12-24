// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The entries that release the tax of a document are named in a file by the payment they follow, counted as recorded: a
// payment recorded last with an earlier day leaves the others their names (case L of 979_supplier_bill_vat.sql).
import 'package:deskilo/features/money/domain/book_chart.dart';
import 'package:deskilo/features/money/domain/posting_rules.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/seeded_export_year.dart';

final _note = SeededExportYear.invoices.firstWhere((i) => i.number == 'CN-1');

/// An entry of the journal of other entries for the document D.
Posting _entry(PostingKind kind, int day, {int part = 1}) => Posting(
  journal: PostingJournal.other,
  date: DateTime(2021, 7, day),
  kind: kind,
  part: part,
  documentId: 'd',
  documentNumber: 'D',
  lines: const [],
);

Posting _release(int day, {int part = 1}) => _entry(PostingKind.vatRelease, day, part: part);

/// The name of each of [postings], in their order.
List<String> _names(List<Posting> postings) {
  final names = postedEntryNumbers(postings, (p) => 'OD-${p.documentNumber}');
  return [for (final p in postings) names[p]!];
}

/// The releases of the credit note CN-1 paid back in [refunds], as day, part and name.
List<String> _ofNote(List<(int cents, int day, int recorded)> refunds) {
  const account = BookAccount(id: 'a', workspaceId: 'ws', issuerSiteId: 'site', code: '4', name: '4',
      type: AccountType.liability, isPosting: true, origin: AccountOrigin.manual, revision: 1);
  final set = postingsOf(
    invoices: [_note],
    matches: {
      _note.id: InvoiceMatch(
        invoiceId: _note.id,
        paidCents: refunds.fold(0, (sum, r) => sum + r.$1),
        resolution: MatchResolution.refunded.wire,
        matchedAt: DateTime(2026, 6, 12),
        refunds: [
          for (final (n, (cents, day, recorded)) in refunds.indexed)
            CreditNoteRefund(id: '$n', invoiceId: _note.id, amountCents: cents, paidAt: DateTime(2026, 6, day),
                recordedAt: DateTime(2026, 6, recorded)),
        ],
      ),
    },
    book: PostingBook(accounts: [account], mappings: const [], issuerSiteId: 'site'),
    groupOf: (_) => 'standard',
    taxPoints: VatTaxPointIndex([
      for (final (cents, day, _) in refunds)
        VatTaxPointAmount(invoiceId: _note.id, on: DateTime(2026, 6, day), percent: 20, grossCents: -cents,
            netCents: -cents + cents ~/ 6, vatCents: -(cents ~/ 6)),
    ]),
  );
  final releases = [for (final p in set.postings) if (p.kind == PostingKind.vatRelease) p];
  final names = _names(releases);
  return [for (final (n, p) in releases.indexed) '${p.date.day} ${p.part} ${names[n]}'];
}

void main() {
  test('two parts, then a third with an earlier day: the first two keep their names', () {
    expect(_names([_release(10), _release(20, part: 2)]), ['OD-D', 'OD-D-2']);
    expect(_names([_release(5, part: 3), _release(10), _release(20, part: 2)]), ['OD-D-3', 'OD-D', 'OD-D-2']);
  });

  test('a credit note paid back in parts names its releases by the part they follow', () {
    expect(_ofNote([(1200, 13, 13), (1200, 20, 20)]), ['13 1 OD-CN-1', '20 2 OD-CN-1-2']);
    expect(_ofNote([(1200, 13, 13), (1200, 20, 20), (1200, 12, 25)]), [
      '12 3 OD-CN-1-3', '13 1 OD-CN-1', '20 2 OD-CN-1-2',
    ]);
  });

  test('two rates in one payment keep a name each', () {
    final two = [_release(10), _release(10), _release(20, part: 2), _release(20, part: 2)];
    expect(_names(two), ['OD-D', 'OD-D-2', 'OD-D-3', 'OD-D-4']);
    expect(_names([_release(5, part: 3), _release(5, part: 3), ...two]), [
      'OD-D-5', 'OD-D-6', 'OD-D', 'OD-D-2', 'OD-D-3', 'OD-D-4',
    ]);
  });

  test('a write-off beside them keeps the name it had', () {
    final off = _entry(PostingKind.writeOff, 25);
    expect(_names([_release(10), _release(20, part: 2), off]), ['OD-D', 'OD-D-2', 'OD-D-3']);
    expect(_names([_release(10), _entry(PostingKind.writeOff, 15), _release(20, part: 2)]), ['OD-D', 'OD-D-2', 'OD-D-3']);
    expect(_names([_release(10), off]), ['OD-D', 'OD-D-2']);
  });

  test('no two entries of a file share a name', () {
    final all = [_release(5, part: 2), _release(6), _release(7, part: 2), _entry(PostingKind.writeOff, 8)];
    expect(_names(all).toSet(), hasLength(all.length));
  });
}

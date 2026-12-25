// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A supplier's bill with lines: a draft read from the server and sent again is the same draft, and in the Demo an edit keeps
// what it does not show.
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:flutter_test/flutter_test.dart';

/// Two lines as `purchase_detail_v1` answers them, their tax a cent off and at two rates.
const _lines = [
  {
    'line_no': 1, 'description': 'Beans', 'quantity': 6, 'unit': 'piece', 'service_id': 'beans', 'gross_cents': 15825, 'net_cents': 14999,
    'tax_cents': 826, 'tax_rate_percent': 5.5, 'recoverable_tax_cents': 826, 'recognition_kind': 'stock', 'cost_site_id': 'site-1',
    'resource_kind': 'level', 'resource_id': 'level-1', 'place_name': 'Ground floor', 'is_service': false,
  },
  {
    'line_no': 2, 'description': 'Repair', 'quantity': 2.5, 'unit': 'hour', 'service_id': null, 'gross_cents': 12000, 'net_cents': 10000,
    'tax_cents': 2000, 'tax_rate_percent': 20, 'recoverable_tax_cents': 667, 'recognition_kind': 'operating', 'cost_site_id': 'site-1',
    'resource_kind': null, 'resource_id': null, 'place_name': 'Atelier', 'is_service': true,
  },
];

PurchaseDetail _detail({List<Map<String, Object?>> lines = _lines}) => PurchaseDetail.fromJson({
  'id': 'p-1', 'kind': 'bill', 'state': 'draft', 'revision': 3, 'category': 'car', 'category_id': 'cat-1', 'currency': 'EUR',
  'original_reference': 'F-1', 'original_date': '2026-05-04', 'received_on': '2026-05-06', 'due_on': '2026-06-03',
  'supplier': {'id': 'sup-1', 'supplier_number': '1', 'name': 'Atelier Plume'},
  'lines': lines, 'sources': <Object?>[], 'obligations': <Object?>[],
});

void main() {
  test('a draft read is sent back with every field it had', () {
    final sent = PurchaseBillDraft.ofDetail(_detail(), businessCurrency: 'EUR').toPayload();
    expect(sent..remove('lines'), {
      'purchase_id': 'p-1', 'kind': 'bill', 'supplier_id': 'sup-1', 'original_reference': 'F-1', 'original_date': '2026-05-04',
      'received_on': '2026-05-06', 'due_on': '2026-06-03', 'category_id': 'cat-1',
    });
    final lines = PurchaseBillDraft.ofDetail(_detail(), businessCurrency: 'EUR').toPayload()['lines']! as List<Map<String, Object?>>;
    for (final (i, line) in lines.indexed) {
      final want = {..._lines[i]}..remove('line_no')..remove('place_name')..removeWhere((k, v) => v == null || v == false);
      expect(line, want);
    }
  });

  test('a line whose tax nobody stated stays unstated, and "No VAT" stays a decision', () {
    final draft = PurchaseBillDraft.ofDetail(
      _detail(lines: [
        {'line_no': 1, 'gross_cents': 500},
        {'line_no': 2, 'gross_cents': 700, 'net_cents': 700, 'tax_cents': 0, 'tax_rate_percent': 0, 'recoverable_tax_cents': 0},
      ]),
      businessCurrency: 'EUR',
    );
    expect(draft.lines.first.toJson(), {'description': '', 'gross_cents': 500, 'recognition_kind': 'unresolved'});
    expect((draft.lines.last.taxCents, draft.lines.last.taxRatePercent), (0, 0.0));
    expect(draft.grossCents, 1200);
  });

  test('a currency of its own is kept, the business\'s is not named', () {
    expect(PurchaseBillDraft.ofDetail(_detail(), businessCurrency: 'CHF').currency, 'EUR');
    expect(PurchaseBillDraft.ofDetail(_detail(), businessCurrency: 'eur').currency, isNull);
  });

  test('the Demo keeps a draft of two lines, its evidence too when it is edited', () async {
    final demo = FakePurchaseRepository();
    final first = _detail();
    demo.add(
      PurchaseDetail(
        summary: first.summary,
        revision: first.revision,
        lines: first.lines,
        sources: const [PurchaseSource(kind: 'manual', id: 'scan', role: 'evidence')],
        dueOn: first.dueOn,
      ),
    );
    final read = PurchaseBillDraft.ofDetail(await demo.fetchDetail('ws-1', 'p-1'), businessCurrency: 'EUR');
    await demo.saveDraft('ws-1', 'r-1', read);
    final after = await demo.fetchDetail('ws-1', 'p-1');
    expect(after.revision, 4);
    expect(after.sources.single.id, 'scan');
    expect(PurchaseBillDraft.ofDetail(after, businessCurrency: 'EUR').toPayload(), {...read.toPayload()});
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's draft save refuses what the server's save_purchase_draft_v1 refuses before it reads the category, in the
// server's order and with its words: an unknown purchase, another member's receipt, a change of kind, a document no
// longer a draft and a stale revision, each a bare raise (P0001). Each case also names a category the business does not
// offer, so the refusal proves it comes before the category check (DKX01). A refusal changes nothing. A bill saved or
// refiled under a category keeps the text the server keeps (its label, or its code for a built-in one never renamed),
// and the Demo's vendor figures group the bill's cost under that text.
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/data/vendor_kpi_repository.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

const _ws = 'ws-1';
const _supplies = 'cat-supplies';
const _snacks = 'cat-snacks';
const _nothing = 'cat-nothing';

/// The server's bare refusal: SQLSTATE P0001, its message word for word, no detail.
Matcher _refused(String message) => throwsA(
  isA<PostgrestException>()
      .having((e) => e.code, 'code', PgCode.raiseException)
      .having((e) => e.message, 'message', message)
      .having((e) => e.details, 'details', isNull),
);

void main() {
  late FakePurchaseRepository purchases;
  late String me;

  setUp(() {
    me = 'member-1';
    purchases = FakePurchaseRepository(actor: () => me)
      ..expenseCategories = ((_) async => [
        // a built-in category never renamed keeps its code; one the business named keeps its label
        (id: _supplies, code: 'supplies', filed: 'supplies', retired: false),
        (id: _snacks, code: 'snacks', filed: 'Snacks & drinks', retired: false),
      ]);
  });

  PurchaseBillDraft bill({String? purchaseId, int expectedRevision = 0, String? categoryId, int gross = 4200}) =>
      PurchaseBillDraft(
        purchaseId: purchaseId,
        expectedRevision: expectedRevision,
        grossCents: gross,
        reference: 'B-1',
        supplierId: 's-1',
        originalDate: DateTime(2026, 11, 2),
        categoryId: categoryId,
      );

  PurchaseReceiptDraft receipt({String? purchaseId, int expectedRevision = 0, String category = 'supplies'}) =>
      PurchaseReceiptDraft(
        purchaseId: purchaseId,
        expectedRevision: expectedRevision,
        category: category,
        lines: const [PurchaseLineDraft(grossCents: 1250)],
      );

  Future<PurchaseDetail> saved(String requestId, PurchaseDraft draft) async =>
      purchases.fetchDetail(_ws, await purchases.saveDraft(_ws, requestId, draft));

  test('an unknown purchase is refused before its category, and nothing is added', () async {
    await expectLater(
      purchases.saveDraft(_ws, 'r-1', bill(purchaseId: 'demo-purchase-9', categoryId: _nothing)),
      _refused('unknown purchase'),
    );
    expect(purchases.documents, isEmpty);
  });

  test('another member\'s receipt is refused before its category, and stays as it was', () async {
    final mine = await saved('r-1', receipt());
    me = 'member-2';
    await expectLater(
      purchases.saveDraft(_ws, 'r-2', receipt(purchaseId: mine.summary.id, expectedRevision: 1, category: 'nothing')),
      _refused('not your purchase'),
    );
    expect((await purchases.fetchDetail(_ws, mine.summary.id)).revision, mine.revision);
  });

  test('a change of kind is refused before its category, and the bill stays a bill', () async {
    final held = await saved('r-1', bill(categoryId: _supplies));
    await expectLater(
      purchases.saveDraft(_ws, 'r-2', receipt(purchaseId: held.summary.id, expectedRevision: 1, category: 'nothing')),
      _refused('the kind of a purchase does not change'),
    );
    expect((await purchases.fetchDetail(_ws, held.summary.id)).summary.kind, PurchaseKind.bill);
  });

  test('a document no longer a draft is refused before its revision and its category', () async {
    final held = await saved('r-1', bill(categoryId: _supplies));
    await purchases.submitBill(_ws, held.summary.id, held.revision, 'submit-1');
    // the revision is stale too: the state is read first, as on the server
    await expectLater(
      purchases.saveDraft(_ws, 'r-2', bill(purchaseId: held.summary.id, expectedRevision: 7, categoryId: _nothing)),
      _refused('only a draft can be edited'),
    );
    final after = await purchases.fetchDetail(_ws, held.summary.id);
    expect((after.summary.state, after.summary.grossCents), (PurchaseState.pending, 4200));
  });

  test('a stale revision is refused before its category, and the draft keeps what it held', () async {
    final held = await saved('r-1', bill(categoryId: _supplies));
    await expectLater(
      purchases.saveDraft(
        _ws,
        'r-2',
        bill(purchaseId: held.summary.id, expectedRevision: held.revision - 1, categoryId: _nothing, gross: 9900),
      ),
      _refused('stale revision'),
    );
    final after = await purchases.fetchDetail(_ws, held.summary.id);
    expect((after.revision, after.summary.grossCents), (held.revision, 4200));
  });

  test('a bill keeps its category\'s text: the code of a built-in one, the label of a named one', () async {
    final built = await saved('r-1', bill(categoryId: _supplies));
    expect((built.summary.categoryId, built.summary.category), (_supplies, 'supplies'));
    final named = await saved('r-2', bill(purchaseId: built.summary.id, expectedRevision: 1, categoryId: _snacks));
    expect((named.summary.categoryId, named.summary.category), (_snacks, 'Snacks & drinks'));
    final none = await saved('r-3', bill(purchaseId: built.summary.id, expectedRevision: 2));
    expect((none.summary.categoryId, none.summary.category), (null, ''));
  });

  test('a bill refiled under another category keeps that category\'s text', () async {
    final held = await saved('r-1', bill(categoryId: _supplies));
    await purchases.setBillCategory(_ws, 'c-1', PurchaseBillCategoryChange(detail: held, categoryId: _snacks));
    final after = await purchases.fetchDetail(_ws, held.summary.id);
    expect((after.summary.categoryId, after.summary.category), (_snacks, 'Snacks & drinks'));
  });

  test('the vendor figures group an approved bill\'s cost under its category\'s text', () async {
    final held = await saved('r-1', bill(categoryId: _snacks));
    await purchases.submitBill(_ws, held.summary.id, held.revision, 'submit-1');
    await purchases.decideBill(
      _ws,
      held.summary.id,
      held.revision,
      approve: true,
      reason: '',
      requestId: 'decide-1',
    );
    final k = await DemoVendorKpiRepository(
      purchases: purchases,
      now: DateTime(2026, 11, 20),
    ).quality(_ws, fromMonth: '2026-01', toMonth: '2026-12');
    expect(k.categories.map((c) => (c.category, c.documents)), [('Snacks & drinks', 1)]);
  });
}

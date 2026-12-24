// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's draft save refuses what the server's save_purchase_draft_v1 refuses before it reads the category, in the
// server's order and with its words: an unknown purchase, another member's receipt, a supplier bill the caller may not
// capture, a change of kind, a document no longer a draft and a stale revision, the last two and the unknown purchase under codes of their own; a new draft
// sent with a revision other than 0 is a stale revision too. A bill sent by someone without the right to capture
// bills is refused for that right first, before an unknown purchase, a stale revision or a debit another bill names.
// Each case also names a category the business does not offer, so the refusal proves it comes before the category
// check (DKX01). A refusal changes nothing. A bill saved or
// refiled under a category keeps the text the server keeps (its label, or its code for a built-in one never renamed),
// and the Demo's vendor figures group the bill's cost under that text.
import 'package:deskilo/core/codes/dk_code.dart';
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
/// A refusal saying [message] under [code]; a bare raise has no detail.
Matcher _refused(String message, [String code = PgCode.raiseException]) => throwsA(
  isA<PostgrestException>()
      .having((e) => e.code, 'code', code)
      .having((e) => e.message, 'message', message)
      .having((e) => e.details, 'details', code == DkCode.dkg11 ? contains('"purchase"') : isNull),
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

  PurchaseBillDraft bill({
    String? purchaseId,
    int expectedRevision = 0,
    String? categoryId,
    int gross = 4200,
    String? sourceBankLineId,
  }) =>
      PurchaseBillDraft(
        purchaseId: purchaseId,
        expectedRevision: expectedRevision,
        grossCents: gross,
        reference: 'B-1',
        supplierId: 's-1',
        originalDate: DateTime(2026, 11, 2),
        categoryId: categoryId,
        sourceBankLineId: sourceBankLineId,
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
      _refused('unknown purchase', DkCode.dkg11),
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
      _refused('only a draft can be edited', DkCode.dkd01),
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
      _refused('stale revision', DkCode.dk409),
    );
    final after = await purchases.fetchDetail(_ws, held.summary.id);
    expect((after.revision, after.summary.grossCents), (held.revision, 4200));
  });

  test('a bill edited without the right to capture bills is refused before its kind, state, revision and category',
      () async {
    final held = await saved('r-1', bill(categoryId: _supplies));
    await purchases.submitBill(_ws, held.summary.id, held.revision, 'submit-1');
    purchases.mayCaptureBills = (_) => false;
    // a receipt sent over a bill no longer a draft, at a stale revision and an unknown category: the right is read
    // before all of them, as on the server
    await expectLater(
      purchases.saveDraft(_ws, 'r-2', receipt(purchaseId: held.summary.id, expectedRevision: 7, category: 'nothing')),
      _refused('not allowed to capture supplier bills'),
    );
    final after = await purchases.fetchDetail(_ws, held.summary.id);
    expect((after.summary.kind, after.summary.state, after.revision), (PurchaseKind.bill, PurchaseState.pending, 1));
  });

  test('a new bill without the right to capture bills is refused before its revision and category, adding nothing',
      () async {
    purchases.mayCaptureBills = (_) => false;
    // a revision and a category the server would refuse too: the right is read first, from the draft's own kind
    await expectLater(
      purchases.saveDraft(_ws, 'r-1', bill(expectedRevision: 1, categoryId: _nothing)),
      _refused('not allowed to capture supplier bills'),
    );
    expect(purchases.documents, isEmpty);
  });

  test('a bill naming an unknown purchase without the right to capture bills is refused for the right first', () async {
    purchases.mayCaptureBills = (_) => false;
    await expectLater(
      purchases.saveDraft(_ws, 'r-1', bill(purchaseId: 'demo-purchase-9', categoryId: _nothing)),
      _refused('not allowed to capture supplier bills'),
    );
    expect(purchases.documents, isEmpty);
  });

  test('a new bill from a debit another bill names is refused for the right first when the caller holds none',
      () async {
    await saved('r-1', bill(categoryId: _supplies, sourceBankLineId: 'line-1'));
    purchases.mayCaptureBills = (_) => false;
    await expectLater(
      purchases.saveDraft(_ws, 'r-2', bill(categoryId: _supplies, sourceBankLineId: 'line-1')),
      _refused('not allowed to capture supplier bills'),
    );
    expect(purchases.documents, hasLength(1));
  });

  test('a bill saved before the right was withdrawn is replayed under its request id', () async {
    final first = await purchases.saveDraft(_ws, 'r-1', bill(categoryId: _supplies));
    purchases.mayCaptureBills = (_) => false;
    // the request log answers a lost reply before any check, as on the server
    expect(await purchases.saveDraft(_ws, 'r-1', bill(categoryId: _supplies)), first);
  });

  test('a member saves a new receipt without the right to capture bills', () async {
    purchases.mayCaptureBills = (_) => false;
    final mine = await saved('r-1', receipt());
    expect((mine.summary.kind, mine.revision), (PurchaseKind.memberReceipt, 1));
  });

  test('another member\'s receipt is refused as not theirs, whatever their right to capture bills', () async {
    final mine = await saved('r-1', receipt());
    me = 'member-2';
    purchases.mayCaptureBills = (_) => false;
    await expectLater(
      purchases.saveDraft(_ws, 'r-2', receipt(purchaseId: mine.summary.id, expectedRevision: 1)),
      _refused('not your purchase'),
    );
  });

  test('a member edits their own receipt without the right to capture bills', () async {
    purchases.mayCaptureBills = (_) => false;
    final mine = await saved('r-1', receipt());
    final again = await saved('r-2', receipt(purchaseId: mine.summary.id, expectedRevision: 1, category: 'snacks'));
    expect((again.revision, again.summary.category), (2, 'Snacks & drinks'));
  });

  test('a new draft sent with a revision is refused as stale before its category, and nothing is added', () async {
    await expectLater(
      purchases.saveDraft(_ws, 'r-1', bill(expectedRevision: 1, categoryId: _nothing)),
      _refused('stale revision', DkCode.dk409),
    );
    await expectLater(
      purchases.saveDraft(_ws, 'r-2', receipt(expectedRevision: 3, category: 'nothing')),
      _refused('stale revision', DkCode.dk409),
    );
    expect(purchases.documents, isEmpty);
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

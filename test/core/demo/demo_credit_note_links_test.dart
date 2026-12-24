// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo says of a supplier's credit note as the server does: the bill it names, the notes of a bill with what each
// took back, and who may apply one.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/demo/seed/demo_purchase_seed.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/supplier_credit_note.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../features/money/supplier_credit_note_demo.dart';

/// Five bags of the kit's bill taken back, under the number [reference].
SupplierCreditNoteDraft fiveBags(PurchaseDetail bill, {String reference = 'AV-77', String? billId, String? currency}) =>
    SupplierCreditNoteDraft(
      billId: billId ?? bill.summary.id,
      supplierId: bill.summary.supplierId,
      currency: currency,
      reference: reference,
      originalDate: DateTime(2026, 12, 20),
      lines: const [
        PurchaseLineDraft(grossCents: 9759, description: 'Coffee beans', taxCents: 509, taxRatePercent: 5.5, quantity: 5, unit: 'bag'),
      ],
    );

void main() {
  late FakePurchaseRepository repo;
  Future<PurchaseDetail> bill() => repo.fetchDetail('ws', 'bill-1');

  setUp(() async => repo = await demoWithHeldBill());

  test('a saved note names its bill, and the bill lists it as not applied yet', () async {
    final id = await repo.saveDraft('ws', 'save', fiveBags(await bill()));
    final note = await repo.fetchDetail('ws', id);
    expect((note.originalDocumentId, note.summary.supplierId, note.supplierName), ('bill-1', 's-1', 'Agence Numa'));
    expect((note.correctedBill?.id, note.correctedBill?.reference), ('bill-1', 'F-bill-1'));
    final listed = (await bill()).creditNotes.single;
    expect((listed.id, listed.reference, listed.grossCents, listed.applied), (id, 'AV-77', 9759, false));
    expect((listed.lines.single.description, listed.lines.single.quantity.text), ('Coffee beans', '5'));
    expect((await bill()).obligations.single.remainingCents, 79343);
  });

  test('applied, it lowers the bill to 695.84 and ends its hold', () async {
    final id = await repo.saveDraft('ws', 'save', fiveBags(await bill()));
    await repo.applyCreditNote('ws', id, 1, 'apply');
    final read = await bill();
    expect((read.obligations.single.state, read.obligations.single.remainingCents), (ObligationState.open, 69584));
    expect(read.creditNotes.single.applied, isTrue);
  });

  test('a note for a bill nobody knows, or in another currency, is refused', () async {
    final held = await bill();
    Matcher refused(String detail) =>
        throwsA(isA<PostgrestException>().having((e) => '${e.code} ${e.details}', 'refusal', allOf(startsWith(DkCode.dkg11), contains(detail))));
    await expectLater(repo.saveDraft('ws', 'a', fiveBags(held, billId: 'nobody')), refused('original_document_id'));
    await expectLater(repo.saveDraft('ws', 'b', fiveBags(held, currency: 'CHF')), refused('not_of_the_bill'));
  });

  group('who may apply it', () {
    test('a person alone at any amount', () async {
      expect((await bill()).creditNoteRule!.mayApply(9759), isTrue);
    });

    test('with somebody else there only below the limit, and that person is named', () async {
      repo = await demoWithHeldBill(second: true, limitUnits: 50);
      final rule = (await bill()).creditNoteRule!;
      expect((rule.mayApply(9759), rule.mayApply(4999), rule.waits.who.join()), (false, true, 'Bea'));
    });

    test('nobody is told who records no bills', () async {
      repo.mayCaptureBills = (_) => false;
      expect((await bill()).creditNoteRule, isNull);
    });
  });

  test('who reads only their own documents reads no other document in them', () async {
    final id = await repo.saveDraft('ws', 'save', fiveBags(await bill()));
    repo.ownOnlyFor = () => 'member-1';
    expect((await bill()).creditNotes, isEmpty);
    expect((await repo.fetchDetail('ws', id)).correctedBill, isNull);
  });

  test('in the demo space the waiting note names the cleaning bill, and the held bill can take one', () async {
    final demo = seedDemoPurchasing(DateTime(2026, 12, 20), workspaceId: 'ws-1').purchases;
    expect((await demo.fetchDetail('ws-1', 'demo-credit-cleaning')).correctedBill?.reference, 'NC-8810');
    expect((await demo.fetchDetail('ws-1', 'demo-bill-beans-held')).creditNoteRule, isNotNull);
  });
}

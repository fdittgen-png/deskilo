// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4369 -- the Demo's TSE: the owner connects it (its secrets kept, never shown again), a German till's sale is signed and
// its receipt reads what was signed; with the TSE out of reach the next sale is final with its outage and no number. A
// till outside Germany is given no TSE.
import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/demo_tse_connection.dart';
import 'package:deskilo/core/demo/data/demo_tse_signer.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/features/money/domain/counter_receipt_tse.dart';
import 'package:deskilo/features/money/domain/counter_till.dart'
    show TillTender;
import 'package:deskilo/features/money/domain/till_line.dart';
import 'package:deskilo/features/money/domain/tse_connection.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('the owner connects the TSE with its three secrets; only their names come back', () async {
    final connection = DemoTseConnection();
    final status = await connection.connect(
      demoSecondSpaceId,
      tssId: '9b1c4a52-1d7e-4f43-8f0a-3c2d1e0f9a87',
      environment: TseEnvironment.test,
      secrets: {for (final k in TseSecret.values) k.wire: 'demo-${k.wire}'},
    );
    expect([status.connected, status.complete], [true, true]);
    expect(status.secretsSet, ['admin_pin', 'api_key', 'api_secret']);
    expect((await connection.disconnect(demoSecondSpaceId)).connected, isFalse);
  });

  test('a German till sale is signed as number 1; with the TSE out the next is final with its outage', () async {
    final till = DemoTill(
      country: 'DE',
      currency: 'EUR',
      vatPercent: 19,
      tse: demoTseSignerFor('DE'),
    );
    Future<CounterReceiptTse?> sell(String id) async {
      final draft = await till.draft(
        demoSecondSpaceId,
        requestId: 'tse-$id',
        lines: const [
          TillLine(
            itemId: 'demo-item-mugs',
            name: 'Mug',
            quantity: '1',
            unit: 'pc',
          ),
        ],
      );
      await till.finalize(
        demoSecondSpaceId,
        requestId: 'tse-$id-f',
        receiptId: draft.receiptId,
        expectedRevision: draft.revision,
        tenders: [
          TillTender(kind: 'cash', amountMinor: draft.totals.grossMinor),
        ],
      );
      return (await till.receipt(demoSecondSpaceId, draft.receiptId)).tse;
    }

    final signed = (await sell('a'))!;
    expect(
      [signed.signed, signed.number, signed.signatureCounter],
      [true, 1, 2],
    );
    expect(signed.qrCodeData, startsWith('V0;demo-till-1;Kassenbeleg-V1;'));
    till.tse!.out = true;
    final outage = (await sell('b'))!;
    expect(
      [outage.signed, outage.number, outage.failure],
      [false, null, 'unreachable'],
    );
  });

  test('#4611 a German return is signed like a sale: the next transaction, the amount it credits negative', () async {
    final till = DemoTill(
      country: 'DE',
      currency: 'EUR',
      vatPercent: 19,
      tse: demoTseSignerFor('DE'),
    );
    final sold = await till.sellForCash(
      demoSecondSpaceId,
      'r-a',
      itemId: 'demo-item-mugs',
      name: 'Mug',
    );
    await till.takeBackWhole(
      demoSecondSpaceId,
      'r-b',
      sold,
      reason: 'returned',
    );
    final back = (await till.book(demoSecondSpaceId)).receipts
        .firstWhere((r) => r.kind == 'correction');
    final doc = await till.receipt(demoSecondSpaceId, back.id);
    expect(
      [
        doc.isCorrection,
        doc.corrects?.receiptId,
        doc.tse?.signed,
        doc.tse?.number,
      ],
      [true, sold, true, 2],
    );
    expect(doc.tse!.qrCodeData, contains('Beleg^-'));
  });

  test('#4614 the change paid into a German drawer is signed first, as a transfer of cash in', () async {
    final drawer = DemoTillDrawer()..tse = demoTseSignerFor('DE');
    await drawer.seedSignedFloat(demoSecondSpaceId);
    final signed = drawer.signedEntries.values.single;
    expect([signed['state'], signed['number']], ['signed', 1]);
    expect(signed['qr_code_data'], contains('AVTransfer^50.00'));
    expect(
      DemoTillDrawer().signedEntries,
      isEmpty,
      reason: 'a drawer outside Germany signs nothing',
    );
  });

  test('#4819 cash signed in a German drawer is stamped on the Demo\'s day', () async {
    final drawer = DemoTillDrawer()
      ..tse = demoTseSignerFor('DE')
      ..clock = () => DateTime.utc(2026, 5, 13, 8);
    await drawer.seedSignedFloat(demoSecondSpaceId);
    expect(drawer.signedEntries.values.single['time_end'], startsWith('2026-05-13T09:00'));
  });

  test('a till outside Germany is given no TSE', () {
    expect(demoTseSignerFor('FR'), isNull);
    expect(demoTseSignerFor(''), isNull);
    expect(demoTseSignerFor('de'), isNotNull);
  });
}

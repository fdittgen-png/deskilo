// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4968 -- the match of purchasing as one rule (purchase_match.dart, the same as 1152's server checks): a receipt line
// accepts and rejects within what is left, a rejection says why, only accepted goods count, a bill is matched against
// what the earlier bills left, and its difference beyond the tolerance holds it. The receipt draft reads the same rule.
import 'package:deskilo/features/money/domain/purchase_match.dart';
import 'package:deskilo/features/money/domain/purchase_order.dart';
import 'package:deskilo/features/money/domain/purchase_order_receipt.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';

/// A quantity, exactly.
ExactQuantity _q(num n) => ExactQuantity.parse('$n');

PurchaseOrder _order({num received = 0, num rejected = 0}) => PurchaseOrder(
  id: 'o1',
  reference: '2026-0001',
  supplierId: 's1',
  supplierName: 'Alpha',
  state: PurchaseOrderState.partlyReceived,
  currency: 'EUR',
  revision: 3,
  lines: [
    PurchaseOrderLine(
      lineNo: 1,
      description: 'Cups',
      quantity: 10,
      unitPriceCents: 100,
      receivedQuantity: _q(received),
      rejectedQuantity: _q(rejected),
    ),
  ],
);

void main() {
  group('a receipt line', () {
    test('accepts and rejects within what is left of the order line', () {
      ReceiptLineProblem? check(num accepting, num rejecting, [String reason = 'torn']) => receiptLineProblem(
        ordered: _q(10),
        received: _q(6),
        rejected: _q(2),
        accepting: _q(accepting),
        rejecting: _q(rejecting),
        reason: reason,
      );
      expect(check(2, 0), isNull);
      expect(check(1, 1), isNull);
      expect(check(3, 0), ReceiptLineProblem.moreThanOrdered);
      expect(check(1, 2), ReceiptLineProblem.moreThanOrdered, reason: 'a rejection counts towards what is left');
      expect(check(0, 0), ReceiptLineProblem.quantity);
      expect(check(-1, 2), ReceiptLineProblem.quantity);
      expect(check(0, 1, '  '), ReceiptLineProblem.reason);
      expect(receiptLineLeft(ordered: _q(10), received: _q(6), rejected: _q(2)), _q(2));
      expect(receiptLineLeft(ordered: _q(10), received: _q(9), rejected: _q(2)), ExactQuantity.zero);
    });

    test('names the problems as the server details them', () {
      for (final p in ReceiptLineProblem.values) {
        expect(ReceiptLineProblem.fromWire(p.wire), p);
      }
      expect(ReceiptLineProblem.fromWire('other'), isNull);
    });
  });

  group('the amount a bill is matched against', () {
    test('counts only the accepted goods, each line rounded', () {
      expect(acceptedGoodsCents([(accepted: _q(6), unitPriceCents: 100), (accepted: _q(1.5), unitPriceCents: 33)]), 650);
      expect(_order(received: 6, rejected: 2).acceptedCents, 600);
    });

    test('is what the earlier approved bills of the order left, never below zero', () {
      expect(expectedPayableCents(acceptedCents: 1000), 1000);
      expect(expectedPayableCents(acceptedCents: 1000, billedBeforeCents: 400), 600);
      expect(expectedPayableCents(acceptedCents: 1000, billedBeforeCents: 1010), 0);
    });
  });

  test('a line captured gross-only counts its gross less its tax, never nothing', () {
    expect(lineNetCents(netCents: 1000, grossCents: 1200, taxCents: 200), 1000);
    expect(lineNetCents(grossCents: 1200, taxCents: 200), 1000);
    expect(lineNetCents(grossCents: 1200), 1200);
  });

  test('a difference beyond the tolerance, or another currency, holds the bill', () {
    expect(varianceHeld(billedNetCents: 1010, expectedCents: 1000, tolerancePercent: 2), isFalse);
    expect(varianceHeld(billedNetCents: 1020, expectedCents: 1000, tolerancePercent: 2), isFalse);
    expect(varianceHeld(billedNetCents: 1021, expectedCents: 1000, tolerancePercent: 2), isTrue);
    expect(varianceHeld(billedNetCents: 979, expectedCents: 1000, tolerancePercent: 2), isTrue);
    expect(varianceHeld(billedNetCents: 1001, expectedCents: 1000, tolerancePercent: 0), isTrue);
    expect(varianceHeld(billedNetCents: 50, expectedCents: 0, tolerancePercent: 100), isTrue);
    expect(varianceHeld(billedNetCents: 0, expectedCents: 0, tolerancePercent: 0), isFalse);
    expect(
      varianceHeld(billedNetCents: 1000, expectedCents: 1000, tolerancePercent: 2, sameCurrency: false),
      isTrue,
    );
  });

  test('a supplier reference is compared without case and surrounding spaces; a blank one never', () {
    expect(supplierReferenceKey('  Inv-7 '), supplierReferenceKey('inv-7'));
    expect(supplierReferenceKey('INV-7'), isNot(supplierReferenceKey('INV-8')));
    expect(supplierReferenceKey('   '), isNull);
  });

  group('the receipt draft', () {
    final today = DateTime(2026, 12, 11);
    PurchaseOrderReceiptDraft draft(num accepted, [ReceiptRejection? rejection]) => PurchaseOrderReceiptDraft(
      order: _order(received: 6),
      receivedOn: DateTime(2026, 12, 10),
      quantities: {1: _q(accepted)},
      rejected: {1: ?rejection},
    );

    test('records what was accepted and what was rejected with its reason', () {
      final d = draft(2, ReceiptRejection(quantity: _q(2), reason: ' broken '));
      expect(d.problemsOn(today), isEmpty);
      expect(d.toLines(), [
        {'line_no': 1, 'quantity': '2', 'rejected_quantity': '2', 'rejection_reason': 'broken'},
      ]);
      expect(draft(0, ReceiptRejection(quantity: _q(4), reason: 'wet')).problemsOn(today), isEmpty,
          reason: 'a line may reject everything that arrived');
    });

    test('refuses a rejection without its reason and more than is left', () {
      expect(draft(1, ReceiptRejection(quantity: _q(1), reason: '')).problemsOn(today),
          [PurchaseOrderReceiptProblem.rejectionReason]);
      expect(draft(3, ReceiptRejection(quantity: _q(2), reason: 'torn')).problemsOn(today),
          [PurchaseOrderReceiptProblem.tooMany]);
      expect(draft(0).problemsOn(today), [PurchaseOrderReceiptProblem.nothing]);
    });

    test('a line that rejected goods has less left to arrive', () {
      expect(_order(received: 6, rejected: 2).lines.single.remaining, _q(2));
    });
  });
}

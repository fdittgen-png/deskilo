// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4583 -- the customer's note of a counter sale: set before or after the first line, sent trimmed with every draft,
// kept by the receipt and printed on it; a sale made keeps it, the next customer starts without one.
import 'dart:convert';

import 'package:deskilo/core/demo/data/demo_till.dart';
import 'package:deskilo/features/money/domain/counter_till.dart';
import 'package:deskilo/features/money/domain/escpos_receipt.dart';
import 'package:deskilo/features/money/domain/till_report_data.dart';
import 'package:deskilo/features/money/presentation/till_session.dart';
import 'package:flutter_test/flutter_test.dart';

ReceiptPrint _print({String note = ''}) => ReceiptPrint(
  business: 'Shop',
  title: 'Receipt R-00001',
  issuedAt: '2026-12-01 09:41',
  lines: const [ReceiptPrintLine(label: 'Oat milk', amount: '4.20')],
  taxLabel: 'of which tax',
  tax: '0.70',
  totalLabel: 'TOTAL',
  total: '4.20',
  tenders: const [],
  footer: 'Thank you',
  note: note,
);

void main() {
  test('the note goes trimmed with every draft, the receipt keeps it, and the next customer starts without one', () async {
    final till = DemoTill(country: 'FR', currency: 'EUR', vatPercent: 20);
    final s = TillSession(port: till, workspaceId: 'ws-1');
    addTearDown(s.dispose);

    await s.setNote('  Gift wrap, please  ');
    expect(s.note.value, 'Gift wrap, please');
    expect(
      s.state.value.draft,
      isNull,
      reason: 'an empty basket sends nothing',
    );

    await s.add(itemId: 'demo-item-milk', name: 'Oat milk', unit: 'l');
    expect(
      s.state.value.draft!.note,
      'Gift wrap, please',
      reason: 'the first draft carries the note set before it',
    );

    await s.setNote('');
    expect(
      s.state.value.draft!.note,
      isEmpty,
      reason: 'an empty note takes it away',
    );

    await s.setNote('Paid by the neighbour');
    expect(s.state.value.draft!.note, 'Paid by the neighbour');
    await s.payCash(s.state.value.draft!.totals.grossMinor);
    final sold = s.state.value.sold!;
    expect(
      (await till.receipt('ws-1', sold.receiptId)).note,
      'Paid by the neighbour',
    );

    await s.setNote('changed after the sale');
    expect(
      s.note.value,
      'Paid by the neighbour',
      reason: 'a sale made keeps its note',
    );

    s.next();
    expect(s.note.value, isEmpty);
  });

  test('a draft header sends a note only when it says something, and the draft reads it back', () {
    expect(const TillDraftHeader(tillId: 't', note: '  ').toJson(), {
      'till_id': 't',
    });
    expect(const TillDraftHeader(note: ' Gift ').toJson(), {'note': 'Gift'});
    final draft = TillDraft.fromJson({
      'receipt_id': 'r',
      'revision': 1,
      'note': 'Gift',
      'totals': {
        'net_minor': 100,
        'tax_minor': 20,
        'gross_minor': 120,
        'currency': 'EUR',
      },
      'lines': <Object>[],
    });
    expect(draft.note, 'Gift');
  });

  test('the roll prints the note under the payment, and a receipt without one prints as before', () {
    final withNote = latin1.decode(
      encodeReceipt(_print(note: 'Gift wrap'), const EscposProfile()),
      allowInvalid: true,
    );
    expect(withNote, contains('Gift wrap'));
    final controlled = encodeReceipt(
      _print(note: 'Gift\x1Bp\x00\x19\x7F'),
      const EscposProfile(),
    );
    expect(
      latin1.decode(controlled, allowInvalid: true),
      contains('Gift p   '),
      reason: 'a control character prints as a space, never as a command',
    );
    expect(
      withNote.indexOf('Gift wrap'),
      lessThan(withNote.indexOf('Thank you')),
    );
    // without a note the roll is byte-identical to its goldens (escpos_receipt_test)
    expect(
      encodeReceipt(_print(note: 'Gift wrap'), const EscposProfile()).length,
      greaterThan(encodeReceipt(_print(), const EscposProfile()).length),
    );
    expect(
      tillReportData(_print(note: 'Gift wrap'))['receipt_note'],
      'Gift wrap',
    );
    expect(tillReportData(_print())['receipt_note'], '');
  });
}

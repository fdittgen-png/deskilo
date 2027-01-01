// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 -- what is left to deliver per goods line, and what a typed delivery may send: a blank or zero line is left out,
// a line above what is left, negative or not a number is that line's problem, decimals in either notation are read.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/trace/refusal_text.dart';
import 'package:deskilo/features/money/domain/goods_delivery.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

ExactQuantity q(String t) => ExactQuantity.parse(t);

final _beans = (lineId: 'l1', label: 'Beans 1 kg', quantity: q('5'));
final _cups = (lineId: 'l2', label: 'Cups', quantity: q('2.5'));

void main() {
  test('a short stock says the place, what it has and what was asked; without a place, the general words', () {
    final en = AppLocalizationsEn();
    PostgrestException refusal(String? details) =>
        PostgrestException(message: 'not enough in stock', code: DkCode.dkg03, details: details);
    expect(
      knownRefusalText(
        en,
        refusal('{"item": "Mugs", "item_id": "i-1", "place": "Main store", "location_id": "p-1", "have": "4", "asked": "12"}'),
      ),
      'Main store: 4 there, 12 asked. Nothing was moved.',
    );
    expect(knownRefusalText(en, refusal('5b0c0a7e-0000-4000-8000-000000000001')), en.refusalStockNotEnough);
    expect(knownRefusalText(en, refusal(null)), en.refusalStockNotEnough);
  });

  test('what is left adds every delivery of a line, never below zero', () {
    final lines = deliverableLines(
      [_beans, _cups],
      [
        GoodsDelivery(
          id: 'd1',
          deliveredAt: DateTime(2026, 12),
          lines: {'l1': q('2')},
        ),
        GoodsDelivery(
          id: 'd2',
          deliveredAt: DateTime(2026, 12, 2),
          lines: {'l1': q('1'), 'l2': q('2.5')},
        ),
      ],
    );
    expect(
      lines.map((l) => (l.lineId, l.delivered.text, l.left.text, l.done)),
      [('l1', '3', '2', false), ('l2', '2.5', '0', true)],
    );
  });

  test('what was credited before it left is no more to deliver, and the line is done without it', () {
    final lines = deliverableLines(
      [_beans, _cups],
      [GoodsDelivery(id: 'd1', deliveredAt: DateTime(2026, 12), lines: {'l1': q('2')})],
      {'l1': q('2'), 'l2': q('2.5')},
    );
    expect(
      lines.map((l) => (l.lineId, l.credited.text, l.left.text, l.done)),
      [('l1', '2', '1', false), ('l2', '2.5', '0', true)],
    );
    expect(checkDelivery(lines, {'l1': '2'}).problems, {'l1': DeliveryLineProblem.moreThanLeft});
  });

  test('a typed delivery sends what is within what is left, and names each other line', () {
    final lines = deliverableLines([_beans, _cups], const []);
    final ok = checkDelivery(lines, {'l1': '2', 'l2': '1,5'});
    expect(ok.ok, isTrue);
    expect(ok.lines.map((k, v) => MapEntry(k, v.text)), {
      'l1': '2',
      'l2': '1.5',
    });
    expect(deliveryLinesJson(ok.lines), [
      {'line_id': 'l1', 'quantity': '2'},
      {'line_id': 'l2', 'quantity': '1.5'},
    ]);
    final bad = checkDelivery(lines, {'l1': '6', 'l2': 'a lot'});
    expect(bad.problems, {
      'l1': DeliveryLineProblem.moreThanLeft,
      'l2': DeliveryLineProblem.malformed,
    });
    expect(checkDelivery(lines, {'l1': '-1'}).problems, {
      'l1': DeliveryLineProblem.negative,
    });
    expect(checkDelivery(lines, {'l1': ' ', 'l2': '0'}).empty, isTrue);
  });

  test('the goods lines of a document are its lines supplied as goods, with their line id', () {
    Map<String, Object?> line(
      String id,
      String supply,
      String qty,
      String label,
    ) => {
      'kind': supply,
      'label': label,
      'amount_cents': 500,
      'vat_percent': 0,
      'vat_category': 'S',
      'commercial': {
        'version': 1,
        'line_id': id,
        'quantity': qty,
        'unit': {'code': 'piece', 'un_ece_code': 'C62', 'label': 'pc'},
        'unit_price': {
          'amount': '1',
          'currency': 'EUR',
          'basis': 'net',
          'base_quantity': '1',
        },
        'supply': supply,
        'tax_facts': <String, Object?>{},
        'amounts': {
          'currency': 'EUR',
          'net_minor': '500',
          'tax_minor': '0',
          'gross_minor': '500',
          'rule': 'half_up_per_line',
        },
      },
    };
    final goods = goodsLinesOf([
      invoiceLineFromSnapshot(line('l1', 'goods', '5', 'Beans')),
      invoiceLineFromSnapshot(line('l2', 'general', '1', 'Workshop')),
      const InvoiceLine(label: 'Old line', amountCents: 100),
    ]);
    expect(goods.map((g) => (g.lineId, g.label, g.quantity.text)), [
      ('l1', 'Beans', '5'),
    ]);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4561 C3 -- a delivery note prints the lines this delivery took and what was left of each after it and every
// delivery before it; a line it did not take is not on it; no price is printed.
import 'package:deskilo/features/money/domain/delivery_note_report.dart';
import 'package:deskilo/features/money/domain/goods_delivery.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart'
    show ExactQuantity;
import 'package:flutter_test/flutter_test.dart';

ExactQuantity q(String t) => ExactQuantity.parse(t);

void main() {
  final goods = [
    (lineId: 'l1', label: 'Mugs', quantity: q('20')),
    (lineId: 'l2', label: 'Cups', quantity: q('5')),
  ];
  final first = GoodsDelivery(
    id: 'd1',
    deliveredAt: DateTime(2026, 12),
    lines: {'l1': q('12')},
  );
  final second = GoodsDelivery(
    id: 'd2',
    deliveredAt: DateTime(2026, 12, 2),
    lines: {'l1': q('5'), 'l2': q('5')},
  );

  Map<String, Object?> note(GoodsDelivery d, {Map<String, ExactQuantity> credited = const {}}) => deliveryNoteReportData(
    d,
    goods: (document: (lines: goods, customerCodes: const {}), tracked: const {}, credited: credited),
    deliveries: [first, second],
    heading: (
      source: 'F-2026-0042',
      customer: (
        name: 'Bruno Kessler',
        address: '1 rue de la Paix\n75002 Paris',
      ),
      issuedBy: 'Atelier du Marché',
      purchaseOrder: '',
      letterhead: const {},
    ),
    format: (
      date: (day) => '${day.day}/${day.month}/${day.year}',
      quantity: (t) => t,
    ),
  );

  test('the first note: what it took and what was left then', () {
    final data = note(first);
    expect(data['delivered'], '1/12/2026');
    expect(data['source'], 'F-2026-0042');
    expect(data['client_name'], 'Bruno Kessler');
    expect(data['lines'], [
      {'label': 'Mugs', 'qty': '12', 'left': '8'},
    ]);
  });

  test('what was credited before it left is not left to deliver on the note', () {
    expect(note(first, credited: {'l1': q('3')})['lines'], [
      {'label': 'Mugs', 'qty': '12', 'left': '5'},
    ]);
  });

  test('the second note counts both deliveries; no price anywhere', () {
    final data = note(second);
    expect(data['lines'], [
      {'label': 'Mugs', 'qty': '5', 'left': '3'},
      {'label': 'Cups', 'qty': '5', 'left': '0'},
    ]);
    expect(
      data.keys.where((k) => k.contains('price') || k.contains('total')),
      isEmpty,
    );
  });
}

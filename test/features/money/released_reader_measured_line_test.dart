// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4162 (leaf 5, AC7) / #3731 -- the released app (v1.0.3) reads a line's
// quantity as an integer and prints it; it must not print 1.5 h as 1. A line
// as the server writes it since 1050 is read here with v1.0.3's own two lines,
// copied verbatim: what it prints is true, because the legacy label carries
// the measure. Today's reader prints the plain description and states the
// measure itself, once. Exactly one piece reads the same in both.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter_test/flutter_test.dart';

/// A line as 1050 writes it on a French invoice (pgTAP 654 pins these labels).
Map<String, Object?> _row(
  String label,
  String description,
  String quantity,
  String unit,
  String code,
  String price,
  int gross,
) => {
  'kind': 'service',
  'label': label,
  'quantity': 1,
  'amount_cents': gross,
  'vat_percent': 20,
  'vat_category': 'S',
  'commercial': {
    'version': 1,
    'line_id': 'L-$description',
    if (description != label) 'description': description,
    'quantity': quantity,
    'unit': {
      'code': code,
      'un_ece_code': code == 'piece' ? 'C62' : 'HUR',
      'label': unit,
    },
    'unit_price': {
      'amount': price,
      'currency': 'EUR',
      'basis': 'net',
      'base_quantity': '1',
    },
    'supply': 'general',
    'tax_facts': <String, Object?>{},
    'amounts': {
      'currency': 'EUR',
      'net_minor': '${gross * 100 ~/ 120}',
      'tax_minor': '${gross - gross * 100 ~/ 120}',
      'gross_minor': '$gross',
    },
  },
};

/// What v1.0.3 prints for a line: its two reading lines, verbatim.
({String qty, String label}) _v103(Map<String, Object?> line) {
  // v1.0.3:lib/features/money/domain/invoice.dart:223
  final quantity = (line['quantity'] as num?)?.toInt() ?? 1;
  final label = line['label'] as String? ?? '';
  // v1.0.3:lib/features/money/domain/report_data.dart:275
  final qty = '$quantity';
  return (qty: qty, label: label);
}

void main() {
  final hours = _row(
    'Consulting · 1,5 h × 80,00 EUR',
    'Consulting',
    '1.5',
    'h',
    'hour',
    '80',
    14400,
  );
  final pieces = _row(
    'Mugs · 2 pc × 10,00 EUR',
    'Mugs',
    '2',
    'pc',
    'piece',
    '10',
    2400,
  );
  final one = _row('Cup', 'Cup', '1', 'pc', 'piece', '4', 480);

  test('v1.0.3 prints quantity 1 beside a label that states the measure: a true line', () {
    expect(_v103(hours), (qty: '1', label: 'Consulting · 1,5 h × 80,00 EUR'));
    expect(_v103(pieces), (qty: '1', label: 'Mugs · 2 pc × 10,00 EUR'));
    expect(_v103(one), (
      qty: '1',
      label: 'Cup',
    ), reason: 'exactly one piece is true as it always was');
  });

  test(
    "today's reader prints the plain description and its own measure, once",
    () {
      final line = invoiceLineFromSnapshot(hours);
      expect(line.label, 'Consulting');
      expect(line.printedQuantity, '1.5 h');
      expect(invoiceLineFromSnapshot(pieces).label, 'Mugs');
      expect(invoiceLineFromSnapshot(one).label, 'Cup');
    },
  );

  test('a line issued before 1050 has no description and reads its label, as before', () {
    final before = _row(
      'Consulting',
      'Consulting',
      '1.5',
      'h',
      'hour',
      '80',
      14400,
    );
    expect(invoiceLineFromSnapshot(before).label, 'Consulting');
  });
}

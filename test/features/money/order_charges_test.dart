// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery charges of a quote or an order while it is composed: what the lines and the headers keep and send, and the
// block "Charges" under the lines.
import 'package:deskilo/features/money/domain/customer_order_header.dart';
import 'package:deskilo/features/money/domain/customer_quote_header.dart';
import 'package:deskilo/features/money/domain/document_charge.dart';
import 'package:deskilo/features/money/domain/standalone_line.dart';
import 'package:deskilo/features/money/presentation/standalone/document_charges.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart';
import 'package:flutter_test/flutter_test.dart';

const _group = '11111111-1111-4111-8111-111111111111';

/// A charge line as the server answers it.
StandaloneLine _line(String id, String price, {bool auto = true, String group = _group, String? no}) =>
    StandaloneLine.fromJson(JsonReader.of({
      'line_id': id,
      'description': 'Freight',
      'quantity': '1',
      'unit': {'code': 'flat', 'label': 'flat', 'un_ece_code': 'LS'},
      'unit_price': price,
      'supply': 'general',
      'line_no': no,
      'charge': {'code': 'FREIGHT', 'auto': auto, 'group': group},
    }, context: 'test'));

void main() {
  test('a charge line keeps its key through a load, every copy and a save', () {
    final line = _line('c1', '10').withLineNo('0030').withPrice(null).copyWith(unitPrice: '12');
    expect(line.charge, const DocumentCharge(code: 'FREIGHT', auto: true, group: _group));
    expect(line.toDatedWire()['charge'], {'code': 'FREIGHT', 'auto': true, 'group': _group});
    expect(line.toWire()['charge'], {'code': 'FREIGHT', 'auto': true, 'group': _group});
  });

  test('the headers read the declined codes and name them only once they were said', () {
    expect(const QuoteHeader().toWire(), isNot(contains('charges_declined')));
    final quote = QuoteHeader.fromJson(const {'charges_declined': ['FREIGHT']});
    expect(quote.toWire()['charges_declined'], ['FREIGHT']);
    final order = const CustomerOrderHeader().withChargesDeclined(const ['FREIGHT']);
    expect(order.chargesDeclined, ['FREIGHT']);
    expect(order.toWire()['charges_declined'], ['FREIGHT']);
  });

  group('the charges of a draft', () {
    test('one split over two rates is one row and is sent as its two lines', () {
      final charges = DocumentCharges()..on = true;
      expect(charges.take([_line('c1', '6'), _line('c2', '4')]), isEmpty);
      expect(charges.rows, hasLength(1));
      expect(charges.rows.single.totalMinorIn('EUR'), 1000);
      expect(charges.toLines('en', const {}).map((l) => l.unitPrice), ['6', '4']);
    });

    test('a typed amount goes whole to the first part and the server shares it', () {
      final charges = DocumentCharges()
        ..on = true
        ..take([_line('c1', '6', auto: false), _line('c2', '4', auto: false)]);
      charges.rows.single.amount.text = '20';
      final sent = charges.toLines('en', const {});
      expect(sent.map((l) => l.unitPrice), ['20', '0']);
      expect(sent.map((l) => l.lineId), ['c1', 'c2']);
    });

    test('a removed automatic charge is declined, and asking for it again takes it back', () {
      final charges = DocumentCharges()
        ..on = true
        ..take([_line('c1', '10')]);
      charges.remove(charges.rows.single);
      expect(charges.rows, isEmpty);
      expect(charges.declined, ['FREIGHT']);
      charges.askAgain('FREIGHT');
      expect(charges.declined, isEmpty);
      expect(charges.asked, {'FREIGHT'});
    });

    test('a charge gives its number up when a line took it', () {
      final charges = DocumentCharges()
        ..on = true
        ..take([_line('c1', '10', no: '0030')]);
      expect(charges.toLines('en', const {30}).single.lineNo, isNull);
      expect(charges.toLines('en', const {10}).single.lineNo, '0030');
    });

    test('while the feature is off no charge is sent', () {
      final charges = DocumentCharges()..take([_line('c1', '10')]);
      expect(charges.toLines('en', const {}), isEmpty);
    });
  });
}

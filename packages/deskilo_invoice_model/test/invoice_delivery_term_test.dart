// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The delivery term an invoice keeps: read from its frozen parties as it was entered, and empty where they name none.
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:test/test.dart';

/// The delivery term of an invoice whose row holds [parties].
String _termOf(Object? parties) => Invoice.fromRow({
  'id': 'i',
  'workspace_id': 'w',
  'member_id': 'm',
  'number': '1',
  'issued_at': '2026-12-21T10:00:00Z',
  'title': 'Beans',
  'total_cents': 5000,
  'currency': 'EUR',
  'signature': 'f',
  'parties': parties,
}, clock: (at) => at).deliveryTerm;

void main() {
  test('an invoice reads the term its parties keep, exactly as entered', () {
    expect(_termOf({'delivery_term': {'code': 'DAP', 'place': 'Lyon (Gerland)'}}), 'DAP Lyon (Gerland)');
    expect(_termOf({'delivery_term': {'code': 'DAP'}}), '');
    expect(_termOf(const <String, Object?>{}), '');
    expect(_termOf(null), '');
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A table that holds a person's name with an e-mail address or a telephone
// number stands in a list with the reason why it uses no record that exists.
// A new one without a reason is red.
import 'package:flutter_test/flutter_test.dart';

import 'export_schema.dart';

/// The tables that hold a person's name together with an e-mail address or a
/// telephone number, each with the reason why it does not point to a record
/// that exists. The rule: `docs/domain/contracts/people.md`.
const Map<String, String> _reasons = {
  'billing_parties': 'what a customer is invoiced as: it stands beside the member record it belongs to and has its id, so it is that record',
  'customer_addresses': 'where a customer\'s goods go: the name and the number at the door belong to the address, which often is no person here',
  'customer_contacts': 'a person of another company, without a relationship of their own to the business: said as the contact of that customer',
  'profiles': 'the person\'s own account, which they alone write and take from business to business; the member record points to it',
  'purchase_order_mail_settings': 'the sender the business puts on its own orders: a desk or a department, not a person who is kept',
  'supplier_contacts': 'a person of another company, without a relationship of their own to the business: said as the contact of that supplier',
};

/// A column that holds how a person is called.
final _name = RegExp(r'^(name|recipient|addressee|contact)$|_name$');

/// A column that holds an address or a number a person is reached at.
final _reachedAt = RegExp(r'(^|_)(e?mail|phone|telephone|mobile|whatsapp)$');

/// The tables of [columns] (a table, its columns) that hold a person's name
/// with an e-mail address or a telephone number and have no reason in
/// [reasons].
List<String> undecidedPersonTables(
  Map<String, Iterable<String>> columns,
  Map<String, String> reasons,
) =>
    [
      for (final MapEntry(key: table, value: names) in columns.entries)
        if (names.any(_name.hasMatch) &&
            names.any(_reachedAt.hasMatch) &&
            (reasons[table] ?? '').trim().isEmpty)
          table,
    ]..sort();

void main() {
  final columns = {
    for (final MapEntry(:key, :value) in replaySchema().entries)
      key: value.columns,
  };

  test('a table that holds a person says why it uses no record that exists', () {
    expect(columns, isNotEmpty, reason: 'the migrations were not read');
    expect(
      undecidedPersonTables(columns, _reasons),
      isEmpty,
      reason: 'these tables hold a name with an e-mail address or a telephone '
          'number. Point to the record of the person instead (a member, a '
          'customer, a supplier, a contact), or write the reason into '
          '_reasons. The rule: docs/domain/contracts/people.md',
    );
  });

  test('a new table without a reason is found, one with a reason is not', () {
    const made = {
      'visitors': ['id', 'first_name', 'email'],
      'callers': ['id', 'name', 'phone'],
      'rooms': ['id', 'name', 'color'],
      'bounces': ['id', 'email'],
    };
    expect(undecidedPersonTables(made, const {}), ['callers', 'visitors']);
    expect(undecidedPersonTables(made, const {'callers': 'a reason'}), ['visitors']);
    expect(undecidedPersonTables(made, const {'callers': ' '}), ['callers', 'visitors']);
  });

  test('every reason names a table that still holds a person', () {
    expect(
      _reasons.keys.toSet().difference(undecidedPersonTables(columns, const {}).toSet()),
      isEmpty,
      reason: 'the reason is of a table that is gone or holds no person any more',
    );
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Whom a document can be made out to: who is offered, in which part of the list, and under which name.
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/document_customers.dart';
import 'package:flutter_test/flutter_test.dart';

BillingParty _party(String id, String company, {bool archived = false, bool oneTime = false, String status = BillingParty.customerOnly}) =>
    BillingParty(
      subjectId: id,
      revision: 1,
      status: status,
      archived: archived,
      oneTime: oneTime,
      draft: BillingPartyDraft(company: company, city: 'Lyon'),
    );

DocumentCustomers _of({String? chosen}) => DocumentCustomers.of(
  parties: [
    _party('c1', 'Zinc'),
    _party('c2', 'Atelier'),
    _party('c3', ''),
    _party('c4', 'Old', archived: true),
    _party('c5', 'Once', oneTime: true),
    _party('m1', 'Ada SARL', status: 'active'),
  ],
  names: const {'m1': 'Ada', 'm2': 'Bruno', 'm3': 'Kiosk', 'c4': 'Old'},
  notBillable: const {'m3'},
  chosen: chosen,
  shownOf: (p) => (name: p.displayName, town: p.draft.city),
);

void main() {
  test('customers by name with the nameless one last; members apart; nobody archived, one-time or not billable', () {
    final people = _of();
    expect([for (final c in people.customers) c.name], ['Atelier', 'Zinc', '']);
    expect([for (final m in people.members) m.name], ['Ada', 'Bruno'], reason: 'a member keeps the name it goes by');
    expect(people.chosen, isNull);
  });

  test('an archived customer already chosen stays named', () {
    final people = _of(chosen: 'c4');
    expect(people.chosen!.name, 'Old');
    expect(people.chosenParty!.archived, isTrue);
    expect(people.customers.map((c) => c.id), isNot(contains('c4')));
  });

  test('somebody chosen whom no list knows has no name, and is there', () {
    expect(_of(chosen: 'gone').chosen!.name, isEmpty);
  });
}

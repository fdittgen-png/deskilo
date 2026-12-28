// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4164 A2 -- the reference organisation's billing customers: a business with a
// VAT number, a person who buys for themselves, and a business abroad, so the
// customer list reads like a freelancer's. They are synthetic and belong to the
// Demo's seller space alone.
import '../data/demo_customers_domain.dart';
import '../data/fake_billing_customers.dart';
import 'demo_two_records_seed.dart';

/// The country of the organisation and of the customers near it.
const _country = 'FR';

/// The customer that is Bruno's business Kessler Conseil: linked to it, and it rents places here.
const demoKesslerCustomerId = 'demo-customer-kessler';

const _customers = <BillingParty>[
  BillingParty(
    subjectId: 'demo-customer-lumi',
    revision: 2,
    capacity: 'business',
    draft: BillingPartyDraft(
      company: 'Atelier Lumi',
      street: '1 rue du Port',
      postalCode: '34120',
      city: 'Pezenas',
      countryCode: _country,
      vatId: 'FR12345678901',
      email: 'compta@lumi.example',
    ),
  ),
  BillingParty(
    subjectId: 'demo-customer-weiss',
    revision: 1,
    capacity: 'consumer',
    draft: BillingPartyDraft(
      courtesy: 'Dr.',
      firstName: 'Hanna',
      lastName: 'Weiss',
      street: '12 Lindenstrasse',
      postalCode: '04109',
      city: 'Leipzig',
      countryCode: 'DE',
      email: 'hanna.weiss@example.test',
    ),
  ),
  BillingParty(
    subjectId: 'demo-customer-nordlicht',
    revision: 1,
    capacity: 'business',
    draft: BillingPartyDraft(
      company: 'Nordlicht GmbH',
      street: '4 Hafenstrasse',
      postalCode: '20457',
      city: 'Hamburg',
      countryCode: 'DE',
      // the Demo's check of VAT numbers takes this one as valid
      vatId: 'DE100000017',
    ),
  ),
  BillingParty(
    subjectId: demoKesslerCustomerId,
    revision: 1,
    capacity: 'business',
    draft: BillingPartyDraft(
      company: 'Kessler Conseil',
      street: '8 rue des Remparts',
      postalCode: '34120',
      city: 'Pézenas',
      countryCode: _country,
      legalId: '81234567800019',
    ),
  ),
];

/// The company in Germany the reference organisation sells goods to without VAT.
BillingParty get demoAbroadCustomer => _customers.singleWhere((c) => c.subjectId == 'demo-customer-nordlicht');

/// The ids of the customers the reference organisation starts with.
Set<String> get demoBillingCustomerIds => {for (final c in [..._customers, ...demoTwiceRecords]) c.subjectId};

/// The customers the reference organisation resells through, sorted into a group of their own.
const _resellers = CustomerGroup(id: 'demo-customer-group-resale', code: 'RESALE', name: 'Resellers');

/// Where Atelier Lumi takes its deliveries: another street than the one it is billed at.
final _lumiWarehouse = CustomerAddress(
  id: 'demo-customer-address-lumi',
  subjectId: _customers.first.subjectId,
  draft: CustomerAddressDraft(
    label: 'Warehouse',
    recipient: 'Goods in',
    street: '8 quai des Tilleuls',
    postalCode: '34120',
    city: 'Pezenas',
    countryCode: _customers.first.draft.countryCode,
    defaultForDelivery: true,
  ),
);

/// The reference organisation's customers, one of them in a group and with a second address.
FakeBillingCustomerRepository seedDemoBillingCustomers(String workspaceId) {
  final repo = FakeBillingCustomerRepository();
  // the pair to join stands last: whoever takes the first customers of the list finds the ones there were
  for (final customer in [..._customers, ...demoTwiceRecords]) {
    repo.seed(workspaceId, customer);
  }
  repo.groups.seed(workspaceId, _resellers, members: const ['demo-customer-lumi']);
  repo.addresses.seed(workspaceId, _lumiWarehouse);
  // it buys from a second country too, with the number that one gave it
  repo.vatNumbers.seed(workspaceId, demoAbroadCustomer.subjectId, country: 'PL', vatId: 'PL1000000064');
  return repo;
}

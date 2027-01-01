// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4365 -- the Épicerie du Marché: the Demo's shop. A small grocery in Pézenas (France, euros), owned by Bruno,
// of the kind `shop`, with no places to book: the features of a new space with the kind's reviewed profile
// applied on top, as the kind sheet applies it, and the expiry report, which its owner switched on for the milk and the
// fruit. Its goods ledger mirrors the reference business's (the
// same four items, the same places and movements), kept in the Demo's own memory under this business.
import '../data/business_kind_repository.dart';
import '../data/demo_customers_domain.dart';
import '../data/demo_workspace_domain.dart' show WorkspaceFeature;
import '../data/fake_billing_customers.dart';
import '../data/workspace_repository.dart';
import '../demo_persona.dart';
import '../demo_space_ids.dart';
import 'demo_business_shell.dart';

/// The country of the shop and of its customers.
const _country = 'FR';

/// The business as its owner set it up: French, in euros, registered for VAT.
DemoBusinessRow demoShopSpace() => demoBusinessRow((
  id: demoShopSpaceId,
  name: 'Épicerie du Marché',
  country: _country,
  currency: 'EUR',
  timezone: 'Europe/Paris',
  invite: 'MARCHE2026',
  address: (street: '3 place du Marché', postalCode: '34120', city: 'Pézenas'),
  branding: const {
    'seed_color': '#16A34A',
    'pattern': 'dots',
    'symbol_text': 'EM',
    'symbol_color': '#16A34A',
  },
  registered: (vatRegime: 'vat_registered', legalId: '81234567800027'),
), {...demoKindProfile('shop'), WorkspaceFeature.stockExpiryReport.dbKey: true});

/// Bruno owns the business; a regular customer and a business it sells to, both with no account, are its other members.
void seedShopPeople(FakeWorkspaceRepository space) => seedDemoBusinessPeople(
  space,
  demoShopSpaceId,
  DemoPersona.member.person,
  const [('marche-customer-faure', 'Marie Faure'), (demoMarketAtelierId, 'Atelier du Marché')],
);

/// The shop's customer that is the Demo's reference business.
const demoMarketAtelierId = 'marche-customer-atelier';

/// The shop's one customer who is a business: the reference business buys its groceries there.
FakeBillingCustomerRepository seedShopBillingCustomers() => FakeBillingCustomerRepository()
  ..seed(
    demoShopSpaceId,
    const BillingParty(
      subjectId: demoMarketAtelierId,
      revision: 1,
      capacity: 'business',
      draft: BillingPartyDraft(
        company: 'Atelier du Marché',
        street: '4 place du Marché',
        postalCode: '34120',
        city: 'Pézenas',
        countryCode: _country,
        legalId: '81234567800017',
      ),
    ),
  );

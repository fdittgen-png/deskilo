// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's people in two roles at the studio: its member Bruno Kessler (member-2) sells it its mats, and its
// billing customer Atelier Lumi, which rents its rooms, repairs its lamps. Each supplier is linked to who it also is.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

import '../data/supplier_repository.dart';
import 'demo_session_facts.dart' show demoReferenceTomSupplier;

/// The id of the supplier the Demo's member Bruno Kessler also is.
const demoMemberSupplierId = 'demo-supplier-mats';

/// The supplier the Demo's member Bruno Kessler also is.
const _demoMemberSupplier = Supplier(
  id: demoMemberSupplierId,
  number: '8',
  name: 'Bruno Kessler',
  contact: 'Bruno Kessler',
  city: 'Pézenas',
);

/// The supplier the Demo's billing customer Atelier Lumi also is; one bill of it is owed (demo_purchase_bills_seed).
const demoCustomerSupplier = Supplier(
  id: 'demo-supplier-lumi',
  number: '9',
  name: 'Atelier Lumi',
  street: '1 rue du Port',
  postalCode: '34120',
  city: 'Pézenas',
);

/// The Demo's suppliers: [others], the member and the billing customer who also supply, and their links.
FakeSupplierRepository demoSuppliersWithParties(List<Supplier> others) => FakeSupplierRepository()
  ..suppliers.addAll([...others, demoReferenceTomSupplier, _demoMemberSupplier, demoCustomerSupplier])
  ..partyMembers.addAll({_demoMemberSupplier.id: 'member-2', demoCustomerSupplier.id: 'demo-customer-lumi'});

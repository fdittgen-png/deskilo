// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the Demo's member who also supplies the studio: Bruno Kessler (member-2) sells it its mats, the supplier
// and the member linked as the same person.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

import '../data/supplier_repository.dart';

/// The supplier the Demo's member Bruno Kessler also is.
const _demoMemberSupplier = Supplier(
  id: 'demo-supplier-mats',
  number: '8',
  name: 'Bruno Kessler',
  contact: 'Bruno Kessler',
  city: 'Pézenas',
);

/// The Demo's suppliers: [others], the member who also supplies, and that member's link.
FakeSupplierRepository demoSuppliersWithParties(List<Supplier> others) => FakeSupplierRepository()
  ..suppliers.addAll([...others, _demoMemberSupplier])
  ..partyMembers.addAll({_demoMemberSupplier.id: 'member-2'});

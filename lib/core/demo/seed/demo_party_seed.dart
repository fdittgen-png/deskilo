// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4690 -- the Demo's member who also supplies the studio: Bruno Kessler (member-2) sells it its mats, the supplier
// and the member linked as the same person.
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';

/// The supplier the Demo's member Bruno Kessler also is.
const demoMemberSupplier = Supplier(
  id: 'demo-supplier-mats',
  number: '8',
  name: 'Bruno Kessler',
  contact: 'Bruno Kessler',
  city: 'Pézenas',
  countryCode: 'FR',
);

/// The Demo's suppliers that are members of the business, as one person: supplier id to member id.
const demoSupplierPartyMembers = {'demo-supplier-mats': 'member-2'};

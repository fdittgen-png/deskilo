// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4352 -- how Studio Brighton's practitioners work for it: Dalia is an employee (the member she is), Emil an
// independent contractor (the supplier his own studio is). Their practitioners are in demo_session_seed.dart.
part of 'demo_session_seed.dart';

/// #4352 -- the member Dalia is in Studio Brighton, whom her engagement as an employee names.
const demoStudioDaliaMemberId = 'brighton-teacher-dalia';

/// #4352 -- the supplier Emil's own studio is, whom his engagement as an independent contractor names.
const demoStudioEmilSupplier = Supplier(
  id: 'demo-studio-supplier-emil',
  number: '1',
  name: 'Emil Brandt Pilates',
  contact: 'Emil Brandt',
  city: 'Hove',
);

/// #4352 -- how Studio Brighton's practitioners work for it: Dalia an employee since January, Emil an independent contractor
/// since March. Nothing here bills or pays anyone.
final demoPractitionerEngagements = <String, List<PractitionerEngagement>>{
  demoStudioSpaceId: [
    PractitionerEngagement(
      id: 'demo-studio-engagement-dalia',
      practitionerId: 'demo-studio-dalia',
      kind: EngagementKind.employee,
      validFrom: DateTime(2026),
      memberId: demoStudioDaliaMemberId,
      employed: true,
    ),
    PractitionerEngagement(
      id: 'demo-studio-engagement-emil',
      practitionerId: 'demo-studio-emil',
      kind: EngagementKind.contractor,
      validFrom: DateTime(2026, 3),
      supplierId: demoStudioEmilSupplier.id,
      supplierName: demoStudioEmilSupplier.name,
    ),
  ],
};

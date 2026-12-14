// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4352 -- how Studio Brighton's practitioners work for it in the Demo: Dalia is an employee, linked to the member she is
// in the studio; Emil an independent contractor, linked to the supplier his own studio is, which the studio's purchases
// hold. Ada, the owner, reads both links through the Demo's reader.
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/features/sessions/data/in_memory_practitioner_engagements.dart';
import 'package:deskilo/features/sessions/domain/practitioner_engagements.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final reader = InMemoryPractitionerEngagements(
    engagements: demoPractitionerEngagements,
  );

  test(
    'Dalia is an employee, linked to the member she is in the studio',
    () async {
      final dalia = (await reader.engagements(
        demoStudioSpaceId,
        'demo-studio-dalia',
      )).single;
      expect(
        (dalia.kind, dalia.memberId, dalia.employed),
        (EngagementKind.employee, demoStudioDaliaMemberId, true),
      );
      final fixture = DemoFixture.build();
      final members = fixture.space(DemoSpaceKey.studio).workspaces.otherMembers;
      expect(
        members.where((m) => m.id == demoStudioDaliaMemberId && m.workspaceId == demoStudioSpaceId),
        hasLength(1),
      );
    },
  );

  test('Emil is an independent contractor, linked to the supplier the studio buys from', () async {
    final emil = (await reader.engagements(
      demoStudioSpaceId,
      'demo-studio-emil',
    )).single;
    expect(
      (emil.kind, emil.supplierId, emil.supplierName),
      (
        EngagementKind.contractor,
        demoStudioEmilSupplier.id,
        'Emil Brandt Pilates',
      ),
    );
    expect(
      demoSessionPractitioners[demoStudioSpaceId]!.map((p) => p.id),
      contains('demo-studio-emil'),
    );
    final fixture = DemoFixture.build();
    final suppliers = await fixture.stores
        .at(DemoSpaceKey.studio)
        .buying
        .suppliers
        .fetchSuppliers(demoStudioSpaceId);
    expect(suppliers.map((s) => s.id), contains(demoStudioEmilSupplier.id));
  });
}

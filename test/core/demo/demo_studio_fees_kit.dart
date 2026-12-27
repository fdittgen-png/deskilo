// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Studio Brighton as the tests of its fees use it: its fees as one member reads them, what it owes, and an invoice of a
// teacher somebody captured.
import 'package:deskilo/core/demo/data/demo_session_fees.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/money/purchase_bill_form_kit.dart';

/// What somebody at the desk holds who works with the fees, without the right to approve expenses.
const feeDesk = {WorkspacePermission.managePurchases, WorkspacePermission.viewFinances};

/// The fees of the studio of [fixture] as the member [memberId] reads them, holding [held].
Future<SessionFeePort> studioFeesAs(DemoFixture fixture, String memberId, Set<WorkspacePermission> held) async {
  final studio = fixture.space(DemoSpaceKey.studio);
  final buying = fixture.stores.at(DemoSpaceKey.studio).buying;
  final member = [studio.workspaces.myMember, ...studio.workspaces.otherMembers].firstWhere((m) => m.id == memberId);
  final container = ProviderContainer(
    overrides: [
      demoSessionFeesOverride((_) => studio.money),
      currentWorkspaceProvider.overrideWith((_) async => studio.workspaces.workspaces.firstWhere((w) => w.id == demoStudioSpaceId)),
      myMemberProvider.overrideWith((_) async => member),
      myPermissionsProvider.overrideWithValue(held),
      feeMakesBillProvider.overrideWith((_, _) async => true),
      purchaseRepositoryProvider.overrideWithValue(buying.purchases),
      supplierRepositoryProvider.overrideWithValue(buying.suppliers),
      practitionerEngagementReaderProvider.overrideWithValue(
        InMemoryPractitionerEngagements(engagements: demoPractitionerEngagements),
      ),
    ],
  );
  addTearDown(container.dispose);
  await container.read(currentWorkspaceProvider.future);
  await container.read(myMemberProvider.future);
  return container.read(sessionFeePortProvider);
}

/// What the studio of [fixture] still owes, bill by bill.
Future<Map<String, int>> studioOwes(DemoFixture fixture) async => {
  for (final p in await fixture.stores.at(DemoSpaceKey.studio).buying.purchases.fetchPayables(demoStudioSpaceId))
    p.purchase.id: p.obligation.remainingCents,
};

/// An invoice of [supplierId] over [cents], captured and not sent for approval yet; answers its id.
Future<String> studioInvoice(DemoFixture fixture, String supplierId, String number, int cents) async {
  final purchases = fixture.stores.at(DemoSpaceKey.studio).buying.purchases;
  final id = await purchases.saveDraft(
    demoStudioSpaceId,
    'invoice-$number',
    oneLineBill(
      grossCents: cents,
      supplierId: supplierId,
      reference: number,
      description: 'Lessons',
      originalDate: demoSeedNow,
      recognitionKind: 'operating',
      currency: 'GBP',
    ),
  );
  return id;
}

/// The Demo with the studio open, as its owner.
DemoFixture feeStudio() => DemoFixture.build()
  ..revealStudio()
  ..becomePersona(DemoPersona.owner);

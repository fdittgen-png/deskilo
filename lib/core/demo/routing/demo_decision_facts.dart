// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the Demo's rule on one's own decisions reads of the open business: who can decide, by their roles and the
// business's own, and the amounts its settings hold; and the entry a decision taken alone leaves in the activity log.
import 'package:flutter_riverpod/flutter_riverpod.dart' show Ref;

import '../../time/clock.dart';
import '../data/event_repository.dart';
import '../data/purchase_repository.dart';
import '../data/workspace_repository.dart';
import '../data/workspace_roles_repository.dart';
import 'demo_routing_features.dart';

/// The people of [workspaceId] who have a login, with the rights they hold now, and its two amounts. A scope without the
/// Demo's own stores knows nobody.
Future<DemoDecisionFacts> demoDecisionFacts(Ref ref, String workspaceId) async {
  // everything is taken before the first wait: the provider may be built again meanwhile
  final stores = (ref.read(workspaceRepositoryProvider), ref.read(workspaceRolesRepositoryProvider));
  final source = ref.read(settingsSourceProvider);
  final features = ref.read(enabledFeaturesProvider.future)..ignore();
  final now = switch (ref.read(eventRepositoryProvider)) {
    final FakeEventRepository events => events.now(),
    _ => ref.read(clockProvider).now(),
  };
  final workspace = await ref.read(currentWorkspaceProvider.future);
  final settings = await source.load(workspaceId);
  int units(String key) => (settings.effective[key] as num?)?.toInt() ?? 0;
  return (
    people: switch (stores) {
      (final FakeWorkspaceRepository spaces, final FakeWorkspaceRoles roles) => spaces.deciders(
        workspace,
        roles.grantedTo,
      ),
      _ => const <DemoDecider>[],
    },
    limitUnits: units('purchase.single_approval_below_units'),
    checkerUnits: units('purchase.payment_checker_from_units'),
    settingsOn: (await features).any((f) => f.name == 'configurableSettings'),
    testSide: switch (stores.$1) {
      final FakeWorkspaceRepository spaces => spaces.testSideIds.contains(workspaceId),
      _ => false,
    },
    practises: switch (stores.$1) {
      final FakeWorkspaceRepository spaces => spaces.myMember.isOwner && spaces.practisesAlone(workspaceId),
      _ => false,
    },
    now: now,
  );
}

/// Leaves the entry of a decision [actorId] took alone in the open business's activity log, as the server does.
void demoRecordSoleDecision(Ref ref, String actorId, DemoSoleRecord record) {
  if (ref.read(eventRepositoryProvider) case final FakeEventRepository log) {
    log.recordSoleDecision(actorId, {
      'what': record.what.wire,
      'amount_cents': record.amountCents,
      'currency': record.currency,
      'purchase_id': record.purchaseId,
      'reference': record.reference,
    });
  }
}

/// Leaves in the activity log of the open business that a credit note [actorId] applied ended the hold on its bill, with
/// the bill and the note [payload] names.
void demoRecordHoldEnded(Ref ref, String actorId, Map<String, Object?> payload) {
  if (ref.read(eventRepositoryProvider) case final FakeEventRepository log) {
    log.recordPurchaseHoldEnded(actorId, payload);
  }
}

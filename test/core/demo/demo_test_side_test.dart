// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The test side of the Demo's business answers as the server does: its owner takes a supplier bill from draft to paid
// and decides their own request alone, the history says that it was the test side, and the live side beside it, or a
// live business that is switched to test, goes on asking for the second person.
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/data/server_error.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/seed/demo_twin_seed.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../features/money/purchase_bill_form_kit.dart';

/// Matches a refusal of the server with [code].
Matcher _refused(String code) => throwsA(predicate((e) => serverErrorCode(e!) == code, 'refused with $code'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DemoFixture fixture;
  late ProviderContainer container;

  setUp(() {
    fixture = DemoFixture.build();
    container = ProviderContainer(overrides: demoOverrides(fixture))..listen(currentWorkspaceProvider, (_, _) {});
  });
  tearDown(() => container.dispose());

  /// Opens the business [space] as its owner.
  Future<void> enter(String space) async {
    fixture.becomePersona(DemoPersona.owner);
    await container.read(currentWorkspaceProvider.future);
    container.read(activeWorkspaceIdProvider.notifier).activate(space);
    expect((await container.read(currentWorkspaceProvider.future))?.id, space);
    container.listen(myPermissionsProvider, (_, _) {});
    await container.read(myMemberProvider.future);
  }

  /// A bill of 42.00 the owner captured in [space] and sent for approval.
  Future<String> submitted(String space, String reference) async {
    final purchases = container.read(purchaseRepositoryProvider);
    final id = await purchases.saveDraft(
      space,
      'draft-$reference',
      oneLineBill(grossCents: 4200, supplierId: 'supplier-of-$space', reference: reference, originalDate: DateTime(2026, 1, 5)),
    );
    await purchases.submitBill(space, id, (await purchases.fetchDetail(space, id)).revision, 'submit-$reference');
    return id;
  }

  Future<PurchaseDecisionState> asks(String space, String id) =>
      container.read(purchaseDecisionReadsProvider).decision(space, id);
  Future<PurchaseState> approve(String space, String id, int revision) => container
      .read(purchaseRepositoryProvider)
      .decideBill(space, id, revision, approve: true, reason: '', requestId: 'approve-$id');

  test('a mail of the test side goes to whoever sends it, one of the live side to the customer', () {
    fixture.becomePersona(DemoPersona.owner);
    final spaces = fixture.workspaces;
    final (me, own) = (fixture.activeMemberId, spaces.memberEmails[fixture.activeMemberId]);
    expect(own, isNotNull);
    expect(spaces.mailGoesTo(demoTwinSpaceId, 'customer@example.test', me), own);
    expect(spaces.mailGoesTo(demoFirstSpaceId, 'customer@example.test', me), 'customer@example.test');
  });

  test('the owner takes a supplier bill from draft to paid alone on the test side', () async {
    await enter(demoTwinSpaceId);
    final id = await submitted(demoTwinSpaceId, 'SIDE-1');
    final state = await asks(demoTwinSpaceId, id);
    expect((state.rule, state.canApprove, state.canReject), (OwnDecisionRule.testSide, true, true));
    expect(state.live.who, isNotEmpty, reason: 'it names who would decide on the live side');
    expect(state.waits, noDecisionWaits);
    expect(await approve(demoTwinSpaceId, id, state.revision), PurchaseState.approved);

    final purchases = container.read(purchaseRepositoryProvider);
    final claim = (await purchases.fetchPayables(demoTwinSpaceId)).singleWhere((r) => r.obligation.purchaseId == id).obligation;
    expect(claim.stepAllowed, isTrue);
    final paid = await purchases.recordReimbursement(
      demoTwinSpaceId,
      ReimbursementCommand(
        obligationId: claim.id,
        amountCents: claim.amountCents,
        revision: claim.revision,
        requestId: 'pay-side-1',
        paidOn: fixture.seededAt,
        creditorKind: claim.creditorKind,
      ),
    );
    expect((paid.paidCents, paid.remainingCents), (4200, 0));

    expect((await asks(demoTwinSpaceId, id)).history.map((h) => h.testSide), everyElement(isTrue));
    expect((await asks(demoTwinSpaceId, id)).history, isNotEmpty);
    final log = fixture.twin.events.events.where((e) => e.type == EventType.soleDecision);
    expect(log.map((e) => e.payload['test_side']), everyElement(isTrue));
    expect(log, isNotEmpty);
  });

  test('a live business keeps asking its second person, also after it was switched to test', () async {
    await enter('ws-1');
    final live = await submitted('ws-1', 'LIVE-1');
    final before = await asks('ws-1', live);
    expect((before.rule, before.canApprove, before.waits.who.isNotEmpty), (null, false, true));
    await expectLater(approve('ws-1', live, before.revision), _refused(DkCode.dkx11));

    await container.read(workspaceRepositoryProvider).setWorkspaceEnvironment('ws-1', WorkspaceEnvironment.development);
    container
      ..invalidate(myWorkspacesProvider)
      ..invalidate(currentWorkspaceProvider);
    expect((await container.read(currentWorkspaceProvider.future))?.isDevelopment, isTrue);
    expect((await asks('ws-1', live)).rule, isNull);
    await expectLater(approve('ws-1', live, before.revision), _refused(DkCode.dkx11));
  });

  test('the owner decides their own request on the test side, and nobody else does', () async {
    await enter(demoTwinSpaceId);
    final events = container.read(eventRepositoryProvider);
    final id = await events.requestQuotaExtension(demoTwinSpaceId, requestId: 'half-days-1', period: '2026-05', halfDays: 1);
    final waits = (await events.fetchDecisionOverview(demoTwinSpaceId)).requests[id]!;
    expect((waits.alone, waits.testSide, waits.waits.who.isNotEmpty), (true, true, true));
    await events.respond(id, accept: true);
    expect((await events.fetchEvent(id))?.status, EventStatus.confirmed);
    final entry = fixture.twin.events.events.singleWhere((e) => e.type == EventType.soleDecision);
    expect((entry.payload['event_id'], entry.payload['test_side']), (id, true));

    fixture.becomePersona(DemoPersona.member);
    final own = await events.requestQuotaExtension(demoTwinSpaceId, requestId: 'half-days-2', period: '2026-05', halfDays: 2);
    await expectLater(events.respond(own, accept: true), throwsA(anything), reason: 'a member waits for somebody else');
  });

  test('on the live side the owner\'s own request waits', () async {
    await enter('ws-1');
    final events = container.read(eventRepositoryProvider);
    final id = await events.requestQuotaExtension('ws-1', requestId: 'half-days-3', period: '2026-05', halfDays: 1);
    final waits = (await events.fetchDecisionOverview('ws-1')).requests[id]!;
    expect((waits.alone, waits.testSide), (false, false));
    await expectLater(events.respond(id, accept: true), throwsA(anything));
  });
}

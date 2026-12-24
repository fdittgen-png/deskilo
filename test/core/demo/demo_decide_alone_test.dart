// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The Demo's rule on one's own bill with its real people, roles and activity log: beside others who can approve, the
// owner's bill waits and names them; once nobody else can, the owner decides it, and the log holds that one entry; as
// soon as another person is back, the next bill waits again.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/demo_link.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../features/money/purchase_bill_form_kit.dart';
import '../../helpers/demo_journey.dart';

void main() {
  testWidgets('the owner decides their own bill only while nobody else can', (tester) async {
    tester.view.physicalSize = const Size(1280, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final journey = DemoJourney.start();
    addTearDown(journey.dispose);
    journey.root
        .read(pendingDemoLinkProvider.notifier)
        .hold(DemoLink.parse({'space': 'pezenas', 'persona': 'owner', 'to': '/money/purchases'}));
    await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
    for (var i = 0; i < 15; i++) {
      await tester.pump(const Duration(milliseconds: 150));
    }
    final app = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));

    final purchases = app.read(purchaseRepositoryProvider);
    final reads = app.read(purchaseDecisionReadsProvider);
    final spaces = app.read(workspaceRepositoryProvider);
    final me = (await app.read(myMemberProvider.future))!.id;
    final others = [
      for (final m in await spaces.fetchMembers('ws-1'))
        if (m.id != me && m.status == MemberStatus.active) m.id,
    ];
    Future<String> submitted(String reference) async {
      final id = await purchases.saveDraft(
        'ws-1',
        'draft-$reference',
        oneLineBill(
          grossCents: 4200,
          supplierId: 'demo-supplier-cleaning',
          reference: reference,
          originalDate: DateTime(2026, 7),
        ),
      );
      final draft = await purchases.fetchDetail('ws-1', id);
      await purchases.submitBill('ws-1', id, draft.revision, 'submit-$reference');
      return id;
    }

    Future<PurchaseState> approve(String id, int revision) =>
        purchases.decideBill('ws-1', id, revision, approve: true, reason: '', requestId: 'approve-$id');
    Future<List<WorkspaceEvent>> alone() async => [
      for (final e in await app.read(eventRepositoryProvider).fetchEvents('ws-1'))
        if (e.type == EventType.soleDecision) e,
    ];

    final first = await submitted('ALONE-1');
    final beside = await reads.decision('ws-1', first);
    expect((beside.rule, beside.canApprove, beside.waits.who.isNotEmpty), (null, false, true));
    await expectLater(
      approve(first, beside.revision),
      throwsA(isA<PostgrestException>().having((e) => e.code, 'code', DkCode.dkx11)),
    );
    expect(await alone(), isEmpty, reason: 'a refusal leaves no entry');

    for (final id in others) {
      await spaces.updateMemberStatus(id, MemberStatus.paused);
    }
    final now = await reads.decision('ws-1', first);
    expect((now.rule, now.canApprove, now.waits.who.length), (OwnDecisionRule.sole, true, 0));
    expect(await approve(first, now.revision), PurchaseState.approved);
    final entry = (await alone()).single;
    expect((entry.actorMemberId, entry.status), (me, EventStatus.applied));
    expect(
      (entry.payload['purchase_id'], entry.payload['amount_cents'], entry.payload['reference']),
      (first, 4200, 'ALONE-1'),
    );
    expect((await reads.decision('ws-1', first)).history, hasLength(1));

    for (final id in others) {
      await spaces.updateMemberStatus(id, MemberStatus.active);
    }
    final second = await submitted('ALONE-2');
    final again = await reads.decision('ws-1', second);
    expect((again.rule, again.canApprove), (null, false));
    expect(await alone(), hasLength(1));
  });
}

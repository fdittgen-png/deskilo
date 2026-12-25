// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Studio Brighton and its freelance teachers' fees, twice from a reset with the same totals: Emil's five massages of last month
// and the class he stood in at are one statement of 175.40 owed by one bill, Dalia's lessons get their fee and their
// statement, somebody else approves her bill, and an invoice of either is linked without anything being owed twice. Then who
// reads what: Emil his own statement alone, Ada nothing of Emil's own business, the assistant nothing at all.
import 'dart:io';

import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/demo_session_fees.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/demo/demo_spaces.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/demo/seed/demo_studio_fees.dart';
import 'package:deskilo/core/demo/seed/demo_studio_given_by.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/sessions/presentation/my_session_fees_screen.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../features/money/purchase_bill_form_kit.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/screens/demo_studio.dart';

const _desk = {WorkspacePermission.managePurchases, WorkspacePermission.viewFinances};

/// The fees of the studio of [fixture] as the member [memberId] reads them, holding [held].
Future<SessionFeePort> _feesAs(DemoFixture fixture, String memberId, Set<WorkspacePermission> held) async {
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
Future<Map<String, int>> _owed(DemoFixture fixture) async => {
  for (final p in await fixture.stores.at(DemoSpaceKey.studio).buying.purchases.fetchPayables(demoStudioSpaceId))
    p.purchase.id: p.obligation.remainingCents,
};

/// An invoice of [supplierId] over [cents], captured and not sent for approval yet; answers its id.
Future<String> _invoice(DemoFixture fixture, String supplierId, String number, int cents) async {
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

/// What Emil is owed for last month. Five massages at 25.00: 125.00. The Pilates Mat of Tuesday 7 April had seven people, each
/// with a class of a pass of ten at 120.00: 7 x 12.00 = 84.00, of which 60 % is 50.40. Together 175.40.
const _emilsMat = 5040, _emilsMonth = 5 * 2500 + _emilsMat;

/// How the class he stood in at stands on a statement.
const _matLine = '60% of £84.00, VAT included';

DemoFixture _studio() => DemoFixture.build()
  ..revealStudio()
  ..becomePersona(DemoPersona.owner);

void main() {
  final month = demoStudioFeeMonth(demoSeedNow);

  test('twice from a reset: 175.40 for Emil, 80.00 for Dalia that become 85.00, and never one of them twice', () async {
    for (var run = 1; run <= 2; run++) {
      final fixture = _studio();
      final fees = await _feesAs(fixture, fixture.activeMemberId, _desk);
      final purchases = fixture.stores.at(DemoSpaceKey.studio).buying.purchases;

      // what the Demo starts with: five massages, one called off too late, the class he stood in at, one bill
      final emil = (await fees.statements(demoStudioSpaceId, day: month)).of(demoStudioEmilSupplier.id)!;
      expect(emil.confirmed, isTrue, reason: 'run $run');
      expect([for (final l in emil.lines) l.feeMinor], [2500, 2500, _emilsMat, 2500, 2500, 2500, 0]);
      final mat = emil.lines[2];
      expect((mat.day, mat.worthMinor, mat.sharePoints, mat.worthMissing.length), (DateTime(2026, 4, 7), 8400, 6000, 0));
      expect((mat.booked, mat.attended, mat.noShows, mat.lateCancelled), (7, 7, 0, 0));
      expect((emil.lines.last.calledOff, emil.lines.last.lateCancelled), (true, 1));
      expect((emil.totalMinor, emil.currency), (17540, 'GBP'));
      expect(FeeStanding.of(emil), FeeStanding.approved);
      expect(emil.toSettle, isEmpty);
      expect(await _owed(fixture), {demoStudioFeeBillId: _emilsMonth});

      // asked again, it answers the same statement and makes no other bill
      final again = await fees.propose(demoStudioSpaceId, supplierId: demoStudioEmilSupplier.id, day: month, requestId: 'e');
      await fees.confirm(demoStudioSpaceId, statementId: emil.id, revision: again.statement.revision, requestId: 'e-2');
      expect(await _owed(fixture), {demoStudioFeeBillId: _emilsMonth});

      // Dalia's lessons have no fee yet, and are listed rather than left out
      Future<FeeAnswer> propose(String request) =>
          fees.propose(demoStudioSpaceId, supplierId: demoStudioDaliaSupplier.id, day: month, requestId: request);
      final open = (await propose('d-1')).statement;
      expect(open.lines, isEmpty);
      expect([for (final s in open.toSettle) s.reason], [FeeSettleReason.noRule, FeeSettleReason.noRule]);
      await fees.saveRule(
        demoStudioSpaceId,
        SessionFeeRuleDraft(
          engagementId: 'demo-studio-engagement-dalia-lessons',
          basis: FeeBasis.session,
          amountMinor: 4000,
          validFrom: month,
        ),
        requestId: 'rule',
      );
      final proposed = (await propose('d-2')).statement;
      expect((proposed.id, proposed.totalMinor, proposed.toSettle.length), (open.id, 8000, 0));

      Future<FeeAnswer> confirm() =>
          fees.confirm(demoStudioSpaceId, statementId: proposed.id, revision: proposed.revision, requestId: 'confirm');
      final confirmed = (await confirm()).statement;
      expect((await confirm()).statement.document!.purchaseId, confirmed.document!.purchaseId, reason: 'a lost answer');
      expect((confirmed.generated, confirmed.document!.grossMinor), (true, 8000));
      expect(FeeStanding.of(confirmed), FeeStanding.toApprove);
      expect(await _owed(fixture), {demoStudioFeeBillId: _emilsMonth}, reason: 'nothing is owed before the approval');

      // her invoice says 85.00: a person decides about the 5.00, and the invoice takes the place of the studio's own bill
      final hers = await _invoice(fixture, demoStudioDaliaSupplier.id, 'DO-7', 8500);
      final asked = await fees.linkInvoice(demoStudioSpaceId, statementId: confirmed.id, purchaseId: hers, requestId: 'l-1');
      expect((asked.difference!.statementMinor, asked.difference!.differenceMinor), (8000, 500));
      expect((await propose('d-3')).statement.invoice, isNull, reason: 'the question links nothing');
      final linked = await fees.linkInvoice(
        demoStudioSpaceId,
        statementId: confirmed.id,
        purchaseId: hers,
        requestId: 'l-1',
        acceptDifferenceMinor: 500,
      );
      expect((linked.statement.document!.purchaseId, linked.statement.acceptedDifferenceMinor), (hers, 500));
      final all = {for (final p in await purchases.fetchPurchases(demoStudioSpaceId)) p.id: p.state};
      expect(all[confirmed.document!.purchaseId], PurchaseState.cancelled);

      // somebody else approves it, and only then it is owed
      final revision = await purchases.fetchDetail(demoStudioSpaceId, hers);
      await purchases.submitBill(demoStudioSpaceId, hers, revision.revision, 'submit');
      fixture.becomePersona(DemoPersona.member);
      final sent = await purchases.fetchDetail(demoStudioSpaceId, hers);
      await purchases.decideBill(demoStudioSpaceId, hers, sent.revision, approve: true, reason: '', requestId: 'approve');
      expect(await _owed(fixture), {demoStudioFeeBillId: _emilsMonth, hers: 8500});

      // Emil's own invoice comes after his bill was approved: it is filed beside it, and what is owed stays one bill
      final his = await _invoice(fixture, demoStudioEmilSupplier.id, 'EB-12', _emilsMonth);
      final filed = await fees.linkInvoice(demoStudioSpaceId, statementId: emil.id, purchaseId: his, requestId: 'l-2');
      expect((filed.statement.document!.purchaseId, filed.statement.invoice!.reference), (demoStudioFeeBillId, 'EB-12'));
      expect(filed.statement.openDifferenceMinor, isNull);
      expect(await _owed(fixture), {demoStudioFeeBillId: _emilsMonth, hers: 8500});
    }
  });

  test('a visitor gives Dalia\'s lessons a share of 60 %: two lessons at 40.00 earn her 24.00 each', () async {
    final fixture = _studio();
    final fees = await _feesAs(fixture, fixture.activeMemberId, _desk);
    await fees.saveRule(
      demoStudioSpaceId,
      SessionFeeRuleDraft(
        engagementId: 'demo-studio-engagement-dalia-lessons',
        basis: FeeBasis.share,
        amountMinor: 0,
        sharePoints: 6000,
        validFrom: month,
      ),
      requestId: 'share',
    );
    final hers = (await fees.propose(demoStudioSpaceId, supplierId: demoStudioDaliaSupplier.id, day: month, requestId: 's')).statement;
    // a lesson costs 40.00, paid whole by the one it is given to: 40.00 x 60 % = 24.00, twice 48.00
    expect(
      [for (final l in hers.lines) (l.worthMinor, l.sharePoints, l.feeMinor, l.worthMissing.length)],
      [(4000, 6000, 2400, 0), (4000, 6000, 2400, 0)],
    );
    expect((hers.totalMinor, hers.toSettle.length), (4800, 0));
  });

  test('Emil reads his own statement alone: no other teacher, no figure and no bill of the studio', () async {
    final fixture = _studio();
    final ada = await _feesAs(fixture, fixture.activeMemberId, _desk);
    // a confirmed statement of Dalia's stands beside his
    await ada.saveRule(
      demoStudioSpaceId,
      SessionFeeRuleDraft(
        engagementId: 'demo-studio-engagement-dalia-lessons',
        basis: FeeBasis.session,
        amountMinor: 4000,
        validFrom: month,
      ),
      requestId: 'rule',
    );
    final hers = (await ada.propose(demoStudioSpaceId, supplierId: demoStudioDaliaSupplier.id, day: month, requestId: 'p')).statement;
    await ada.confirm(demoStudioSpaceId, statementId: hers.id, revision: hers.revision, requestId: 'c');

    final emil = await _feesAs(fixture, demoStudioEmilMemberId, const {WorkspacePermission.reserveRooms});
    final own = (await emil.mine(demoStudioSpaceId)).single;
    expect((own.periodStart, own.totalMinor, own.lines.length), (month, _emilsMonth, 7));
    expect({for (final l in own.lines) l.practitionerName}, {'Emil Brandt'});
    for (final read in <Future<Object?> Function()>[
      () => emil.statements(demoStudioSpaceId, day: month),
      () => emil.rules(demoStudioSpaceId),
      () => emil.propose(demoStudioSpaceId, supplierId: demoStudioEmilSupplier.id, day: month, requestId: 'x'),
    ]) {
      await expectLater(read(), throwsA(isA<PostgrestException>()));
    }

    final dalia = await _feesAs(fixture, demoStudioDaliaMemberId, const {});
    expect((await dalia.mine(demoStudioSpaceId)).single.totalMinor, 8000);
    // who teaches nothing here has nothing to read
    expect(await ada.mine(demoStudioSpaceId), isEmpty);
  });

  testWidgets('Emil reads his month on his page, and nothing of what the studio does with it', (tester) async {
    final fixture = _studio();
    final emil = await _feesAs(fixture, demoStudioEmilMemberId, const {WorkspacePermission.reserveRooms});
    await pumpApp(
      tester,
      const MySessionFeesScreen(),
      overrides: [
        ...standardTestOverrides(workspace: fixture.space(DemoSpaceKey.studio).workspaces),
        sessionFeePortProvider.overrideWithValue(emil),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('£175.40'), findsWidgets);
    expect(find.textContaining(_matLine), findsOneWidget);
    for (final kept in ['Dalia', 'Open the bill', 'Emil Brandt Pilates', 'How it is owed']) {
      expect(find.textContaining(kept), findsNothing, reason: kept);
    }
  });

  test('Ada reads nothing of Emil\'s own business, and his business nothing of her fees', () async {
    final fixture = _studio()..revealPilates();
    final studio = await fixture.stores.at(DemoSpaceKey.studio).buying.purchases.fetchPurchases(demoStudioSpaceId);
    final own = await fixture.stores.at(DemoSpaceKey.pilates).buying.purchases.fetchPurchases(demoPilatesSpaceId);
    expect([for (final p in studio) p.id], [demoStudioFeeBillId]);
    expect([for (final p in own) p.id], isNot(contains(demoStudioFeeBillId)));
    fixture.becomePersona(DemoPersona.owner);
    expect([for (final w in fixture.workspaces.workspaces) w.id], isNot(contains(demoPilatesSpaceId)));
  });

  test('the assistant has no way to read or change a fee', () {
    final offered = File('contracts/mcp/operations.json').readAsStringSync().toLowerCase();
    expect(offered, isNot(contains('session_fee')));
    expect(offered, isNot(contains('fee_statement')));
  });

  testWidgets('Ada opens the month from the menu\'s page and reads 175.40, its bill and the class Emil stood in at', (tester) async {
    tester.view
      ..physicalSize = const Size(1440, 960)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final ada = await pumpDemoStudio(tester, await enterDemoStudio(tester));
    expect(ada.read(enabledFeaturesSyncProvider), contains(WorkspaceFeature.sessionFreelanceFees));
    ada.read(routerProvider).go(Routes.moneyFeeStatements);
    await tester.pumpAndSettle();
    // the page opens on the last full month
    expect(find.textContaining('Emil Brandt Pilates'), findsWidgets);
    expect(find.textContaining('£175.40'), findsWidgets);
    ada.read(routerProvider).go('${Routes.moneyFeeStatements}/${demoStudioEmilSupplier.id}');
    await tester.pumpAndSettle();
    expect(find.textContaining(_matLine, skipOffstage: false), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

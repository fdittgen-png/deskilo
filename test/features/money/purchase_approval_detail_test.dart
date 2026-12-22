// SPDX-License-Identifier: AGPL-3.0-or-later
// #3070: a refused decision detail offers retry and respects action flags.
import 'dart:async';

import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/features/money/domain/own_decision.dart';
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/purchase_approval_reads.dart';
import 'package:deskilo/features/money/presentation/widgets/purchases_sheet.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/money/providers/purchase_decision_provider.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';

import 'decide_alone_kit.dart';

class _Reads implements PurchaseApprovalReads, PurchaseDecisionReads {
  int calls = 0;
  int pages = 0;
  bool deny = false;
  Completer<void>? gate;
  @override
  Future<PurchaseApprovalDetail> detail(
    String workspaceId,
    String purchaseId,
  ) async {
    final pending = gate;
    if (pending != null) await pending.future;
    if (deny || calls++ == 0) throw StateError('denied');
    return const PurchaseApprovalDetail(
      detail: PurchaseDetail(
        summary: PurchaseSummary(
          id: 'own',
          kind: PurchaseKind.bill,
          state: PurchaseState.pending,
          category: '',
          reference: '',
          currency: 'EUR',
        ),
        revision: 1,
        lines: [],
        sources: [],
      ),
      canApprove: true,
      canReject: false,
    );
  }

  /// What the page may offer is read beside the document, and refused with it.
  @override
  Future<PurchaseDecisionState> decision(String workspaceId, String purchaseId) async {
    final pending = gate;
    if (pending != null) await pending.future;
    if (deny) throw StateError('denied');
    calls++;
    return const PurchaseDecisionState(revision: 1, canApprove: true);
  }

  @override
  Future<PurchaseApprovalPage> page(
    String workspaceId, {
    PurchaseApprovalCursor? after,
  }) async {
    pages++;
    return const PurchaseApprovalPage(rows: [], count: 0, version: 'v');
  }
}

class _CountingPurchases extends FakePurchaseRepository {
  int decisions = 0;
  bool refuse = false;
  @override
  Future<PurchaseState> decideBill(
    String workspaceId,
    String purchaseId,
    int revision, {
    required bool approve,
    required String reason,
    required String requestId,
  }) async {
    decisions++;
    if (refuse) throw StateError('server refused');
    return PurchaseState.approved;
  }
}

final _canApprove = StateProvider<bool>((ref) => true);
final _purchasesEnabled = StateProvider<bool>((ref) => true);

void main() {
  testWidgets('detail error can retry and own bill cannot be rejected', (
    tester,
  ) async {
    final reads = _Reads();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          purchaseApprovalAccessProvider.overrideWith((ref, id) => true),
          purchaseApprovalReadsProvider.overrideWithValue(reads),
        purchaseDecisionReadsProvider.overrideWithValue(reads),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPurchaseForDecision(context, 'ws', 'own'),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    // Wait for the modal's actual transition before tapping its controls.
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    expect(find.byKey(const ValueKey('approval-detail-retry')), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-approve')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('approval-detail-retry')));
    await tester.pump(); // the document
    await tester.pump(); // what can be done with it
    await tester.pump();
    expect(find.byKey(const ValueKey('purchase-approve')), findsOneWidget);
    expect(find.byKey(const ValueKey('purchase-reject')), findsNothing);
  });
  testWidgets('revoked permission hides previously loaded actions', (
    tester,
  ) async {
    final reads = _Reads()..calls = 1;
    final container = ProviderContainer(
      overrides: [
        purchaseApprovalAccessProvider.overrideWith(
          (ref, id) => ref.watch(_canApprove),
        ),
        purchaseApprovalReadsProvider.overrideWithValue(reads),
        purchaseDecisionReadsProvider.overrideWithValue(reads),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPurchaseForDecision(context, 'ws', 'own'),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    // Wait for the modal's actual transition before tapping its controls.
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    expect(find.byKey(const ValueKey('purchase-approve')), findsOneWidget);
    container.read(_canApprove.notifier).state = false;
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('purchase-approve')), findsNothing);
    expect(find.byKey(const ValueKey('approval-detail-retry')), findsOneWidget);
  });

  testWidgets('a refreshed queue refetches detail and hides a revoked item', (
    tester,
  ) async {
    final reads = _Reads()..calls = 1;
    final container = ProviderContainer(
      overrides: [
        purchaseApprovalAccessProvider.overrideWith((ref, id) => true),
        purchaseApprovalReadsProvider.overrideWithValue(reads),
        purchaseDecisionReadsProvider.overrideWithValue(reads),
      ],
    );
    addTearDown(container.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPurchaseForDecision(context, 'ws', 'own'),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    // Wait for the modal's actual transition before tapping its controls.
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    expect(find.byKey(const ValueKey('purchase-approve')), findsOneWidget);
    reads.deny = true;
    container.invalidate(
      purchaseApprovalPageProvider((workspaceId: 'ws', after: null)),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('purchase-approve')), findsNothing);
    expect(find.byKey(const ValueKey('approval-detail-retry')), findsOneWidget);
  });
  testWidgets('a revoked detail is rechecked before a decision write', (
    tester,
  ) async {
    final reads = _Reads()..calls = 1;
    final purchases = _CountingPurchases();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          purchaseApprovalAccessProvider.overrideWith((ref, id) => true),
          purchaseApprovalReadsProvider.overrideWithValue(reads),
        purchaseDecisionReadsProvider.overrideWithValue(reads),
          purchaseRepositoryProvider.overrideWithValue(purchases),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPurchaseForDecision(context, 'ws', 'own'),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    // Wait for the modal's actual transition before tapping its controls.
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    expect(find.byKey(const ValueKey('purchase-approve')), findsOneWidget);
    reads.deny = true;
    await tester.tap(find.byKey(const ValueKey('purchase-approve')));
    await tester.pump();
    await tester.pump();
    expect(purchases.decisions, 0);
    expect(find.byKey(const ValueKey('purchase-approve')), findsNothing);
    expect(find.byKey(const ValueKey('approval-detail-retry')), findsOneWidget);
  });
  testWidgets('switching purchases off hides actions in an open sheet', (
    tester,
  ) async {
    final reads = _Reads()..calls = 1;
    final purchases = _CountingPurchases();
    final container = ProviderContainer(
      overrides: [
        currentWorkspaceProvider.overrideWith(
          (ref) async => const Workspace(
            id: 'ws',
            name: 'Space',
            countryCode: 'FR',
            currencyCode: 'EUR',
            timezone: 'UTC',
            inviteCode: '',
          ),
        ),
        myMemberProvider.overrideWith(
          (ref) async => const Member(
            id: 'm',
            workspaceId: 'ws',
            userId: 'u',
            isAdmin: false,
            isOwner: false,
            status: MemberStatus.active,
          ),
        ),
        myPermissionsProvider.overrideWith(
          (ref) => {WorkspacePermission.approveExpenses},
        ),
        enabledFeaturesSyncProvider.overrideWith(
          (ref) =>
              ref.watch(_purchasesEnabled) ? {WorkspaceFeature.purchases} : {},
        ),
        purchaseApprovalReadsProvider.overrideWithValue(reads),
        purchaseDecisionReadsProvider.overrideWithValue(reads),
        purchaseRepositoryProvider.overrideWithValue(purchases),
      ],
    );
    addTearDown(container.dispose);
    await container.read(currentWorkspaceProvider.future);
    await container.read(myMemberProvider.future);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPurchaseForDecision(context, 'ws', 'own'),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    // Wait for the modal's actual transition before tapping its controls.
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    expect(find.byKey(const ValueKey('purchase-approve')), findsOneWidget);
    reads.gate = Completer<void>();
    await tester.tap(find.byKey(const ValueKey('purchase-approve')));
    await tester.pump();
    container.read(_purchasesEnabled.notifier).state = false;
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('purchase-approve')), findsNothing);
    expect(find.byKey(const ValueKey('approval-detail-retry')), findsOneWidget);
    reads.gate!.complete();
    await tester.pump();
    await tester.pump();
    expect(purchases.decisions, 0);
  });
  testWidgets('a refused decision refreshes the page and scoped detail', (
    tester,
  ) async {
    final reads = _Reads()..calls = 1;
    final purchases = _CountingPurchases()..refuse = true;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          purchaseApprovalAccessProvider.overrideWith((ref, id) => true),
          purchaseApprovalReadsProvider.overrideWithValue(reads),
        purchaseDecisionReadsProvider.overrideWithValue(reads),
          purchaseRepositoryProvider.overrideWithValue(purchases),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showPurchaseForDecision(context, 'ws', 'own'),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    // Wait for the modal's actual transition before tapping its controls.
    await tester.pumpAndSettle(
      const Duration(milliseconds: 16),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 2),
    );
    final previousPages = reads.pages;
    final previousDetails = reads.calls;
    await tester.tap(find.byKey(const ValueKey('purchase-approve')));
    // the document, then what can be done with it, read again after the refusal
    for (var i = 0; i < 4; i++) {
      await tester.pump();
    }
    expect(purchases.decisions, 1);
    expect(reads.pages, greaterThan(previousPages));
    expect(reads.calls, greaterThan(previousDetails + 1));
    expect(find.byKey(const ValueKey('purchase-approve')), findsOneWidget);
  });

  for (final entrance in Entrance.values) {
    testWidgets('alone, the reader approves their own bill, opened from the ${entrance.name}', (tester) async {
      final business = OwnBusiness();
      await business.open(tester, entrance);
      expect(find.text('Approve (you are the only one who can)'), findsOneWidget);
      expect(rejectButton, findsOneWidget);
      expect(waitingFor, findsNothing);
      await tester.tap(approveButton);
      await tester.pumpAndSettle();
      expect(business.state, PurchaseState.approved);
      final done = await business.purchases.decision('ws', 'own');
      expect(done.history.single.what, SoleDecisionKind.billApproved.wire);
    });

    testWidgets('below the amount the business allows, opened from the ${entrance.name}', (tester) async {
      final business = OwnBusiness()..others = ['Marc'];
      await business.settings.setValue(workspaceId: 'ws', key: ownLimit.key, value: 3000);
      await business.open(tester, entrance);
      expect(find.descendant(of: approveButton, matching: find.text('Approve')), findsOneWidget);
      expect(rejectButton, findsNothing, reason: 'no amount lets anybody reject their own');
      await tester.tap(approveButton);
      await tester.pumpAndSettle();
      expect(business.state, PurchaseState.approved);
      expect((await business.purchases.decision('ws', 'own')).history, isEmpty);
    });
  }

  testWidgets('with another person the bill waits for them and offers no decision', (tester) async {
    final business = OwnBusiness()..others = ['Marc'];
    await business.open(tester, Entrance.page);
    expect(find.text('Waiting for: Marc'), findsOneWidget);
    expect(approveButton, findsNothing);
    expect(rejectButton, findsNothing);
    // and the queue, which lists what the reader can decide, does not open it for a decision
    await business.open(tester, Entrance.queue);
    expect(approveButton, findsNothing);
    expect(find.byKey(const ValueKey('approval-detail-retry')), findsOneWidget);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
// #3070: observed membership, permission, workspace and feature changes fail closed.
import 'dart:async';

import 'package:deskilo/features/money/domain/purchase_approval_reads.dart';
import 'package:deskilo/features/money/providers/purchase_approval_provider.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:flutter_test/flutter_test.dart';

final _permission = StateProvider<bool>((ref) => true);
final _feature = StateProvider<bool>((ref) => true);
final _active = StateProvider<bool>((ref) => true);

/// The reads of the approvals, noting whether anything was asked.
class _Reads implements PurchaseApprovalReads {
  int asked = 0;

  @override
  Future<PurchaseApprovalPage> page(String workspaceId, {PurchaseApprovalCursor? after}) async {
    asked++;
    return const PurchaseApprovalPage(rows: [], count: 2, version: 'v1');
  }

  @override
  Future<PurchaseApprovalDetail> detail(String workspaceId, String purchaseId) => throw UnimplementedError();
}

/// The business the tests below open.
const _space = Workspace(
  id: 'ws',
  name: 'Space',
  countryCode: 'FR',
  currencyCode: 'EUR',
  timezone: 'UTC',
  inviteCode: '',
);

void main() {
  for (final allowed in [true, false]) {
    test('while the business loads the number waits without an error, then '
        '${allowed ? 'it is read' : 'it is refused and nothing is read'}', () async {
      final opened = Completer<Workspace>();
      final reads = _Reads();
      final container = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          currentWorkspaceProvider.overrideWith((ref) => opened.future),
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
          myPermissionsProvider.overrideWithValue(
            allowed ? {WorkspacePermission.approveExpenses} : const {},
          ),
          enabledFeaturesSyncProvider.overrideWithValue(const {WorkspaceFeature.purchases}),
          purchaseApprovalReadsProvider.overrideWithValue(reads),
        ],
      );
      addTearDown(container.dispose);
      final page = purchaseApprovalPageProvider((workspaceId: 'ws', after: null));
      final seen = <AsyncValue<PurchaseApprovalPage>>[];
      container.listen(page, (_, next) => seen.add(next), fireImmediately: true);
      final detail = purchaseApprovalDetailProvider((workspaceId: 'ws', purchaseId: 'p'));
      container.listen(detail, (_, _) {}, onError: (_, _) {});
      await pumpEventQueue();
      expect(seen.where((s) => s.hasError), isEmpty);
      expect(container.read(page).isLoading, isTrue);
      expect(container.read(detail).hasError, isFalse);
      expect(reads.asked, 0);

      opened.complete(_space);
      await pumpEventQueue();
      if (allowed) {
        expect(seen.where((s) => s.hasError), isEmpty);
        expect(container.read(page).value?.count, 2);
        expect(reads.asked, 1);
      } else {
        expect(container.read(page).hasError, isTrue);
        expect(container.read(detail).hasError, isTrue);
        expect(reads.asked, 0);
      }
    });
  }

  test(
    'approval access follows actual workspace, role, feature and member state',
    () async {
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
            (ref) async => Member(
              id: 'm',
              workspaceId: 'ws',
              userId: 'u',
              isAdmin: false,
              isOwner: false,
              status: ref.watch(_active)
                  ? MemberStatus.active
                  : MemberStatus.paused,
            ),
          ),
          myPermissionsProvider.overrideWith(
            (ref) => ref.watch(_permission)
                ? {WorkspacePermission.approveExpenses}
                : {},
          ),
          enabledFeaturesSyncProvider.overrideWith(
            (ref) => ref.watch(_feature) ? {WorkspaceFeature.purchases} : {},
          ),
        ],
      );
      addTearDown(container.dispose);
      await container.read(currentWorkspaceProvider.future);
      await container.read(myMemberProvider.future);
      expect(container.read(purchaseApprovalAccessProvider('ws')), isTrue);
      expect(container.read(purchaseApprovalAccessProvider('other')), isFalse);
      container.read(_permission.notifier).state = false;
      expect(container.read(purchaseApprovalAccessProvider('ws')), isFalse);
      container.read(_permission.notifier).state = true;
      container.read(_feature.notifier).state = false;
      expect(container.read(purchaseApprovalAccessProvider('ws')), isFalse);
      container.read(_feature.notifier).state = true;
      container.read(_active.notifier).state = false;
      await container.read(myMemberProvider.future);
      expect(container.read(purchaseApprovalAccessProvider('ws')), isFalse);
    },
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3855 / #4690: on a supplier's record, the member it also is: named when linked, unlinked over the link seen,
// linked through a pick that puts the member of the supplier's name first; a link changed meanwhile is said in words.
// Without the billing customers right nothing is offered. On the member's record, the supplier they also are.
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/features/money/domain/supplier_party_link.dart';
import 'package:deskilo/features/money/presentation/widgets/supplier_party_member_card.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _supplier = Supplier(
  id: 's-mats',
  number: '8',
  name: 'Bruno Kessler',
  contact: 'Bruno Kessler',
);

Future<FakeSupplierRepository> _pump(
  WidgetTester tester, {
  bool billing = true,
  String? linkedTo,
  Widget? child,
}) async {
  final repo = FakeSupplierRepository()..suppliers.add(_supplier);
  if (linkedTo != null) repo.partyMembers[_supplier.id] = linkedTo;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        supplierRepositoryProvider.overrideWithValue(repo),
        memberNamesProvider.overrideWith(
          (ref) async => const {
            'm-ada': 'Ada Lindqvist',
            'm-bruno': 'Bruno Kessler',
          },
        ),
              ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body:
              child ??
              SupplierPartyMemberCard(workspaceId: 'ws-1', supplier: _supplier, mayLink: billing),
        ),
      ),
    ),
  );
  await tester.pump();
  await tester.pump();
  return repo;
}

Finder _key(String k) => find.byKey(ValueKey(k));

void main() {
  test('the second right a link needs is the catalogue\'s', () {
    expect(billingCustomersManagePermission, WorkspacePermission.manageBillingCustomers.wireName);
  });

  testWidgets(
    'a linked supplier names the member it is, and is unlinked over the link seen',
    (tester) async {
      final repo = await _pump(tester, linkedTo: 'm-bruno');
      expect(find.text('Also a member: Bruno Kessler'), findsOneWidget);
      expect(find.textContaining('moves no money'), findsOneWidget);
      await tester.tap(_key('supplier-party-unlink'));
      await tester.pump();
      await tester.pump();
      expect(repo.partyMembers, isEmpty);
      expect(_key('supplier-party-link'), findsOneWidget);
    },
  );

  testWidgets(
    'an unlinked supplier is linked through a pick that puts the member of its name first',
    (tester) async {
      final repo = await _pump(tester);
      await tester.tap(_key('supplier-party-link'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      final bruno = tester.getTopLeft(_key('supplier-party-pick-m-bruno')).dy;
      final ada = tester.getTopLeft(_key('supplier-party-pick-m-ada')).dy;
      expect(
        bruno,
        lessThan(ada),
        reason: 'the member of the supplier\'s name comes first',
      );
      expect(find.text('Same name as the supplier'), findsOneWidget);
      await tester.tap(_key('supplier-party-pick-m-bruno'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(repo.partyMembers[_supplier.id], 'm-bruno');
    },
  );

  testWidgets('a link changed meanwhile is said, and read again', (
    tester,
  ) async {
    final repo = await _pump(tester, linkedTo: 'm-bruno');
    repo.partyMembers[_supplier.id] =
        'm-ada'; // someone else changed it after the read
    await tester.tap(_key('supplier-party-unlink'));
    await tester.pump();
    await tester.pump();
    expect(find.textContaining('changed this link meanwhile'), findsOneWidget);
    expect(repo.partyMembers[_supplier.id], 'm-ada');
  });

  testWidgets('without both rights nothing is offered', (
    tester,
  ) async {
    await _pump(tester, billing: false);
    expect(_key('supplier-party-link'), findsNothing);
    expect(_key('supplier-party-none'), findsNothing);
  });

  testWidgets('a member\'s record shows the supplier they also are', (
    tester,
  ) async {
    await _pump(
      tester,
      linkedTo: 'm-bruno',
      child: const SupplierRoleTile(workspaceId: 'ws-1', memberId: 'm-bruno'),
    );
    expect(find.text('Also a supplier: Bruno Kessler'), findsOneWidget);
  });
}

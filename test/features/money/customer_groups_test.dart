// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The customer groups: their page, the choice in a customer's form, the chips of
// the customer list, an archived group, and nothing of them where the billing
// customers are switched off.
import 'package:deskilo/app/master_data/master_data_kinds.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/features/money/application/customer_group_commands.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/customer_group.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/screens/customer_groups_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/customer_group_sheet.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

const _ws = 'ws-1';
final _en = AppLocalizationsEn();
const _resale = CustomerGroup(id: 'g-resale', code: 'RESALE', name: 'Resellers');
const _old = CustomerGroup(id: 'g-old', code: 'OLD', name: 'Former partners', archived: true);

BillingParty _party(String id, String company, {String status = BillingParty.customerOnly}) =>
    BillingParty(subjectId: id, revision: 1, status: status, draft: BillingPartyDraft(company: company));

/// Three customers and a member with a billing identity: Lumi among the resellers, Brume in an archived group.
FakeBillingCustomerRepository _seeded() {
  final repo = FakeBillingCustomerRepository()
    ..seed(_ws, _party('c-lumi', 'Atelier Lumi'))
    ..seed(_ws, _party('c-brume', 'Brume'))
    ..seed(_ws, _party('c-nord', 'Nordlicht'))
    ..seed(_ws, _party('m-1', 'Member Studio', status: 'active'));
  repo.groups
    ..seed(_ws, _resale, members: ['c-lumi'])
    ..seed(_ws, _old, members: ['c-brume']);
  return repo;
}

Future<void> _pump(
  WidgetTester tester,
  Widget page,
  FakeBillingCustomerRepository repo, {
  Size size = const Size(1440, 1200),
  Set<WorkspacePermission>? permissions,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await pumpApp(
    tester,
    page,
    overrides: [
      ...standardTestOverrides(),
      billingCustomerRepositoryProvider.overrideWithValue(repo),
      if (permissions != null) myPermissionsProvider.overrideWithValue(permissions),
    ],
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Key key) async {
  final target = find.byKey(key).last;
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String key, String text) => tester.enterText(
  find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(EditableText)),
  text,
);

/// Opens the form of the customer [id] from its record.
Future<void> _edit(WidgetTester tester, String id) async {
  await _tap(tester, ValueKey('billing-customer-row-$id'));
  await _tap(tester, const ValueKey('billing-customer-edit'));
}

const _picker = ValueKey('billing-customer-group');

void main() {
  for (final (name, size) in [('phone', const Size(390, 844)), ('desk', const Size(1440, 900))]) {
    testWidgets('on a $name a group is added, refused with a code already taken, archived and taken back', (tester) async {
      final repo = FakeBillingCustomerRepository();
      await _pump(tester, const CustomerGroupsScreen(), repo, size: size);
      expect(find.byKey(const ValueKey('customer-groups-none')), findsOneWidget);

      await _tap(tester, const ValueKey('customer-group-add'));
      await _tap(tester, const ValueKey('customer-group-save'));
      expect(find.text(_en.customerGroupCodeInvalid(CustomerGroupLimits.code)), findsOneWidget);
      expect(find.text(_en.customerGroupNameInvalid(CustomerGroupLimits.name)), findsOneWidget);
      await _type(tester, 'customer-group-code', 'Resale');
      await _type(tester, 'customer-group-name', 'Resellers');
      await _tap(tester, const ValueKey('customer-group-save'));
      expect(find.text('Resellers'), findsOneWidget);

      await _tap(tester, const ValueKey('customer-group-add'));
      await _type(tester, 'customer-group-code', 'RESALE');
      await _type(tester, 'customer-group-name', 'Others');
      await _tap(tester, const ValueKey('customer-group-save'));
      expect(find.text(_en.customerGroupCodeTaken), findsOneWidget);
      expect(await repo.groups.groups(_ws), hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a group is archived and taken back from its card', (tester) async {
    final repo = _seeded();
    await _pump(tester, const CustomerGroupsScreen(), repo, size: const Size(390, 844));
    await _tap(tester, const ValueKey('customer-group-archive-g-resale'));
    expect((await repo.groups.groups(_ws)).firstWhere((g) => g.id == 'g-resale').archived, isTrue);
    await _tap(tester, const ValueKey('customer-group-restore-g-resale'));
    expect((await repo.groups.groups(_ws)).firstWhere((g) => g.id == 'g-resale').archived, isFalse);
  });

  testWidgets('a group is renamed in its sheet, and an old revision is refused in words', (tester) async {
    final repo = _seeded();
    await _pump(tester, const CustomerGroupsScreen(), repo);
    await _tap(tester, const ValueKey('customer-group-open-g-resale'));
    await _type(tester, 'customer-group-name', 'Shops');
    await _tap(tester, const ValueKey('customer-group-save'));
    expect(find.text('Shops'), findsOneWidget);

    final page = tester.element(find.byType(CustomerGroupsScreen));
    showCustomerGroupSheet(page, workspaceId: _ws, group: _resale).ignore();
    await tester.pumpAndSettle();
    await _tap(tester, const ValueKey('customer-group-save'));
    expect(find.text(_en.customerGroupStale), findsOneWidget);
  });

  testWidgets('whoever only reads the customers reads the groups and changes none', (tester) async {
    await _pump(tester, const CustomerGroupsScreen(), _seeded(), permissions: {WorkspacePermission.viewFinances});
    expect(find.text('Resellers'), findsOneWidget);
    expect(find.byKey(const ValueKey('customer-group-add')), findsNothing);
    await _tap(tester, const ValueKey('customer-group-open-g-resale'));
    expect(find.byKey(const ValueKey('customer-group-save')), findsNothing);
  });

  testWidgets('the form puts a customer in a group, and offers no archived one', (tester) async {
    final repo = _seeded();
    await _pump(tester, const BillingCustomersScreen(), repo);
    await _edit(tester, 'c-nord');
    await _tap(tester, _picker);
    expect(find.byKey(const ValueKey('billing-customer-group-g-old')), findsNothing);
    await _tap(tester, const ValueKey('billing-customer-group-g-resale'));
    await _tap(tester, const ValueKey('billing-customer-save'));
    expect(repo.groups.groupOf(_ws, 'c-nord')?.id, 'g-resale');
  });

  testWidgets('an archived group stays on its customer, marked, and can be left', (tester) async {
    final repo = _seeded();
    await _pump(tester, const BillingCustomersScreen(), repo);
    await _edit(tester, 'c-brume');
    expect(find.text(_en.billingCustomerGroupArchived('Former partners')), findsWidgets);
    // saved without touching the group: it stays
    await _tap(tester, const ValueKey('billing-customer-save'));
    expect(repo.groups.groupOf(_ws, 'c-brume')?.id, 'g-old');
    await _tap(tester, const ValueKey('billing-customer-edit'));
    await _tap(tester, _picker);
    await _tap(tester, const ValueKey('billing-customer-group-none'));
    await _tap(tester, const ValueKey('billing-customer-save'));
    expect(repo.groups.groupOf(_ws, 'c-brume'), isNull);
  });

  testWidgets('groups that could not be read are said in the form, the group kept, and read again on Try again', (tester) async {
    final repo = _seeded()..groups.failReads = StateError('unreached');
    await _pump(tester, const BillingCustomersScreen(), repo);
    await _edit(tester, 'c-lumi');
    // the retry of the groups: the figures on the record behind the form have a read of their own
    expect(find.byKey(const ValueKey('billing-customer-group-retry')), findsOneWidget);
    expect(find.byKey(_picker), findsNothing);
    // a save beside the failure leaves the group as it is
    await _tap(tester, const ValueKey('billing-customer-save'));
    expect(repo.groups.groupOf(_ws, 'c-lumi')?.id, 'g-resale');

    await _tap(tester, const ValueKey('billing-customer-edit'));
    repo.groups.failReads = null;
    await _tap(tester, const ValueKey('billing-customer-group-retry'));
    expect(find.byKey(const ValueKey('billing-customer-group-retry')), findsNothing);
    expect(find.byKey(_picker), findsOneWidget);
  });

  testWidgets('a group archived while the form was open is refused in words, the customer saved', (tester) async {
    final repo = _seeded();
    await _pump(tester, const BillingCustomersScreen(), repo);
    await _edit(tester, 'c-nord');
    await _tap(tester, _picker);
    await _tap(tester, const ValueKey('billing-customer-group-g-resale'));
    await repo.groups.setArchived(_ws, _resale, archived: true, requestId: 'r-1');
    await _tap(tester, const ValueKey('billing-customer-save'));
    expect(find.text(_en.billingCustomerGroupNotSaved(_en.customerGroupArchivedRefused)), findsOneWidget);
    expect(repo.groups.groupOf(_ws, 'c-nord'), isNull);
  });

  testWidgets('a member who has a billing record is put in a group too, and a business without groups has no choice', (tester) async {
    await _pump(tester, const BillingCustomersScreen(), _seeded());
    await _edit(tester, 'm-1');
    expect(find.byKey(const ValueKey('billing-customer-save')), findsOneWidget);
    expect(find.byKey(_picker), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());

    final bare = FakeBillingCustomerRepository()..seed(_ws, _party('c-1', 'Alone'));
    await _pump(tester, const BillingCustomersScreen(), bare);
    await _edit(tester, 'c-1');
    expect(find.byKey(const ValueKey('billing-customer-save')), findsOneWidget);
    expect(find.byKey(_picker), findsNothing);
  });

  testWidgets('a chip of the list keeps the customers of its group', (tester) async {
    await _pump(tester, const BillingCustomersScreen(), _seeded());
    expect(find.text('Nordlicht'), findsOneWidget);
    await tester.tap(find.textContaining('Resellers').first);
    await tester.pumpAndSettle();
    expect(find.text('Atelier Lumi'), findsOneWidget);
    expect(find.text('Nordlicht'), findsNothing);
    expect(find.text('Brume'), findsNothing);
  });

  test('with the billing customers off the page of the groups is not offered, and it follows their rights', () {
    const held = {WorkspacePermission.manageBillingCustomers};
    expect(masterDataKindsFor((_) => true, held), contains(MasterDataKind.customerGroups));
    expect(
      masterDataKindsFor((f) => f != WorkspaceFeature.billingCustomers, held),
      isNot(contains(MasterDataKind.customerGroups)),
    );
    expect(masterDataKindsFor((_) => true, const {}), isNot(contains(MasterDataKind.customerGroups)));
  });

  test('a customer answered by a server before the groups, or in none, reads as in no group', () {
    const row = {'subject_id': 'c', 'revision': 1, 'company': 'A'};
    expect(BillingParty.fromJson(row).group, isNull);
    expect(BillingParty.fromJson({...row, 'group': null}).group, isNull);
    final group = BillingParty.fromJson({
      ...row,
      'group': {'id': 'g', 'code': 'R', 'name': 'Resellers', 'archived': true, 'revision': 3},
    }).group!;
    expect((group.code, group.archived, group.revision), ('R', true, 3));
  });

  test('each refusal of the server is told by its reason', () async {
    final repo = _seeded();
    final commands = CustomerGroupCommands(repo.groups);
    expect(await commands.save(_ws, code: 'x' * 21, name: 'N'), CustomerGroupProblem.codeInvalid);
    expect(await commands.save(_ws, code: 'N', name: 'x' * 81), CustomerGroupProblem.nameInvalid);
    expect(await commands.save(_ws, code: 'resale', name: 'N'), CustomerGroupProblem.codeTaken);
    expect(await commands.save(_ws, existing: _resale, code: 'RESALE', name: 'Shops'), isNull);
    expect(await commands.save(_ws, existing: _resale, code: 'RESALE', name: 'Late'), CustomerGroupProblem.stale);
    expect(await commands.setArchived(_ws, _resale, archived: true), CustomerGroupProblem.stale);
    expect(await commands.give(_ws, 'c-nord', 'nowhere'), CustomerGroupProblem.unknown);
    expect(await commands.give(_ws, 'c-nord', 'g-old'), CustomerGroupProblem.archived);
    expect(await commands.give(_ws, 'gone', 'g-resale'), CustomerGroupProblem.failed);
    repo.mayManage = () => false;
    expect(await commands.give(_ws, 'c-nord', 'g-resale'), CustomerGroupProblem.notAllowed);
  });
}

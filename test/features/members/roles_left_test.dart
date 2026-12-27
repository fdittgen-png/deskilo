// SPDX-License-Identifier: AGPL-3.0-or-later
//
// When a role of a person ends, on the page where it always ended: the task names what stays, nothing else ends by itself,
// and what was ticked ends too, each by its own command. A failed one is named and tried again.
import 'package:deskilo/core/demo/data/demo_customer_to_member.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/members/domain/employment_overview.dart';
import 'package:deskilo/features/members/presentation/screens/member_page.dart';
import 'package:deskilo/features/members/providers/employment_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/suppliers_sheet.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/presentation/session_practitioners_screen.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart' hide SessionPractitioner;
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier, SupplierStatus;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import 'employment_kit.dart';

final _en = AppLocalizationsEn();

Finder _key(String key) => find.byKey(ValueKey(key));

/// The line of the role [name] in the list of what stays.
Finder _stays(String name) => _key('roles-left-$name');

/// Suppliers of whom none can be archived [failures] times.
class _Suppliers extends FakeSupplierRepository {
  int failures = 0;

  @override
  Future<void> setStatus(String supplierId, SupplierStatus status) async {
    if (failures-- > 0) throw const TransportFailure('offline');
    return super.setStatus(supplierId, status);
  }
}

/// Everything Anna is in the business, and the page of it that is open.
class _Bench {
  _Bench({required this.status});

  /// Active, or a customer who was never a member.
  final MemberStatus status;

  late final _member = Member(
    id: 'anna', workspaceId: 'ws-1', userId: 'user-anna', isAdmin: false, isOwner: false, status: status,
  );
  late final FakeWorkspaceRepository space = FakeWorkspaceRepository.withWorkspace(featureFlags: const {
    'billingCustomers': true, 'sessions': true, 'supplyExpenses': true, 'purchases': true, 'employees': true,
    'managedProfiles': true,
  })
    ..myMember = _member.copyWith(id: 'me', userId: 'user-1', status: MemberStatus.active, isOwner: true, isAdmin: true)
    ..memberNames = {'me': 'Flo', 'anna': 'Anna Berg'};
  final teachers = InMemorySessionResources(
    offered: (_, _) async => true,
    practitioners: {'ws-1': [const SessionPractitioner(id: 't-1', displayName: 'Anna Berg', memberId: 'anna')]},
  );
  final suppliers = _Suppliers()
    ..suppliers.add(const Supplier(id: 's-1', number: '1', name: 'Anna Berg'))
    ..partyMembers['s-1'] = 'anna';
  final employment = CountingEmployment((_) => EmploymentReach.whole)..store.carryOver('ws-1', 'anna');
  late final customers = FakeBillingCustomerRepository()..members = DemoCustomerToMember(space);

  /// Opens [page] for the owner, or for who holds [rights].
  Future<void> open(WidgetTester tester, Widget page, {Set<WorkspacePermission>? rights}) async {
    if (status == MemberStatus.active) {
      space.otherMembers.add(_member);
    } else {
      customers.seed('ws-1', const BillingParty(
        subjectId: 'anna', revision: 1, draft: BillingPartyDraft(firstName: 'Anna', lastName: 'Berg', countryCode: 'FR'),
      ));
    }
    await pumpApp(
      tester,
      page,
      size: const Size(1440, 3200),
      overrides: [
        ...standardTestOverrides(workspace: space, sessionResources: teachers),
        employmentRepositoryProvider.overrideWithValue(employment),
        supplierRepositoryProvider.overrideWithValue(suppliers),
        billingCustomerRepositoryProvider.overrideWithValue(customers),
        myPermissionsProvider.overrideWithValue(rights ?? WorkspacePermission.values.toSet()),
      ],
    );
    await tester.pumpAndSettle();
  }

  /// The roles that run now.
  Future<Set<String>> roles() async => {
    if (space.otherMembers.any((m) => m.id == 'anna' && m.status == MemberStatus.active)) 'member',
    if ((await teachers.practitioners('ws-1')).any((t) => !t.retired)) 'teacher',
    if (suppliers.suppliers.any((s) => s.isActive)) 'supplier',
    if ((await employment.store.of('ws-1', 'anna')).terms!.any((t) => t.validUntil == null)) 'employed',
    if (customers.of('ws-1').any((c) => c.isCustomer && !c.archived)) 'customer',
  };
}

/// Taps [what] and lets the page settle.
Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// Starts the end of the membership on the page of the member.
Future<void> _leaving(WidgetTester tester) => _tap(tester, _key('member-page-end-membership'));

void main() {
  const four = {'member', 'teacher', 'supplier', 'employed'};

  group('ending one role leaves the others as they were', () {
    testWidgets('the membership', (tester) async {
      final bench = _Bench(status: MemberStatus.active);
      await bench.open(tester, const MemberPage(memberId: 'anna'));
      expect(await bench.roles(), four);
      await _leaving(tester);
      expect(find.text(_en.rolesLeftLead('Anna Berg')), findsOneWidget);
      for (final role in ['teacher', 'supplier', 'employed']) {
        expect(tester.widget<CheckboxListTile>(
          find.descendant(of: _stays(role), matching: find.byType(CheckboxListTile)),
        ).value, isFalse, reason: role);
      }
      await _tap(tester, _key('end-membership-confirm'));
      expect(await bench.roles(), four.difference({'member'}));
    });

    testWidgets('the teacher', (tester) async {
      final bench = _Bench(status: MemberStatus.active);
      await bench.open(tester, const SessionPractitionersScreen());
      await _tap(tester, _key('session-practitioner-retire-t-1'));
      expect(find.text(_en.roleEndTitle('Anna Berg', 'teacher')), findsOneWidget);
      expect(_stays('teacher'), findsNothing);
      expect(_stays('member'), findsOneWidget);
      await _tap(tester, _key('end-role-cancel'));
      expect(await bench.roles(), four, reason: 'left without an answer: nothing ends');
      await _tap(tester, _key('session-practitioner-retire-t-1'));
      await _tap(tester, _key('end-role-confirm'));
      expect(await bench.roles(), four.difference({'teacher'}));
    });

    testWidgets('the employment', (tester) async {
      final bench = _Bench(status: MemberStatus.active);
      await bench.open(tester, const MemberPage(memberId: 'anna'));
      await _tap(tester, _key('employment-end'));
      expect(_stays('teacher'), findsOneWidget);
      expect(_stays('employed'), findsNothing);
      final field = find.descendant(of: _key('employment-end-last'), matching: find.byType(EditableText));
      await tester.enterText(field, '12/31/2026');
      await tester.pumpAndSettle();
      await _tap(tester, _key('employment-end-save'));
      expect(await bench.roles(), four.difference({'employed'}));
    });

    testWidgets('the supplier', (tester) async {
      final bench = _Bench(status: MemberStatus.active);
      await bench.open(tester, const Scaffold(body: SuppliersView(workspaceId: 'ws-1')));
      await _tap(tester, _key('supplier-archive-s-1'));
      expect(find.text(_en.roleEndTitle('Anna Berg', 'supplier')), findsOneWidget);
      await _tap(tester, _key('end-role-confirm'));
      expect(await bench.roles(), four.difference({'supplier'}));
    });

    testWidgets('the customer', (tester) async {
      final bench = _Bench(status: MemberStatus.exited);
      await bench.open(tester, const BillingCustomersScreen());
      final before = await bench.roles();
      expect(before, containsAll(<String>['customer', 'supplier', 'teacher', 'employed']));
      await _tap(tester, _key('billing-customer-row-anna'));
      await _tap(tester, _key('billing-customer-archive'));
      expect(find.text(_en.billingCustomerArchiveAsk('Anna Berg')), findsOneWidget);
      expect(_stays('supplier'), findsOneWidget);
      await _tap(tester, _key('end-role-confirm'));
      expect(await bench.roles(), before.difference({'customer'}));
    });
  });

  testWidgets('several end at once; the one that failed is named and tried again, and the others stay ended', (tester) async {
    final bench = _Bench(status: MemberStatus.active)..suppliers.failures = 1;
    await bench.open(tester, const MemberPage(memberId: 'anna'));
    await _leaving(tester);
    for (final role in ['teacher', 'supplier', 'employed']) {
      await _tap(tester, _stays(role));
    }
    await _tap(tester, _key('end-membership-confirm'));
    expect(await bench.roles(), {'supplier'});
    expect(_key('roles-not-ended-supplier'), findsOneWidget);
    expect(_key('roles-not-ended-teacher'), findsNothing);
    final writes = bench.employment.sent.length;
    await _tap(tester, _key('roles-not-ended-retry'));
    expect(await bench.roles(), isEmpty);
    expect(_key('roles-not-ended'), findsNothing);
    expect(bench.employment.sent, hasLength(writes), reason: 'what went through is not sent again');
  });

  testWidgets('a role the reader may not see is neither named nor hinted at', (tester) async {
    final bench = _Bench(status: MemberStatus.active);
    await bench.open(
      tester,
      const MemberPage(memberId: 'anna'),
      rights: {WorkspacePermission.manageMembers, WorkspacePermission.managePay},
    );
    await _leaving(tester);
    expect(_stays('employed').evaluate(), hasLength(1));
    expect(_stays('teacher').evaluate(), isEmpty);
    expect(_stays('supplier').evaluate(), isEmpty);
    expect(_key('roles-left-unread').evaluate(), isEmpty);
  });

  testWidgets('a role the reader sees and may not end is named without a box', (tester) async {
    final bench = _Bench(status: MemberStatus.active);
    await bench.open(
      tester,
      const MemberPage(memberId: 'anna'),
      rights: {...WorkspacePermission.values}..remove(WorkspacePermission.managePurchases),
    );
    await _leaving(tester);
    expect(_stays('supplier').evaluate(), hasLength(1));
    expect(find.descendant(of: _stays('supplier'), matching: find.byType(Checkbox)).evaluate(), isEmpty);
  });

  testWidgets('a role that could not be read is said, and read again', (tester) async {
    final bench = _Bench(status: MemberStatus.active)..employment.readError = const TransportFailure('offline');
    await bench.open(tester, const MemberPage(memberId: 'anna'));
    await _leaving(tester);
    expect(_key('roles-left-unread'), findsOneWidget);
    bench.employment.readError = null;
    await _tap(tester, _key('roles-left-retry'));
    expect(_key('roles-left-unread'), findsNothing);
    expect(_stays('employed'), findsOneWidget);
  });
}

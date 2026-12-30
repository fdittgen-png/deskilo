// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The section "Roles here" on the page of a person: the roles the reader may see, the roles that can be added there without
// a name being typed, and what stays when one of them ends.
import 'package:deskilo/core/demo/data/demo_customer_to_member.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/data/supplier_repository.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/members/domain/employment_overview.dart';
import 'package:deskilo/features/members/presentation/screens/member_page.dart';
import 'package:deskilo/features/members/presentation/widgets/member_money_card.dart';
import 'package:deskilo/features/members/providers/employment_providers.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart' hide SessionPractitioner;
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_accounting_interchange/deskilo_accounting_interchange.dart' show Supplier, SupplierDraft;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import 'employment_kit.dart';

final _en = AppLocalizationsEn();
final _section = find.byKey(const ValueKey('person-roles'));

/// The button that adds the role [name].
Finder _add(String name) => find.byKey(ValueKey('person-role-add-$name'));

/// The stores the page reads and writes.
typedef _Stores = ({
  FakeWorkspaceRepository space,
  InMemorySessionResources teachers,
  FakeSupplierRepository suppliers,
  FakeBillingCustomerRepository customers,
});

/// The teachers of a business where the link fails [failLinks] times, and where another manager links a new record to
/// [takenBy] right after it was saved.
class _Teachers extends InMemorySessionResources {
  _Teachers({this.failLinks = 0, this.takenBy, List<SessionPractitioner> held = const []})
    : super(offered: (_, _) async => true, practitioners: {'ws-1': [...held]});

  int failLinks;
  final String? takenBy;

  /// The records a link was asked for, in order.
  final linked = <String>[];

  @override
  Future<String> savePractitioner(String workspaceId, PractitionerDraft draft, {String? id, int? expectedRevision}) async {
    final saved = await super.savePractitioner(workspaceId, draft, id: id, expectedRevision: expectedRevision);
    if (takenBy case final other?) {
      await super.setPractitionerAccount(workspaceId, saved, memberId: other, expectedRevision: 1);
    }
    return saved;
  }

  @override
  Future<PractitionerAccount> setPractitionerAccount(
    String workspaceId,
    String id, {
    required String? memberId,
    required int expectedRevision,
  }) {
    linked.add(id);
    if (failLinks-- > 0) throw const TransportFailure('offline');
    return super.setPractitionerAccount(workspaceId, id, memberId: memberId, expectedRevision: expectedRevision);
  }
}

/// The suppliers of a business where another manager links a new one to Ben right after it was saved.
class _TakenSuppliers extends FakeSupplierRepository {
  @override
  Future<String> save(String workspaceId, SupplierDraft draft) async {
    final id = await super.save(workspaceId, draft);
    partyMembers[id] = 'ben';
    return id;
  }
}

/// Anna, a member of the space.
const _anna = Member(
  id: 'anna',
  workspaceId: 'ws-1',
  userId: 'user-anna',
  isAdmin: false,
  isOwner: false,
  status: MemberStatus.active,
);

/// The functions the five roles come from.
const _allOn = {
  'billingCustomers': true,
  'sessions': true,
  'supplyExpenses': true,
  'purchases': true,
  'employees': true,
  'managedProfiles': true,
};

/// Opens the page of Anna, [member] when she stands otherwise, for the owner, who holds [rights] or every right.
Future<_Stores> _pump(
  WidgetTester tester, {
  Member member = _anna,
  Set<WorkspacePermission>? rights,
  Map<String, dynamic> flags = _allOn,
  List<SessionPractitioner> teachers = const [],
  _Teachers? resources,
  FakeSupplierRepository? suppliers,
  void Function(_Stores stores)? before,
  Widget? page,
  double width = 768,
}) async {
  tester.view.physicalSize = Size(width, 3200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final space = FakeWorkspaceRepository.withWorkspace(featureFlags: flags)
    ..myMember = _anna.copyWith(id: 'me', userId: 'user-1', isOwner: true, isAdmin: true)
    ..otherMembers.add(member)
    ..memberNames = {'me': 'Flo', 'anna': 'Anna Berg'};
  final stores = (
    space: space,
    teachers: resources ?? _Teachers(held: teachers),
    suppliers: suppliers ?? FakeSupplierRepository(),
    customers: FakeBillingCustomerRepository()..members = DemoCustomerToMember(space),
  );
  before?.call(stores);
  await pumpApp(
    tester,
    page ?? MemberPage(memberId: member.id),
    overrides: [
      ...standardTestOverrides(workspace: space, sessionResources: stores.teachers),
      employmentRepositoryProvider.overrideWithValue(
        CountingEmployment((_) => (rights ?? WorkspacePermission.values.toSet()).contains(WorkspacePermission.managePay)
            ? EmploymentReach.whole
            : EmploymentReach.accountGiven),
      ),
      supplierRepositoryProvider.overrideWithValue(stores.suppliers),
      billingCustomerRepositoryProvider.overrideWithValue(stores.customers),
      myPermissionsProvider.overrideWithValue(rights ?? WorkspacePermission.values.toSet()),
    ],
  );
  await tester.pumpAndSettle();
  return stores;
}

/// Taps [what] and lets the page settle.
Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.tap(what);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a membership begins on the day of the business, not on the day of the device', (tester) async {
    // 00:10 on New Year's Day in Paris is still the old year in UTC and further west
    await _pump(tester, member: _anna.copyWith(joinedAt: DateTime.utc(2026, 12, 31, 23, 10)));
    final line = find.descendant(of: _section, matching: find.byKey(const ValueKey('person-role-member')));
    expect(find.descendant(of: line, matching: find.textContaining('2027')), findsOneWidget);
  });

  testWidgets('a member becomes a teacher without a name being typed', (tester) async {
    final stores = await _pump(tester);
    expect(_section, findsOneWidget);
    await _tap(tester, _add('teacher'));
    await _tap(tester, find.byKey(const ValueKey('session-practitioner-save')));
    final teacher = (await stores.teachers.practitioners('ws-1')).single;
    expect((teacher.displayName, teacher.memberId), ('Anna Berg', 'anna'));
    expect(find.byKey(ValueKey('member-role-teacher-${teacher.id}')), findsOneWidget);
    expect(_add('teacher'), findsNothing, reason: 'a role that is there is not offered again');
  });

  group('the teacher just saved is the one that is linked', () {
    final save = find.byKey(const ValueKey('session-practitioner-save'));

    testWidgets('a teacher of the same name who is here already stays as they were', (tester) async {
      const old = SessionPractitioner(id: 't-old', displayName: 'Anna Berg');
      final stores = await _pump(tester, teachers: const [old]);
      await _tap(tester, _add('teacher'));
      await _tap(tester, save);
      final all = await stores.teachers.practitioners('ws-1');
      expect(all, hasLength(2));
      expect(all.singleWhere((t) => t.id == 't-old').memberId, isNull);
      expect(all.singleWhere((t) => t.id != 't-old').memberId, 'anna');
    });

    testWidgets('a link that failed is tried again for the same teacher, and no second one is made', (tester) async {
      final teachers = _Teachers(failLinks: 1);
      await _pump(tester, resources: teachers);
      await _tap(tester, _add('teacher'));
      await _tap(tester, save);
      expect(find.text(_en.personRoleTeacherNotLinked('Anna Berg')), findsOneWidget);
      await _tap(tester, save);
      final made = (await teachers.practitioners('ws-1')).single;
      expect(made.memberId, 'anna');
      expect(teachers.linked, [made.id, made.id]);
      expect(save, findsNothing);
    });

    testWidgets('a record that belongs to another member meanwhile stays theirs, and that is said', (tester) async {
      final teachers = _Teachers(takenBy: 'ben');
      await _pump(tester, resources: teachers);
      await _tap(tester, _add('teacher'));
      await _tap(tester, save);
      expect((await teachers.practitioners('ws-1')).single.memberId, 'ben');
      expect(teachers.linked, isEmpty);
      expect(find.text(_en.personRoleTeacherOfAnother('Anna Berg')), findsOneWidget);
    });
  });

  testWidgets('a supplier of the same name who is here already is not the one that is linked', (tester) async {
    const mats = Supplier(id: 's-old', number: '8', name: 'Anna Berg');
    final stores = await _pump(tester, before: (s) => s.suppliers.suppliers.add(mats));
    await _tap(tester, _add('supplier'));
    await _tap(tester, find.byKey(const ValueKey('supplier-save')));
    final made = stores.suppliers.suppliers.singleWhere((s) => s.id != 's-old');
    expect(stores.suppliers.partyMembers, {made.id: 'anna'});
  });

  testWidgets('a supplier who belongs to somebody else meanwhile stays theirs, and that is said', (tester) async {
    final suppliers = _TakenSuppliers();
    await _pump(tester, suppliers: suppliers);
    await _tap(tester, _add('supplier'));
    await _tap(tester, find.byKey(const ValueKey('supplier-save')));
    expect(suppliers.partyMembers.values, ['ben']);
    expect(find.text(_en.supplierPartyChanged), findsOneWidget);
  });

  // the form of a new supplier for somebody known (showSupplierDialogFor)
  testWidgets('a member becomes a supplier under their own name, linked to them', (tester) async {
    final stores = await _pump(tester);
    await _tap(tester, _add('supplier'));
    expect(tester.widget<EditableText>(
      find.descendant(of: find.byKey(const ValueKey('supplier-name')), matching: find.byType(EditableText)),
    ).controller.text, 'Anna Berg');
    await _tap(tester, find.byKey(const ValueKey('supplier-save')));
    expect(stores.suppliers.suppliers.single.name, 'Anna Berg');
    expect(stores.suppliers.partyMembers.values, ['anna']);
    expect(_add('supplier'), findsNothing);
  });

  testWidgets('a member is employed through the form of the terms', (tester) async {
    await _pump(tester);
    expect(find.byKey(const ValueKey('person-role-employed')), findsNothing);
    await _tap(tester, _add('employed'));
    expect(find.byKey(const ValueKey('employment-term-save')), findsOneWidget);
  });

  testWidgets('somebody who left is offered to stay a customer, and no role that needs a membership', (tester) async {
    await _pump(
      tester,
      member: _anna.copyWith(status: MemberStatus.exited),
      before: (s) => s.space.membersLeftOn['anna'] = DateTime(2026, 3, 31),
    );
    expect(find.byKey(const ValueKey('former-member-keep')), findsOneWidget);
    expect(_add('teacher'), findsNothing);
    expect(_add('employed'), findsNothing);
  });

  group('a role is not offered', () {
    const needs = {'teacher': WorkspacePermission.manageServices, 'supplier': WorkspacePermission.managePurchases};
    for (final MapEntry(key: role, value: right) in needs.entries) {
      testWidgets('$role, without the right to it', (tester) async {
        await _pump(tester, rights: {...WorkspacePermission.values}..remove(right));
        expect(_section, findsOneWidget);
        expect(_add(role), findsNothing);
      });
    }
    for (final MapEntry(key: role, value: off) in const {'teacher': ['sessions'], 'supplier': ['supplyExpenses', 'purchases']}.entries) {
      testWidgets('$role, while its function is off', (tester) async {
        await _pump(tester, flags: {..._allOn, for (final f in off) f: false});
        expect(_section, findsOneWidget);
        expect(_add(role), findsNothing);
      });
    }
  });

  group('employed is not offered', () {
    testWidgets('without the right to it', (tester) async {
      await _pump(tester, rights: {...WorkspacePermission.values}..remove(WorkspacePermission.managePay));
      expect(_add('employed'), findsNothing);
      expect(_add('teacher'), findsOneWidget);
    });

    testWidgets('while its function is off', (tester) async {
      await _pump(tester, flags: {..._allOn, 'employees': false});
      expect(_add('employed'), findsNothing);
      expect(_add('teacher'), findsOneWidget);
    });
  });

  group('somebody who left is not offered to stay a customer', () {
    final keep = find.byKey(const ValueKey('former-member-keep'));
    Future<void> left(WidgetTester tester, {Set<WorkspacePermission>? rights, Map<String, dynamic> flags = _allOn}) => _pump(
      tester,
      member: _anna.copyWith(status: MemberStatus.exited),
      rights: rights,
      flags: flags,
      before: (s) => s.space.membersLeftOn['anna'] = DateTime(2026, 3, 31),
    );

    testWidgets('without the right to it', (tester) async {
      await left(tester, rights: {...WorkspacePermission.values}..remove(WorkspacePermission.manageBillingCustomers));
      expect(_section, findsOneWidget);
      expect(keep, findsNothing);
    });

    testWidgets('while its function is off', (tester) async {
      await left(tester, flags: {..._allOn, 'billingCustomers': false});
      expect(_section, findsOneWidget);
      expect(keep, findsNothing);
    });
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the record of a customer has the section at $width px, and makes them a supplier from there', (tester) async {
      final stores = await _pump(
        tester,
        page: const BillingCustomersScreen(),
        width: width,
        before: (s) => s.customers.seed('ws-1', const BillingParty(
          subjectId: 'lumi', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi', countryCode: 'FR', city: 'Pézenas'),
        )),
      );
      await _tap(tester, find.byKey(const ValueKey('billing-customer-row-lumi')));
      expect(_section, findsOneWidget);
      expect(find.byKey(const ValueKey('person-role-customer')), findsOneWidget);
      expect(find.byKey(const ValueKey('billing-customer-make-member')), findsOneWidget);
      expect(_add('teacher'), findsNothing, reason: 'a teacher is a member first');
      expect(_add('employed'), findsNothing);
      await _tap(tester, _add('supplier'));
      await _tap(tester, find.byKey(const ValueKey('supplier-save')));
      final made = stores.suppliers.suppliers.single;
      expect((made.name, made.city), ('Atelier Lumi', 'Pézenas'));
      expect(stores.suppliers.partyMembers, {made.id: 'lumi'});
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('the page of who is only a customer offers what makes them a member, and nothing a member has', (tester) async {
    await _pump(
      tester,
      page: const MemberPage(memberId: 'lumi'),
      before: (s) => s.customers.seed('ws-1', const BillingParty(
        subjectId: 'lumi', revision: 1, draft: BillingPartyDraft(company: 'Atelier Lumi', countryCode: 'FR'),
      )),
    );
    expect(find.text('Atelier Lumi'), findsWidgets);
    expect(find.byKey(const ValueKey('person-role-customer')), findsOneWidget);
    expect(find.byKey(const ValueKey('person-role-member')), findsNothing);
    expect(find.byType(MemberMoneyCard), findsNothing);
    for (final key in ['member-page-revoke-handover', 'member-page-end-membership', 'member-page-kiosk', 'member-page-coowner']) {
      expect(find.byKey(ValueKey(key)), findsNothing);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a teacher record is not hinted at to who may not read the teachers', (tester) async {
    const teacher = SessionPractitioner(id: 't-anna', displayName: 'Anna Berg', memberId: 'anna', linkedToMember: true);
    await _pump(tester, teachers: const [teacher], rights: {WorkspacePermission.manageMembers});
    expect(find.byKey(const ValueKey('member-role-teacher-t-anna')), findsNothing);
    expect(find.byKey(const ValueKey('person-roles-retry')), findsNothing);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the section fits at $width px', (tester) async {
      await _pump(tester, width: width);
      expect(_section, findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}

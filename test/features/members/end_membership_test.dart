// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Ending a membership from the page of the member: who is offered it, the question whether the person stays a customer,
// and what is said when a validator decides, when the server refuses and when only the leaving went through; and the later
// way on the page of somebody who left.
import 'package:deskilo/core/demo/data/demo_customer_to_member.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/members/presentation/screens/member_page.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/widgets/former_member_customer_task.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The page's row, and the button that ends the membership.
final _row = find.byKey(const ValueKey('member-page-end-membership'));
final _confirm = find.byKey(const ValueKey('end-membership-confirm'));
final _question = find.byKey(const ValueKey('end-membership-customer'));
final _why = find.byKey(const ValueKey('end-membership-why'));
final _problem = find.byKey(const ValueKey('former-member-problem'));
final _later = find.byKey(const ValueKey('former-member-keep'));

/// The customers of a business whose server says that this member can be none.
class _NeverACustomer extends FakeBillingCustomerRepository {
  @override
  Future<FormerMemberFacts> formerMemberFacts(String workspaceId, String memberId) async =>
      const FormerMemberFacts(record: FormerMemberRecord.none, revision: 0, possible: false, openInvoice: true);
}

/// The two stores the page writes to.
typedef _Stores = ({FakeWorkspaceRepository space, FakeBillingCustomerRepository customers});

/// Ben, a member of the space, with [change] applied.
Member _ben([Member Function(Member m)? change]) {
  const ben = Member(
    id: 'ben',
    workspaceId: 'ws-1',
    userId: 'user-ben',
    isAdmin: false,
    isOwner: false,
    status: MemberStatus.active,
  );
  return change == null ? ben : change(ben);
}

/// A billing record of Ben, [archived] or in use.
BillingParty _record({bool archived = false}) => BillingParty(
  subjectId: 'ben',
  revision: 3,
  draft: const BillingPartyDraft(firstName: 'Ben', lastName: 'Ott'),
  status: 'exited',
  archived: archived,
);

/// Opens the page of [member] for the owner of the space, who holds [rights] or every right.
Future<_Stores> _pump(
  WidgetTester tester, {
  Member? member,
  Set<WorkspacePermission>? rights,
  Map<String, dynamic> flags = const {'billingCustomers': true},
  void Function(_Stores stores)? before,
  FakeBillingCustomerRepository? repo,
  double width = 768,
}) async {
  tester.view.physicalSize = Size(width, 2600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final shown = member ?? _ben();
  final space = FakeWorkspaceRepository.withWorkspace(featureFlags: flags)
    ..myMember = _ben((m) => m.copyWith(id: 'me', userId: 'user-1', isOwner: true, isAdmin: true))
    ..otherMembers.add(shown)
    ..memberNames = {'me': 'Flo', 'ben': 'Ben Ott'};
  final customers = (repo ?? FakeBillingCustomerRepository())..members = DemoCustomerToMember(space);
  final stores = (space: space, customers: customers);
  before?.call(stores);
  await pumpApp(
    tester,
    MemberPage(memberId: shown.id),
    overrides: [
      ...standardTestOverrides(workspace: space),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      if (rights != null) myPermissionsProvider.overrideWithValue(rights),
    ],
  );
  await tester.pumpAndSettle();
  return stores;
}

/// Opens the task (showEndMembership) from the page.
Future<void> _open(WidgetTester tester) => _tap(tester, _row);

/// Taps [what] and lets the page settle.
Future<void> _tap(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// Whether "yes" is the chosen answer.
bool _keeps(WidgetTester tester) =>
    tester.widget<RadioGroup<bool>>(find.descendant(of: _question, matching: find.byType(RadioGroup<bool>))).groupValue!;

/// How Ben stands in [stores] now.
MemberStatus _status(_Stores stores) => stores.space.otherMembers.singleWhere((m) => m.id == 'ben').status;

void main() {
  group('the task is offered', () {
    for (final status in [MemberStatus.active, MemberStatus.paused]) {
      testWidgets('for a member who is ${status.name}', (tester) async {
        await _pump(tester, member: _ben((m) => m.copyWith(status: status)));
        expect(_row, findsOneWidget);
      });
    }
    testWidgets('to whoever manages the members, owner or not', (tester) async {
      await _pump(tester, rights: {WorkspacePermission.manageMembers});
      expect(_row, findsOneWidget);
    });
  });

  group('the task is not offered', () {
    final cases = <String, Member>{
      'for an owner': _ben((m) => m.copyWith(isOwner: true)),
      'for oneself': _ben((m) => m.copyWith(id: 'me', isOwner: false)),
      'for a terminal': _ben((m) => m.copyWith(isKiosk: true)),
      'for a client of the desk without a membership': _ben((m) => m.copyWith(status: MemberStatus.exited)),
    };
    for (final MapEntry(key: name, value: member) in cases.entries) {
      testWidgets(name, (tester) async {
        await _pump(
          tester,
          member: member,
          before: (s) => s.space.myMember = s.space.myMember.copyWith(isOwner: member.id != 'me'),
          rights: WorkspacePermission.values.toSet(),
        );
        expect(find.byKey(const ValueKey('member-page')), findsOneWidget);
        expect(_row, findsNothing);
        expect(_later, findsNothing, reason: 'nobody here has left a membership');
      });
    }
    testWidgets('to whoever may not manage the members', (tester) async {
      await _pump(tester, rights: {WorkspacePermission.manageBillingCustomers});
      expect(_row, findsNothing);
    });
  });

  group('still a customer?', () {
    final presets = <String, ({bool invoice, bool order, bool keeps, String? why})>{
      'an open invoice proposes yes': (invoice: true, order: false, keeps: true, why: 'an invoice is still open'),
      'a running order proposes yes': (invoice: false, order: true, keeps: true, why: 'an order is still running'),
      'without either no is preset': (invoice: false, order: false, keeps: false, why: null),
    };
    for (final MapEntry(key: name, value: it) in presets.entries) {
      testWidgets(name, (tester) async {
        await _pump(
          tester,
          before: (s) => s.customers
            ..hasOpenInvoice = ((_) => it.invoice)
            ..hasRunningOrder = (_) => it.order,
        );
        await _open(tester);
        expect(_keeps(tester), it.keeps);
        expect(_why, it.why == null ? findsNothing : findsOneWidget);
        if (it.why case final why?) expect(find.textContaining(why), findsOneWidget);
      });
    }

    testWidgets('answered no, the person has left and is no customer', (tester) async {
      final s = await _pump(tester, before: (s) => s.customers.hasOpenInvoice = (_) => true);
      await _open(tester);
      await _tap(tester, find.byKey(const ValueKey('end-membership-let-go')));
      await _tap(tester, _confirm);
      expect(_status(s), MemberStatus.exited);
      expect(s.customers.staysRequests, isEmpty);
      expect(find.text('Ben Ott is no longer a member.'), findsOneWidget);
      expect(_row, findsNothing);
      expect(find.text('Exited'), findsWidgets, reason: 'the page shows somebody who left');
      expect(_later, findsOneWidget, reason: 'it can still be decided');
    });

    testWidgets('the choice failed: the person has left, and the same request goes again', (tester) async {
      final s = await _pump(
        tester,
        before: (s) => s.customers
          ..hasOpenInvoice = ((_) => true)
          ..failNextStays = const TransportFailure('offline'),
      );
      await _open(tester);
      await _tap(tester, _confirm);
      expect(_status(s), MemberStatus.exited);
      expect(find.text('Ben Ott has left, and is not a customer yet.'), findsOneWidget);
      expect(_problem, findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('end-membership-choice-retry')));
      expect(s.customers.staysRequests, hasLength(2));
      expect(s.customers.staysRequests.toSet(), hasLength(1), reason: 'one request, sent twice');
      expect(find.byKey(const ValueKey('end-membership')), findsNothing);
      expect(find.byKey(const ValueKey('former-member-customer')), findsOneWidget);
    });

    testWidgets('a record somebody changed meanwhile is read again, and the next try goes through', (tester) async {
      final s = await _pump(tester, before: (s) => s.customers
        ..hasOpenInvoice = ((_) => true)
        ..seed('ws-1', _record(archived: true)));
      await _open(tester);
      s.customers.of('ws-1')[0] = BillingParty(
        subjectId: 'ben', revision: 4, draft: _record().draft, status: 'exited', archived: true);
      await _tap(tester, _confirm);
      expect(_problem, findsOneWidget);
      await _tap(tester, find.byKey(const ValueKey('end-membership-choice-retry')));
      expect(s.customers.staysRequests.toSet(), hasLength(2), reason: 'another record is another request');
      expect(s.customers.of('ws-1').single.archived, isFalse);
    });

    testWidgets('a validator decides: the choice waits with the leaving', (tester) async {
      final s = await _pump(
        tester,
        member: _ben((m) => m.copyWith(status: MemberStatus.paused)),
        before: (s) {
          s.space.leavingNeedsValidator = true;
          s.customers.hasOpenInvoice = (_) => true;
        },
      );
      await _open(tester);
      await _tap(tester, _confirm);
      expect(find.byKey(const ValueKey('end-membership-waits')), findsOneWidget);
      expect(find.byKey(const ValueKey('end-membership-waits-choice')), findsOneWidget);
      expect(_status(s), MemberStatus.paused, reason: 'paused until it is decided');
      expect(s.customers.of('ws-1'), isEmpty);
      await _tap(tester, find.byKey(const ValueKey('end-membership-close')));
      expect(_row, findsOneWidget);
    });

    testWidgets('who has a billing record already is told, not asked', (tester) async {
      await _pump(tester, before: (s) => s.customers.seed('ws-1', _record()));
      await _open(tester);
      expect(find.byKey(const ValueKey('end-membership-already')), findsOneWidget);
      expect(_question, findsNothing);
      await _tap(tester, _confirm);
      expect(find.text('Ben Ott is no longer a member, and stays a customer.'), findsOneWidget);
    });

    testWidgets('unread facts are said, and the person leaves all the same', (tester) async {
      final s = await _pump(tester);
      s.customers.failFacts = const TransportFailure('offline');
      await _open(tester);
      expect(find.byKey(const ValueKey('end-membership-unread')), findsOneWidget);
      expect(_question, findsNothing);
      await _tap(tester, _confirm);
      expect(_status(s), MemberStatus.exited);
    });

    testWidgets('is not asked without the right to the customers', (tester) async {
      final s = await _pump(tester, rights: {WorkspacePermission.manageMembers});
      await _open(tester);
      expect(_question, findsNothing);
      expect(s.customers.calls, isNot(contains('formerMemberFacts')));
      await _tap(tester, _confirm);
      expect(_status(s), MemberStatus.exited);
    });

    testWidgets('is not asked of somebody who can be no customer, and they leave all the same', (tester) async {
      final s = await _pump(tester, repo: _NeverACustomer());
      await _open(tester);
      expect(_question, findsNothing);
      expect(find.byKey(const ValueKey('end-membership-already')), findsNothing);
      await _tap(tester, _confirm);
      expect(_status(s), MemberStatus.exited);
      expect(s.customers.staysRequests, isEmpty);
    });

    testWidgets('is not asked while the customers are switched off', (tester) async {
      final s = await _pump(tester, flags: const {'billingCustomers': false});
      await _open(tester);
      expect(_question, findsNothing);
      expect(s.customers.calls, isNot(contains('formerMemberFacts')));
    });
  });

  testWidgets('a refusal is said and changes nothing; the next try goes through', (tester) async {
    final s = await _pump(tester);
    s.space.failNextStatus = const Refusal();
    await _open(tester);
    await _tap(tester, _confirm);
    expect(find.textContaining('The membership was not ended.'), findsOneWidget);
    expect(_status(s), MemberStatus.active);
    await _tap(tester, _confirm);
    expect(_status(s), MemberStatus.exited);
  });

  testWidgets('a lost answer is no refusal: what happened is not known', (tester) async {
    final s = await _pump(tester);
    s.space.failNextStatus = const TransportFailure('offline');
    await _open(tester);
    await _tap(tester, _confirm);
    expect(find.textContaining('it is not known whether the membership ended'), findsOneWidget);
  });

  testWidgets('after a lost answer the second try carries the same request', (tester) async {
    final s = await _pump(tester);
    s.space.failNextStatus = const TransportFailure('offline');
    await _open(tester);
    await _tap(tester, _confirm);
    await _tap(tester, _confirm);
    expect(s.space.statusRequests, hasLength(2));
    expect(s.space.statusRequests.first, isNotNull);
    expect(s.space.statusRequests.toSet(), hasLength(1));
    expect(_status(s), MemberStatus.exited);
  });

  testWidgets('after a refusal the next try is a request of its own', (tester) async {
    final s = await _pump(tester);
    s.space.failNextStatus = const Refusal();
    await _open(tester);
    await _tap(tester, _confirm);
    await _tap(tester, _confirm);
    expect(s.space.statusRequests.nonNulls.toSet(), hasLength(2));
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('the whole step at $width', (tester) async {
      final s = await _pump(tester, width: width, before: (s) => s.customers.hasRunningOrder = (_) => true);
      await _open(tester);
      expect(tester.takeException(), isNull);
      await _tap(tester, _confirm);
      expect(s.customers.of('ws-1').single.draft.lastName, 'Ott');
      expect(find.text('Ben Ott is no longer a member, and stays a customer.'), findsOneWidget);
      expect(find.byKey(const ValueKey('former-member-customer')), findsOneWidget);
      expect(find.text('Exited'), findsWidgets);
      expect(tester.takeException(), isNull);
    });
  }

  group('later, on the page of somebody who left', () {
    final gone = _ben((m) => m.copyWith(status: MemberStatus.exited));

    testWidgets('they are kept as a customer', (tester) async {
      final s = await _pump(tester, member: gone, before: (s) => s.space.membersLeftOn['ben'] = DateTime(2026, 3, 14));
      expect(find.text('Was a member until March 2026'), findsOneWidget);
      expect(find.text('Keep as a customer'), findsOneWidget);
      await _tap(tester, _later);
      await _tap(tester, find.byKey(const ValueKey('keep-former-member-confirm')));
      expect(s.customers.of('ws-1').single.formerMember, isTrue);
      expect(find.byKey(const ValueKey('former-member-customer')), findsOneWidget);
      expect(_later, findsNothing);
    });

    testWidgets('another page opens the same way back', (tester) async {
      final s = await _pump(tester, member: gone, before: (s) => s.space.membersLeftOn['ben'] = null);
      final facts = await s.customers.formerMemberFacts('ws-1', 'ben');
      final opened = showKeepFormerMember(
        tester.element(find.byType(MemberPage)),
        workspaceId: 'ws-1',
        memberId: 'ben',
        name: 'Ben Ott',
        facts: facts,
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.byKey(const ValueKey('keep-former-member-confirm')));
      await opened;
      expect(find.text('Ben Ott is a customer now.'), findsOneWidget);
    });

    testWidgets('an archived one is brought back on the same record', (tester) async {
      final s = await _pump(
        tester,
        member: gone,
        before: (s) {
          s.space.membersLeftOn['ben'] = null;
          s.customers.seed('ws-1', _record(archived: true));
        },
      );
      expect(find.text('Bring back as a customer'), findsOneWidget);
      await _tap(tester, _later);
      await _tap(tester, find.byKey(const ValueKey('keep-former-member-confirm')));
      final kept = s.customers.of('ws-1').single;
      expect((kept.archived, kept.revision), (false, 4));
    });

    testWidgets('nothing is offered for an erased person', (tester) async {
      await _pump(
        tester,
        member: gone,
        before: (s) {
          s.space.membersLeftOn['ben'] = null;
          s.customers.erased.add('ben');
        },
      );
      expect(_later, findsNothing);
      expect(find.byKey(const ValueKey('former-member-customer')), findsNothing);
    });

    testWidgets('a failed read is said and can be tried again', (tester) async {
      await _pump(
        tester,
        member: gone,
        before: (s) {
          s.space.membersLeftOn['ben'] = null;
          s.customers.failFacts = const TransportFailure('offline');
        },
      );
      expect(_later, findsNothing);
      await _tap(tester, find.byKey(const ValueKey('person-roles-retry')));
      expect(_later, findsOneWidget);
    });
  });
}

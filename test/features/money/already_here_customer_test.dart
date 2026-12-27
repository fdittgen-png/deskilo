// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of a new customer shows who is here already, and taking them makes no second record.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_customer_to_member.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/people/same_person.dart';
import 'package:deskilo/core/people/same_person_port_provider.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/widgets/new_billing_customer.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/former_member_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/already_here_port.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/test_workspace_context.dart';

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  late FakeBillingCustomerRepository customers;
  late RecordedSamePerson port;
  BillingParty? made;

  /// Opens the form from a field that picks a customer; gives the id of the customer who is here.
  Future<String> open(WidgetTester tester, {double width = 390, FakeWorkspaceRepository? space}) async {
    customers = FakeBillingCustomerRepository()
      ..seed('ws-1', const BillingParty(subjectId: 'c-1', draft: BillingPartyDraft(firstName: 'Sophie', lastName: 'Martin'), revision: 1));
    if (space != null) customers.members = DemoCustomerToMember(space);
    made = null;
    port = RecordedSamePerson();
    await pumpApp(
      tester,
      Scaffold(
        body: WithNewBillingCustomer(
          workspaceId: 'ws-1',
          onMade: (c) => made = c,
          // the field itself shows the customers, so their list is alive while the form is open
          builder: (add) => Consumer(
            builder: (_, ref, _) {
              ref.watch(billingCustomersProvider('ws-1'));
              return TextButton(onPressed: add, child: const Text('add'));
            },
          ),
        ),
      ),
      size: Size(width, 3000),
      overrides: [
        ...standardTestOverrides(workspace: space),
        if (space != null) mayKeepFormerMembersProvider.overrideWithValue(true),
        testReadyWorkspaceContext(),
        enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.billingCustomers, WorkspaceFeature.formHelpHints}),
        mayManageBillingCustomersProvider.overrideWithValue(true),
        billingCustomerRepositoryProvider.overrideWithValue(customers),
        samePersonPortProvider.overrideWithValue(port),
      ],
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    return customers.of('ws-1').first.subjectId;
  }

  for (final width in const [390.0, 768.0, 1440.0]) {
    testWidgets('the same e-mail address shows who is here, and taking them makes no second record, at $width',
        (tester) async {
      final id = await open(tester, width: width);
      final before = customers.of('ws-1').length;
      port.hits = [PersonHit(kind: PersonHitKind.customer, id: id, name: 'Sophie Martin', reason: 'email', since: DateTime(2026, 3), invoices: 3)];
      await leaveField(tester, 'billing-customer-email', 'sophie@example.org');
      expect(find.text('Sophie Martin is here already: customer since March 2026, 3 invoices'), findsOneWidget);
      expect(find.text('Probably the same'), findsOneWidget);
      await pressKey(tester, 'already-here-take-$id');
      expect(_key('billing-customer-save'), findsNothing);
      expect(made?.subjectId, id);
      expect(customers.of('ws-1').length, before);
    });
  }

  testWidgets('"It is somebody else" is written for the new record, again with the same request id', (tester) async {
    final id = await open(tester);
    port
      ..hits = [PersonHit(kind: PersonHitKind.customer, id: id, name: 'Sophie Martin', reason: 'email')]
      ..tellFailures = 1;
    await leaveField(tester, 'billing-customer-email', 'sophie@example.org');
    await pressKey(tester, 'already-here-other-$id');
    expect(_key('already-here-$id'), findsNothing);
    await leaveField(tester, 'billing-customer-company', 'Atelier Nord');
    expect(_key('already-here-$id'), findsNothing);
    await pressKey(tester, 'billing-customer-save');
    expect(made, isNotNull);
    expect(made!.subjectId, isNot(id));
    expect(port.told, hasLength(2));
    expect(port.told.map((t) => t.requestId).toSet(), hasLength(1));
    expect(port.told.last.id, made!.subjectId);
    expect(port.told.last.others, [id]);
  });

  testWidgets('no hit and a failed question say nothing, and the next field asks again', (tester) async {
    final id = await open(tester);
    await leaveField(tester, 'billing-customer-email', 'nobody@example.org');
    expect(port.asked, hasLength(1));
    expect(find.text('Take this one'), findsNothing);
    port
      ..fails = true
      ..hits = [PersonHit(kind: PersonHitKind.customer, id: id, name: 'Sophie Martin', reason: 'phone')];
    await leaveField(tester, 'billing-customer-phone', '0612345678');
    expect(tester.takeException(), isNull);
    expect(_key('already-here-$id'), findsNothing);
    port.fails = false;
    await leaveField(tester, 'billing-customer-last-name', 'Martin');
    expect(_key('already-here-$id'), findsOneWidget);
  });

  testWidgets('an answer that comes after a newer question is dropped', (tester) async {
    final id = await open(tester);
    final late = port.holdNext = Completer<SamePersonAnswer>();
    await leaveField(tester, 'billing-customer-email', 'sophie@example.org');
    await leaveField(tester, 'billing-customer-email', 'other@example.org');
    late.complete((hits: [PersonHit(kind: PersonHitKind.customer, id: id, name: 'Sophie Martin', reason: 'email')], more: false));
    await tester.pumpAndSettle();
    expect(_key('already-here-$id'), findsNothing);
  });

  testWidgets('somebody who left is kept as a customer first, and is then the one the field goes on with', (tester) async {
    final space = FakeWorkspaceRepository.withWorkspace()
      ..otherMembers.add(
        const Member(id: 'left', workspaceId: 'ws-1', userId: 'u-left', isAdmin: false, isOwner: false, status: MemberStatus.exited),
      )
      ..memberNames = {'left': 'Ana Ruiz'}
      ..membersLeftOn['left'] = DateTime(2026, 3, 31);
    await open(tester, space: space);
    final before = customers.of('ws-1').length;
    port.hits = [PersonHit(kind: PersonHitKind.formerMember, id: 'left', name: 'Ana Ruiz', reason: 'email', until: DateTime(2026, 3, 31))];
    await leaveField(tester, 'billing-customer-email', 'ana@example.org');
    expect(find.text('Ana Ruiz is here already: was a member until March 2026'), findsOneWidget);
    // answered with no, nothing is kept and nothing is chosen
    await pressKey(tester, 'already-here-take-left');
    await pressKey(tester, 'keep-former-member-cancel');
    expect(made, isNull);
    expect(customers.of('ws-1').length, before);
    await tester.tap(find.text('add'));
    await tester.pumpAndSettle();
    await leaveField(tester, 'billing-customer-email', 'ana@example.org');
    await pressKey(tester, 'already-here-take-left');
    await pressKey(tester, 'keep-former-member-confirm');
    expect(made?.subjectId, 'left');
    expect(customers.staysRequests, hasLength(1));
    expect(customers.of('ws-1').where((c) => c.subjectId == 'left'), hasLength(1));
  });

  testWidgets('the name alone asks nothing: it can be taken, and saving past it tells nobody apart', (tester) async {
    final id = await open(tester);
    port.hits = [
      PersonHit(kind: PersonHitKind.customer, id: id, name: 'Sophie Martin', reason: 'name', strength: PersonHitStrength.nameOnly),
    ];
    await leaveField(tester, 'billing-customer-last-name', 'Martin');
    expect(_key('already-here-$id'), findsOneWidget);
    expect(_key('already-here-take-$id'), findsOneWidget);
    expect(_key('already-here-other-$id'), findsNothing);
    await leaveField(tester, 'billing-customer-company', 'Atelier Nord');
    await pressKey(tester, 'billing-customer-save');
    expect(made?.subjectId, isNot(id));
    expect(port.told, isEmpty);
  });

  testWidgets('two records found by two fields carry one help symbol, at the first', (tester) async {
    final id = await open(tester);
    port.hits = [
      PersonHit(kind: PersonHitKind.customer, id: id, name: 'Sophie Martin', reason: 'email'),
      const PersonHit(kind: PersonHitKind.customer, id: 'c-9', name: 'Sophie Martin', reason: 'name', strength: PersonHitStrength.nameOnly),
    ];
    await leaveField(tester, 'billing-customer-email', 'sophie@example.org');
    expect(_key('already-here-c-9'), findsOneWidget);
    final symbol = _key('help-dot-Who is here already');
    expect(symbol, findsOneWidget);
    expect(find.descendant(of: _key('already-here-$id'), matching: symbol), findsOneWidget);
  });

  testWidgets('a person who may work for the company is said, and cannot be taken', (tester) async {
    final id = await open(tester);
    port.hits = [
      PersonHit(kind: PersonHitKind.customer, id: id, name: 'Sophie Martin', reason: 'email', relation: PersonHitRelation.contactOf),
    ];
    await leaveField(tester, 'billing-customer-email', 'sophie@example.org');
    expect(_key('already-here-$id'), findsOneWidget);
    expect(_key('already-here-take-$id'), findsNothing);
    expect(_key('already-here-other-$id'), findsNothing);
  });
}

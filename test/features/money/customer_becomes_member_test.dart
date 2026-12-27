// SPDX-License-Identifier: AGPL-3.0-or-later
//
// "Make a member" on the record of a customer, as a person uses it: who is offered it, the question about the access
// to the invoices, what is sent, what each refusal says and what the page does next, on a phone, a tablet and a desk.
import 'dart:io' show SocketException;

import 'package:deskilo/core/demo/data/fake_billing_access.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/navigation/feature_sheets.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/presentation/screens/billing_customers_screen.dart';
import 'package:deskilo/features/money/presentation/widgets/customer_becomes_member_task.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _now = DateTime.utc(2026, 11, 24, 9);
const _id = 'c-1';

/// The customer every test makes a member, [archived] or not.
BillingParty _customer({bool archived = false, int revision = 1}) => BillingParty(
  subjectId: _id,
  revision: revision,
  archived: archived,
  draft: const BillingPartyDraft(firstName: 'Hanna', lastName: 'Weiss', city: 'Leipzig'),
);

/// The page of the customers, noting in [opened] whose member page is asked for: the test wiring holds an opener already,
/// so this one stands in a scope of its own below it.
Widget _noting(List<String> opened) => ProviderScope(
  overrides: [
    memberProfileOpenerProvider.overrideWithValue((context, ref, {required memberId}) async => opened.add(memberId)),
  ],
  child: const BillingCustomersScreen(),
);

Finder _key(String key) => find.byKey(ValueKey(key));

/// The record of one customer on the page of the customers, with the stores behind it.
class _Bench {
  _Bench(this.tester);

  final WidgetTester tester;
  final customers = FakeBillingCustomerRepository();
  late final FakeBillingAccessRepository access = FakeBillingAccessRepository(
    clock: () => _now,
    customerOf: (w, id) => customers.of(w).where((c) => c.subjectId == id).firstOrNull,
    workspaceNameOf: (_) => 'Atelier',
    accountNameOf: (_) => 'Mara LENZ',
  );
  final opened = <String>[];
  late String workspaceId;

  /// Opens the record of [customer] for a person with both rights, unless [without] takes one of them, with the
  /// function on unless [functionOff].
  Future<void> open({
    BillingParty? customer,
    WorkspacePermission? without,
    bool functionOff = false,
    bool held = false,
    Size size = const Size(1440, 900),
    double textScale = 1,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    customers.access = access;
    await pumpApp(
      tester,
      _noting(opened),
      overrides: [
        ...standardTestOverrides(),
        myPermissionsProvider.overrideWithValue({
          for (final p in WorkspacePermission.values)
            if (p != without) p,
        }),
        enabledFeaturesSyncProvider.overrideWithValue({
          for (final f in WorkspaceFeature.values)
            // while filming nothing of a customer can be changed
            if (f != WorkspaceFeature.recordingPrivacy && (!functionOff || f != WorkspaceFeature.managedProfiles)) f,
        }),
        billingCustomerRepositoryProvider.overrideWithValue(customers),
        billingAccessRepositoryProvider.overrideWithValue(access),
      ],
    );
    await tester.pumpAndSettle();
    final container = ProviderScope.containerOf(tester.element(find.byType(BillingCustomersScreen)));
    workspaceId = container.read(currentWorkspaceProvider).value!.id;
    customers.seed(workspaceId, customer ?? _customer());
    if (held) access.seedAccepted(workspaceId, _id, 'CODE1', principal: 'user-mara');
    container.invalidate(billingCustomersProvider(workspaceId));
    await tester.pumpAndSettle();
    await tester.tap(_key('billing-customer-row-$_id').first);
    await tester.pumpAndSettle();
  }

  /// Opens the page that asks before.
  Future<void> ask() async {
    await tester.tap(_key('billing-customer-make-member'));
    await tester.pumpAndSettle();
  }

  /// Taps [key] in the page that asks, scrolled to first.
  Future<void> tap(String key) async {
    await tester.ensureVisible(_key(key));
    await tester.tap(_key(key));
    await tester.pumpAndSettle();
  }

  /// Whether the button that makes the member can be pressed.
  bool get ready => tester.widget<FilledButton>(_key('make-member-confirm')).onPressed != null;
}

void main() {
  testWidgets('a customer becomes a member from their record and is found among the members', (tester) async {
    final bench = _Bench(tester);
    await bench.open();
    await bench.ask();
    expect(find.text(_en.billingCustomerMakeMemberFinal), findsOneWidget);
    expect(_key('make-member-keep'), findsNothing, reason: 'nobody has access, so nothing is asked');
    await bench.tap('make-member-confirm');
    expect(bench.customers.keepAnswers, [null]);
    expect(bench.opened, [_id], reason: 'the page of the member opens');
    expect(bench.customers.of(bench.workspaceId).single.status, 'active');
    expect(_key('billing-customer-member-page'), findsOneWidget);
    expect(_key('billing-customer-make-member'), findsNothing);
    await bench.tap('billing-customer-member-page');
    expect(bench.opened, [_id, _id]);
  });

  for (final (what, without, functionOff, archived) in [
    ('without the right to manage customers', WorkspacePermission.manageBillingCustomers, false, false),
    ('without the right to manage members', WorkspacePermission.manageMembers, false, false),
    ('while the function is off', null, true, false),
    ('for an archived customer', null, false, true),
  ]) {
    testWidgets('it is not offered $what', (tester) async {
      final bench = _Bench(tester);
      await bench.open(without: without, functionOff: functionOff, customer: _customer(archived: archived));
      expect(_key('billing-customer-title'), findsOneWidget, reason: 'the record is open');
      expect(_key('billing-customer-make-member'), findsNothing);
    });
  }

  for (final keep in [true, false]) {
    testWidgets('the access is asked about, holds back the button and is sent as $keep', (tester) async {
      final bench = _Bench(tester);
      await bench.open(held: true);
      await bench.ask();
      expect(find.text('Mara LENZ'), findsOneWidget);
      expect(find.text(_en.billingCustomerMemberAccessMissing), findsOneWidget);
      expect(bench.ready, isFalse);
      await bench.tap(keep ? 'make-member-keep' : 'make-member-end');
      expect(find.text(_en.billingCustomerMemberAccessMissing), findsNothing);
      await bench.tap('make-member-confirm');
      expect(bench.customers.keepAnswers, [keep]);
      final grant = (await bench.access.grantsOf(bench.workspaceId, _id)).single;
      expect(grant.revokedAt, keep ? isNull : isNotNull);
      expect(bench.opened, [_id]);
    });
  }

  testWidgets('an access that came up after the page was read is asked about', (tester) async {
    final bench = _Bench(tester);
    await bench.open();
    await bench.ask();
    await bench.access.invite(bench.workspaceId, _id, 'r-late');
    await bench.tap('make-member-confirm');
    expect(find.text(_en.billingCustomerMemberAccessOpen), findsOneWidget);
    expect(find.text(_en.billingCustomerMemberAccessWaiting), findsOneWidget);
    expect(bench.ready, isFalse);
    await bench.tap('make-member-end');
    await bench.tap('make-member-confirm');
    expect(bench.opened, [_id]);
  });

  testWidgets('a record that changed is read again and asked about again', (tester) async {
    final bench = _Bench(tester);
    await bench.open(held: true);
    await bench.ask();
    await bench.tap('make-member-keep');
    bench.customers.of(bench.workspaceId)[0] = _customer(revision: 4);
    await bench.tap('make-member-confirm');
    expect(find.text(_en.billingCustomerMemberReadAgain), findsOneWidget);
    expect(bench.ready, isFalse, reason: 'the answer belongs to the record of before');
    await bench.tap('make-member-keep');
    await bench.tap('make-member-confirm');
    expect(bench.opened, [_id]);
  });

  testWidgets('a customer who is a member already is shown as one', (tester) async {
    final bench = _Bench(tester);
    await bench.open();
    await bench.ask();
    bench.customers.of(bench.workspaceId)[0] = BillingParty(
      subjectId: _id,
      revision: 1,
      status: 'active',
      draft: _customer().draft,
    );
    await bench.tap('make-member-confirm');
    expect(find.text(_en.billingCustomerMemberAlready), findsOneWidget);
    expect(_key('make-member-confirm'), findsNothing);
    expect(_key('billing-customer-member-page'), findsOneWidget);
    expect(bench.opened, isEmpty);
  });

  testWidgets('an access that cannot be read says so, sends nothing and is read again', (tester) async {
    final bench = _Bench(tester);
    await bench.open(held: true);
    bench.access.failNext = const SocketException('offline');
    await bench.ask();
    expect(bench.ready, isFalse);
    expect(_key('make-member-keep'), findsNothing);
    await bench.tap('make-member-retry');
    expect(_key('make-member-keep'), findsOneWidget);
    expect(bench.customers.keepAnswers, isEmpty);
  });

  testWidgets('a lost answer is sent again with the same request and makes one member', (tester) async {
    final bench = _Bench(tester);
    await bench.open();
    await bench.ask();
    bench.customers.loseNextAnswer = const SocketException('lost');
    await bench.tap('make-member-confirm');
    expect(_key('make-member-problem'), findsOneWidget);
    await bench.tap('make-member-confirm');
    expect(bench.customers.memberRequests.toSet(), hasLength(1));
    expect(bench.customers.memberRequests, hasLength(2));
    expect(bench.opened, [_id]);
  });

  testWidgets('a customer met once is kept first, from the page itself', (tester) async {
    final bench = _Bench(tester);
    await bench.open();
    await bench.ask();
    bench.customers.failNext = const BillingCustomerRefusal(BillingCustomerRefusalKind.metOnce);
    await bench.tap('make-member-confirm');
    expect(find.text(_en.billingCustomerMemberMetOnce), findsOneWidget);
    await bench.tap('make-member-keep-customer');
    expect(bench.customers.calls, contains('keepOneTime'));
    expect(find.text(_en.billingCustomerMemberMetOnce), findsNothing);
  });

  testWidgets('a record without a name leads to its form', (tester) async {
    final bench = _Bench(tester);
    await bench.open();
    await bench.ask();
    bench.customers.failNext = const BillingCustomerRefusal(BillingCustomerRefusalKind.nameNeeded);
    await bench.tap('make-member-confirm');
    expect(find.text(_en.billingCustomerNameNeeded), findsOneWidget);
    await bench.tap('make-member-edit');
    expect(_key('make-member-confirm'), findsNothing);
    expect(find.byType(TextField), findsWidgets, reason: 'the form of the record is open');
  });

  testWidgets('a question that is left sends nothing', (tester) async {
    final bench = _Bench(tester);
    await bench.open();
    final record = tester.element(_key('billing-customer-title'));
    final end = showCustomerBecomesMember(record, workspaceId: bench.workspaceId, customer: _customer());
    await tester.pumpAndSettle();
    await bench.tap('make-member-cancel');
    expect(await end, isNull);
    expect(bench.customers.memberRequests, isEmpty);
  });

  for (final width in [390.0, 768.0, 1440.0]) {
    testWidgets('at $width wide with larger text every part is reached', (tester) async {
      final bench = _Bench(tester);
      await bench.open(held: true, size: Size(width, 844), textScale: 1.3);
      await bench.ask();
      expect(tester.takeException(), isNull);
      await bench.tap('make-member-end');
      final confirm = tester.getRect(_key('make-member-confirm'));
      expect(confirm.left >= 0 && confirm.right <= width && confirm.bottom <= 844, isTrue);
      await bench.tap('make-member-confirm');
      expect(tester.takeException(), isNull);
      expect(bench.customers.keepAnswers, [false]);
    });
  }

  testWidgets('in the Demo Hanna Weiss becomes a member and her access ends', (tester) async {
    final fixture = DemoFixture.build();
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final opened = <String>[];
    await pumpApp(
      tester,
      _noting(opened),
      overrides: [
        ...demoOverrides(fixture),
      ],
    );
    await tester.pumpAndSettle();
    await tester.tap(_key('billing-customer-row-demo-customer-weiss').first);
    await tester.pumpAndSettle();
    final bench = _Bench(tester);
    await bench.ask();
    expect(bench.ready, isFalse);
    await bench.tap('make-member-end');
    await bench.tap('make-member-confirm');
    expect(opened, ['demo-customer-weiss']);
    final container = ProviderScope.containerOf(tester.element(find.byType(BillingCustomersScreen)));
    final members = await container.read(workspaceMembersProvider.future);
    expect(members.where((m) => m.id == 'demo-customer-weiss').single.managedName, 'Hanna WEISS');
    final grants = await container.read(billingAccessRepositoryProvider).grantsOf(demoFirstSpaceId, 'demo-customer-weiss');
    expect(grants.every((g) => g.revokedAt != null), isTrue);
  });
}

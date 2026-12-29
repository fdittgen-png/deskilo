// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Bills paid from the drawer: what the drawer says of the bill it paid, the list of the bills that wait with one press
// to record each, the choice that the money is a payment recorded by hand, the reason where neither can be done, and the
// line on the page of the purchases that leads there.
import 'package:deskilo/app/realtime_invalidations.dart' show invalidationFor;
import 'package:deskilo/app/till_wiring.dart' show tillBillsOfferedFromApp;
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/data/demo_till_drawer.dart';
import 'package:deskilo/core/demo/data/purchase_repository.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/realtime/realtime_wiring.dart' show invalidationLookupProvider;
import 'package:deskilo/features/money/domain/purchase.dart';
import 'package:deskilo/features/money/domain/till_drawer.dart';
import 'package:deskilo/features/money/presentation/till_drawer/till_bill_words.dart';
import 'package:deskilo/features/money/presentation/till_drawer/till_bills_screen.dart';
import 'package:deskilo/features/money/presentation/till_drawer/till_drawer_screen.dart';
import 'package:deskilo/features/money/providers/lease_site_names_provider.dart';
import 'package:deskilo/features/money/providers/purchase_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/money/providers/till_drawer_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
final _day = DateTime.utc(2026, 12, 12);

Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  for (var i = 0; i < 8; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await _settle(tester);
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// The bill MILK of 35.00, in [state].
PurchaseDetail _milk({PurchaseState state = PurchaseState.draft}) => PurchaseDetail(
  summary: PurchaseSummary(
    id: 'MILK',
    kind: PurchaseKind.bill,
    state: state,
    category: 'Milk',
    reference: 'MILK-0412',
    currency: 'EUR',
    grossCents: 3500,
    receivedOn: _day,
  ),
  revision: 1,
  lines: const [
    PurchaseLine(lineNo: 1, description: 'Oat milk', netCents: 3500, grossCents: 3500),
  ],
  sources: const [],
  supplierName: 'Laiterie Morel',
  dueOn: _day,
);

/// A payment of 35.00 in cash somebody recorded by hand.
final _byHand = SettlementAllocation(
  id: 'by-hand',
  isReversal: false,
  amountCents: 3500,
  method: 'cash',
  reference: '',
  paidOn: _day.add(const Duration(days: 1)),
);

/// The drawer with an open session whose bills are those of [purchases].
Future<DemoTillDrawer> _drawer(FakePurchaseRepository purchases, {bool mayPay = true}) async {
  final drawer = DemoTillDrawer()
    ..clock = (() => _day)
    ..canSeeFinances = (() => true);
  drawer.bills
    ..purchases = (() => purchases)
    ..mayPay = (() => mayPay);
  await drawer.openSession('ws-1', requestId: 'open', tillId: 'demo-till-front', floatMinor: 10000);
  return drawer;
}

/// Pays [minor] out of the drawer for the bill MILK; what the server answers of it.
Future<DrawerEntryMade> _payOut(DemoTillDrawer drawer, {int minor = 3500, String requestId = 'out'}) async {
  final session = (await drawer.tills('ws-1')).firstWhere((t) => t.id == 'demo-till-front').session!;
  return drawer.cashEntry(
    'ws-1',
    requestId: requestId,
    sessionId: session.id,
    entry: DrawerEntry(kind: 'paid_out', amountMinor: minor, reason: 'expense', purchaseDocumentId: 'MILK'),
  );
}

/// The pages of the drawer and of its bills, opened at [path].
Future<void> _open(
  WidgetTester tester,
  Size size,
  String path, {
  required DemoTillDrawer drawer,
  TillBillsRepository? bills,
  bool pays = true,
}) async {
  await pumpApp(
    tester,
    null,
    size: size,
    router: GoRouter(
      initialLocation: path,
      routes: [
        GoRoute(
          path: Routes.tillDrawer,
          builder: (_, _) => const TillDrawerScreen(workspaceId: 'ws-1', currency: 'EUR', canManage: true),
        ),
        GoRoute(path: Routes.tillBills, builder: (_, _) => const TillBillsScreen(workspaceId: 'ws-1')),
        GoRoute(
          path: '/notice',
          builder: (_, _) => const Scaffold(body: TillBillsNotice(workspaceId: 'ws-1')),
        ),
      ],
    ),
    overrides: [
      invalidationLookupProvider.overrideWithValue(invalidationFor),
      tillDrawerPortProvider.overrideWithValue(drawer),
      tillBillsRepositoryProvider.overrideWithValue(bills ?? drawer.bills),
      drawerSettingsProvider.overrideWith(
        (ref) => const DrawerSettings(blindCount: true, byDenomination: false, paidOutLimitMinor: 0),
      ),
      purchasesProvider.overrideWith((ref, id) async => [_milk().summary]),
      suppliersProvider.overrideWith((ref, id) async => const []),
      leaseSiteNamesProvider.overrideWithValue(const {}),
      tillBillsOfferedFromApp,
      enabledFeaturesSyncProvider.overrideWithValue({WorkspaceFeature.purchases, WorkspaceFeature.counterTillSessions}),
      myPermissionsProvider.overrideWithValue({
        WorkspacePermission.viewFinances,
        if (pays) WorkspacePermission.recordOutgoingPayments,
      }),
    ],
  );
  await _settle(tester);
}

/// Records a paid-out of [amount] for the bill MILK at the open drawer page.
Future<void> _enter(WidgetTester tester, String amount) async {
  await _tap(tester, 'drawer-entry-demo-till-front');
  await _tap(tester, 'drawer-entry-purchase');
  await tester.tap(find.textContaining('MILK-0412').last);
  await _settle(tester);
  await tester.enterText(_key('drawer-entry-amount'), amount);
  await tester.pump();
  await _tap(tester, 'drawer-entry-reason-expense');
  await _tap(tester, 'drawer-entry-submit');
}

/// A list whose settling the server refuses with [refusal], once.
class _Refusing implements TillBillsRepository {
  _Refusing(this.refusal, this.after);

  final PostgrestException refusal;

  /// What the list says once the refusal has come.
  final TillBillBlock? after;
  final requests = <String>[];

  @override
  Future<List<TillBillWaiting>> waiting(String workspaceId) async => [
    TillBillWaiting(
      entryId: 'e-1',
      day: _day,
      leftCents: 3500,
      currency: 'EUR',
      purchaseId: 'MILK',
      supplier: 'Laiterie Morel',
      reference: 'MILK-0412',
      block: requests.isEmpty ? null : after,
    ),
  ];

  @override
  Future<TillBillAnswer> settle(String entryId, {required String requestId}) async {
    requests.add(requestId);
    throw refusal;
  }

  @override
  Future<TillBillAnswer> link(String entryId, {required String paymentId, required String requestId}) =>
      throw UnimplementedError();
}

void main() {
  test('the answer of the drawer and the list are read as the server writes them', () {
    final made = DrawerEntryMade.fromJson(const {
      'entry_id': 'e-1',
      'kind': 'paid_out',
      'amount_minor': 4000,
      'bill': {'settled': true, 'amount_cents': 3500, 'left_cents': 500, 'payment_id': 'p-1'},
    });
    expect((made.bill?.block, made.bill?.amountCents, made.bill?.leftCents), (null, 3500, 500));
    for (final block in TillBillBlock.values) {
      expect(TillBillAnswer.fromJson({'settled': false, 'reason': block.wire}).block, block);
    }
    expect(TillBillAnswer.fromJson(const {'settled': false, 'reason': 'tomorrow'}).block, TillBillBlock.refused);
    final row = TillBillWaiting.fromJson(const {
      'entry_id': 'e-1',
      'day': '2026-12-12',
      'amount_cents': 3500,
      'left_cents': 3500,
      'currency': 'EUR',
      'purchase_id': 'MILK',
      'reference': 'MILK-0412',
      'supplier': 'Laiterie Morel',
      'block': 'paid',
      'payments': [
        {'payment_id': 'p-1', 'paid_on': '2026-12-13', 'amount_cents': 3500},
      ],
    });
    expect((row.day, row.leftCents, row.block, row.payments.single.paymentId), (_day, 3500, TillBillBlock.paid, 'p-1'));
  });

  test('every reason has words of its own', () {
    final words = {for (final block in TillBillBlock.values) tillBillBlockText(_en, block)};
    expect(words, hasLength(TillBillBlock.values.length));
  });

  for (final (label, size) in const [('phone', Size(390, 844)), ('desk', Size(1440, 900))]) {
    group('at a $label', () {
      testWidgets('the drawer says that the bill it paid is recorded, and what was too much', (tester) async {
        final purchases = FakePurchaseRepository()..addApprovedBill(_milk(), 'sup');
        await _open(tester, size, Routes.tillDrawer, drawer: await _drawer(purchases));
        await _enter(tester, '40');
        expect(find.textContaining(RegExp('35[.,]00 recorded as paid for the bill')), findsOneWidget);
        expect(find.textContaining(RegExp('5[.,]00 is more than it owed')), findsOneWidget);
        expect((await purchases.fetchPayables('ws-1')).single.obligation.remainingCents, 0);
      });

      testWidgets('a bill not approved: the reason in words, and the way to the bills that wait', (tester) async {
        final drawer = await _drawer(FakePurchaseRepository());
        await _open(tester, size, Routes.tillDrawer, drawer: drawer);
        await _enter(tester, '35');
        expect(find.byType(DrawerBillWaits), findsOneWidget);
        expect(find.text(_en.tillDrawerBillWaitsTitle), findsOneWidget);
        expect(find.text(_en.tillBillNotApproved), findsOneWidget);
        await _tap(tester, 'drawer-bill-open');
        expect(find.text(_en.tillBillsTitle), findsOneWidget);
        expect(find.text(_en.tillBillNotApproved), findsOneWidget);
        expect(_key('till-bill-record-entry-1'), findsNothing, reason: 'the reason stands there instead of the button');
      });

      testWidgets('who may not record payments is told who can, without a way there', (tester) async {
        final purchases = FakePurchaseRepository()..addApprovedBill(_milk(), 'sup');
        await _open(tester, size, Routes.tillDrawer, drawer: await _drawer(purchases, mayPay: false), pays: false);
        await _enter(tester, '35');
        expect(find.text(_en.tillBillNotAllowed), findsOneWidget);
        expect(_key('drawer-bill-open'), findsNothing);
        await _tap(tester, 'drawer-bill-close');
        expect(find.text(_en.tillBillNotAllowed), findsNothing);
        expect((await purchases.fetchPayables('ws-1')).single.obligation.remainingCents, 3500);
      });

      testWidgets('one press records a bill that was approved later, and the list is empty', (tester) async {
        final purchases = FakePurchaseRepository();
        final drawer = await _drawer(purchases);
        expect((await _payOut(drawer)).bill?.block, TillBillBlock.notApproved);
        purchases.addApprovedBill(_milk(), 'sup');
        final id = (await drawer.bills.waiting('ws-1')).single.entryId;
        await _open(tester, size, Routes.tillBills, drawer: drawer);
        expect(find.textContaining('Laiterie Morel'), findsOneWidget);
        expect(find.textContaining(RegExp('Paid from the drawer on .*35[.,]00')), findsOneWidget);
        await _tap(tester, 'till-bill-record-$id');
        expect(find.textContaining('recorded as paid for the bill'), findsOneWidget);
        expect(find.text(_en.tillBillsNone), findsOneWidget);
        expect((await purchases.fetchPayables('ws-1')).single.obligation.remainingCents, 0);
      });

      testWidgets('a bill paid by hand meanwhile: that payment is named as this money', (tester) async {
        final purchases = FakePurchaseRepository();
        final drawer = await _drawer(purchases);
        await _payOut(drawer);
        purchases.addApprovedBill(_milk(), 'sup', payments: [_byHand]);
        final id = (await drawer.bills.waiting('ws-1')).single.entryId;
        await _open(tester, size, Routes.tillBills, drawer: drawer);
        expect(find.text(_en.tillBillPaid), findsOneWidget);
        expect(_key('till-bill-record-$id'), findsNothing);
        await _tap(tester, 'till-bill-link-by-hand');
        expect(find.text(_en.tillBillsNone), findsOneWidget);
        expect((await purchases.fetchPayables('ws-1')).single.obligation.allocations, hasLength(1), reason: 'nothing is paid twice');
      });

      testWidgets('a refusal is said on the bill and the list is read again', (tester) async {
        final bills = _Refusing(
          const PostgrestException(message: 'held', code: DkCode.dkx10, details: '{"reason": "held"}'),
          TillBillBlock.held,
        );
        await _open(tester, size, Routes.tillBills, drawer: DemoTillDrawer(), bills: bills);
        await _tap(tester, 'till-bill-record-e-1');
        expect(tester.widget<Text>(_key('till-bill-problem-e-1')).data, _en.tillBillHeld);
        expect(_key('till-bill-block-e-1'), findsOneWidget);
        expect(_key('till-bill-record-e-1'), findsNothing);
      });

      testWidgets('an answer that was lost: the same press goes again under the same request', (tester) async {
        final bills = _Refusing(const PostgrestException(message: 'gone', code: '57014'), null);
        await _open(tester, size, Routes.tillBills, drawer: DemoTillDrawer(), bills: bills);
        await _tap(tester, 'till-bill-record-e-1');
        await _tap(tester, 'till-bill-record-e-1');
        expect(bills.requests, hasLength(2));
        expect(bills.requests.toSet(), hasLength(1));
      });

      testWidgets('the purchases lead to the bills that wait; to nobody who may not record payments', (tester) async {
        final drawer = await _drawer(FakePurchaseRepository());
        await _payOut(drawer);
        await _open(tester, size, '/notice', drawer: drawer);
        await _tap(tester, 'till-bills-notice');
        expect(find.text(_en.tillBillsTitle), findsOneWidget);
      });
    });
  }

  testWidgets('without the right, or while no bill waits, the purchases say nothing of the drawer', (tester) async {
    final drawer = await _drawer(FakePurchaseRepository());
    await _open(tester, const Size(390, 844), '/notice', drawer: drawer);
    expect(_key('till-bills-notice'), findsNothing);
  });

  testWidgets('who may not record payments sees no line about bills that wait', (tester) async {
    final drawer = await _drawer(FakePurchaseRepository());
    await _payOut(drawer);
    await _open(tester, const Size(390, 844), '/notice', drawer: drawer, pays: false);
    expect(_key('till-bills-notice'), findsNothing);
  });

  test('the Demo records a bill once for one request, and a payment taken back waits again', () async {
    final purchases = FakePurchaseRepository();
    final drawer = await _drawer(purchases);
    await _payOut(drawer);
    purchases.addApprovedBill(_milk(), 'sup');
    final id = (await drawer.bills.waiting('ws-1')).single.entryId;
    await drawer.bills.settle(id, requestId: 'r-1');
    await drawer.bills.settle(id, requestId: 'r-1');
    final bill = (await purchases.fetchPayables('ws-1')).single.obligation;
    expect(bill.allocations, hasLength(1));
    await expectLater(drawer.bills.settle(id, requestId: 'r-2'), throwsA(isA<PostgrestException>()));
    await purchases.reverseAllocation('ws-1', allocationId: bill.allocations.single.id, revision: bill.revision, reason: 'wrong', requestId: 'r-3');
    expect((await drawer.bills.waiting('ws-1')).single.block, isNull);
  });
}

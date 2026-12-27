// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What "New invoice" opens: the itemised invoice first, then the bill of a member's month, each only where the business
// can use it, and at once where only one is possible.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/data/fake_billing_customers.dart';
import 'package:deskilo/core/features/enabled_feature_keys.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/money/domain/billing_customer.dart';
import 'package:deskilo/features/money/domain/invoice_queries.dart';
import 'package:deskilo/features/money/presentation/widgets/new_invoice_choice.dart';
import 'package:deskilo/features/money/providers/billing_customer_names.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:deskilo_invoice_model/deskilo_invoice_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';
import '../../helpers/replacing_overrides.dart';

final _en = AppLocalizationsEn();

Member _member(String id, {bool kiosk = false, MemberStatus status = MemberStatus.active}) =>
    Member(id: id, workspaceId: 'ws-1', userId: 'u-$id', isAdmin: false, isOwner: false, status: status, isKiosk: kiosk);

/// Taps "New" in a business with [members] beside the person signed in.
Future<void> _new(
  WidgetTester tester, {
  bool itemised = true,
  List<Member> members = const [],
  bool unreadable = false,
  void Function(FakeBillingCustomerRepository customers)? seed,
  DemoMoney? money,
}) async {
  final customers = FakeBillingCustomerRepository();
  seed?.call(customers);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: Consumer(
            builder: (context, ref, _) {
              final me = ref.watch(myMemberProvider);
              ref.watch(currentWorkspaceProvider);
              return TextButton(onPressed: me.hasValue ? () => NewInvoiceOpener(ref).open(context) : null, child: const Text('go'));
            },
          ),
        ),
      ),
      GoRoute(path: Routes.invoicingStandaloneNew, builder: (_, _) => const Text('itemised invoice')),
    ],
  );
  addTearDown(router.dispose);
  await pumpApp(
    tester,
    null,
    router: router,
    size: const Size(390, 844),
    overrides: replacingOverrides(standardTestOverrides(money: money), [
      enabledFeatureKeysProvider.overrideWithValue({if (itemised) 'standaloneInvoicing'}),
      billingCustomersReadableProvider.overrideWithValue(true),
      billingCustomerRepositoryProvider.overrideWithValue(customers),
      workspaceMembersProvider.overrideWith((ref) async {
        if (unreadable) throw StateError('unreached');
        return [(await ref.watch(myMemberProvider.future))!, ...members];
      }),
    ]),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('go'));
  await tester.pumpAndSettle();
}

final _choice = find.byType(NewInvoiceChoice);

/// A business where somebody who left still owes a month.
class _LeftOwes extends DemoMoney {
  @override
  DemoInvoiceQueries get invoiceQueries => _queries;
  late final _queries = _LeftMonths(this);
}

/// The bills of [_LeftOwes].
class _LeftMonths extends DemoInvoiceQueries {
  // ignore: use_super_parameters
  _LeftMonths(DemoMoney money) : super(money);

  @override
  Future<MonthPreviews> previewMonth({
    required String workspaceId,
    required String period,
    required List<String> memberIds,
  }) async => (
    bills: const <String, InvoicePreview>{},
    failed: const <String>{},
    left: const [(memberId: 'm-gone', name: 'Anna Berg', until: null, kind: InvoiceKind.full, bill: null)],
  );
}
final _month = find.byKey(const ValueKey('invoice-member-dropdown'));

void main() {
  testWidgets('with a member to bill, goods or services stand first, then the month', (tester) async {
    await _new(tester, members: [_member('m-2')]);
    final goods = find.text(_en.invoiceNewGoodsOrServices);
    final month = find.text(_en.invoiceNewMemberMonth);
    expect(tester.getTopLeft(goods).dy, lessThan(tester.getTopLeft(month).dy));
    await tester.tap(goods);
    await tester.pumpAndSettle();
    expect(find.text('itemised invoice'), findsOneWidget);
  });

  testWidgets("the month opens the bill of a member's month", (tester) async {
    await _new(tester, members: [_member('m-2')]);
    await tester.tap(find.text(_en.invoiceNewMemberMonth));
    await tester.pumpAndSettle();
    expect(_month, findsOneWidget);
  });

  testWidgets('with nobody to bill a month, the itemised invoice opens at once', (tester) async {
    await _new(
      tester,
      members: [_member('m-shop'), _member('m-kiosk', kiosk: true), _member('m-gone', status: MemberStatus.exited)],
      seed: (c) => c.seed('ws-1', const BillingParty(subjectId: 'm-shop', revision: 1, draft: BillingPartyDraft(company: 'Shop'))),
    );
    expect(_choice, findsNothing);
    expect(find.text('itemised invoice'), findsOneWidget);
  });

  testWidgets('with nobody but somebody who left and still owes a month, the month is offered', (tester) async {
    await _new(tester, money: _LeftOwes(), members: [_member('m-gone', status: MemberStatus.exited)]);
    expect(_choice, findsOneWidget);
  });

  testWidgets('a member with a billing identity still has months to bill', (tester) async {
    await _new(
      tester,
      members: [_member('m-2')],
      seed: (c) => c.seed('ws-1', const BillingParty(subjectId: 'm-2', revision: 1, status: 'active', draft: BillingPartyDraft(company: 'Flo Ltd'))),
    );
    expect(_choice, findsOneWidget);
  });

  testWidgets('without the itemised invoice the month opens at once', (tester) async {
    await _new(tester, itemised: false, members: [_member('m-2')]);
    expect(_choice, findsNothing);
    expect(_month, findsOneWidget);
  });

  testWidgets('when the members cannot be read, both stay offered', (tester) async {
    await _new(tester, unreadable: true);
    expect(_choice, findsOneWidget);
  });
}

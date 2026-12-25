// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4557 — an account holding a billing access pays the open standalone invoices of its customer online from the
// customer's card in Me › Finances, through the same flow as a member's own: one checkout of what they still owe, for
// the customer, under one request id. On a phone (390) and at a desk (1440): the checkout opens; a refusal of the
// business (DKC02) is said in its words and nothing is ordered; a lost answer is tried again as the same request; and
// once the access is revoked the card is gone on the next read.
import 'package:deskilo/core/backend/operation_context.dart' show WorkspaceTarget;
import 'package:deskilo/core/demo/data/account_activity_repository.dart';
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/features/money/application/finance_selection_commands.dart';
import 'package:deskilo/features/money/domain/finance_overview.dart';
import 'package:deskilo/features/money/domain/payment_claims.dart';
import 'package:deskilo/features/money/domain/payment_gateway_repository.dart';
import 'package:deskilo/features/money/domain/payment_provider.dart';
import 'package:deskilo/features/money/presentation/screens/my_finances_screen.dart';
import 'package:deskilo/features/money/providers/finance_overview_provider.dart';
import 'package:deskilo/features/money/providers/finance_selection_provider.dart';
import 'package:deskilo/features/money/providers/payment_approval_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();
const _subject = 'subject-lindner-111111';
const _pay = 'billed-pay-inst-1:ws-1-$_subject';

const _sizes = <String, Size>{
  'phone 390': Size(390, 844),
  'desk 1440': Size(1440, 900),
};

FinanceInvoice _row(String id, int total) => FinanceInvoice(
  id: id,
  workspaceId: 'ws-1',
  workspaceName: 'Kessler Conseil',
  installationId: 'inst-1',
  number: 'K-$id',
  issuedAt: DateTime.utc(2026, 11),
  dueOn: DateTime.utc(2026, 12, 20),
  totalCents: total,
  paidCents: 0,
  currency: 'EUR',
  state: FinanceState.open,
  stillDueCents: total,
  payable: true,
  timezone: 'Europe/Paris',
  financialSubjectId: _subject,
  billingOnly: true,
);

/// The Demo gateway, refusing every claim as the business does for an account without the customer's access.
class _Refusing extends DemoPaymentGateway {
  // ignore: use_super_parameters -- the Demo's parameter is private (`_m`): a super parameter cannot name it
  _Refusing(DemoMoney money) : super(money);
  int asked = 0;

  @override
  Future<PaymentOrderStart> createClaimOrder({
    required PaymentProvider provider,
    required String workspaceId,
    required String memberId,
    required String currencyCode,
    required InvoiceClaim claim,
    String? requestId,
  }) async {
    asked += 1;
    throw const ClaimRefused(ClaimRefusal.notYours);
  }
}

void main() {
  for (final MapEntry(key: label, value: size) in _sizes.entries) {
    group('paying online from the card, $label', () {
      late List<Uri> approved;
      late List<String> orderedFor;
      late FakeAccountActivityRepository activity;

      /// What the card's button says: what is paid at the desk; on a phone, read where others can see it, only the verb.
      final verb = size.width < 840 ? _en.meNeedsVerbPay : _en.financesPayAmount('€150.00');

      Future<DemoMoney> pump(WidgetTester tester, {PaymentGatewayRepository? gateway}) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        approved = [];
        orderedFor = [];
        final money = DemoMoney()
          ..paymentProviders = [PaymentProvider.stripe]
          ..paymentApprovalUrl = Uri.parse('https://checkout.example/session');
        activity = FakeAccountActivityRepository()
          ..financeOverview = FinanceOverview(billed: [_row('a', 12000), _row('b', 3000)]);
        await pumpApp(
          tester,
          const MyFinancesScreen(),
          overrides: [
            ...standardTestOverrides(accountActivity: activity, money: money),
            financeBilledEntryProvider.overrideWithValue(
              (WorkspaceTarget target, {required subjectId, required businessName, required currency}) async {
                orderedFor.add(subjectId);
                return FinanceCommandTarget(
                  target: target, memberId: subjectId, currency: currency, businessName: businessName,
                  commands: money.accountCommands, gateway: gateway ?? money.paymentGateway,
                  isCurrent: () => true, release: () {}, open: () async => false);
              },
            ),
            paymentApprovalProvider.overrideWithValue((context, url) async => approved.add(url)),
          ],
        );
        await tester.pumpAndSettle();
        return money;
      }

      Future<void> pay(WidgetTester tester) async {
        final button = find.byKey(const ValueKey(_pay));
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        // at every width the amount is named before anything is ordered
        final send = find.byKey(const ValueKey('finances-confirm-send'));
        expect(find.descendant(of: send, matching: find.text(_en.financesPayAmount('€150.00'))), findsOneWidget);
        await tester.tap(send);
        await tester.pumpAndSettle();
      }

      testWidgets('one checkout of what the open invoices owe, for the customer', (tester) async {
        final money = await pump(tester);
        expect(find.descendant(of: find.byKey(const ValueKey(_pay)), matching: find.text(verb)), findsOneWidget);
        await pay(tester);
        expect(approved, hasLength(1));
        expect(orderedFor, [_subject]);
        expect(money.paymentGateway.requestIds, hasLength(1));
      });

      testWidgets('a refusal of the business is said in its words and nothing is ordered', (tester) async {
        final money = DemoMoney();
        final refusing = _Refusing(money);
        await pump(tester, gateway: refusing);
        await pay(tester);
        expect(refusing.asked, 1);
        expect(find.text(_en.claimRefusedNotYours), findsOneWidget);
        expect(approved, isEmpty);
      });

      testWidgets('a lost answer is tried again as the same request: one checkout', (tester) async {
        final money = await pump(tester);
        money.paymentGateway.loseNextAnswer = true;
        await pay(tester);
        await pay(tester);
        final ids = money.paymentGateway.requestIds;
        expect(ids, hasLength(2));
        expect(ids.last, ids.first, reason: 'the retry is the same request');
        expect(approved, hasLength(1));
      });

      testWidgets('once the access is revoked, the next read has no card and nothing to pay', (tester) async {
        await pump(tester);
        expect(find.byKey(const ValueKey(_pay)), findsOneWidget);
        activity.financeOverview = const FinanceOverview();
        ProviderScope.containerOf(tester.element(find.byType(MyFinancesScreen))).invalidate(financeOverviewProvider);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey(_pay)), findsNothing);
        expect(find.byKey(const ValueKey('billed-section')), findsNothing);
      });
    });
  }
}

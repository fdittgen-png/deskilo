// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2591 — the last groups of the money boundary are ports of their own:
// dunning, billing rules, document numbering, member-account commands,
// online payments and e-invoice transmission. A consumer is built with a
// fake of its one port; the composed repository hands every call to the
// port it was given; and the demo answers every port with its own adapter
// over one space's store.
import 'package:deskilo/core/demo/data/demo_money.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/seed/demo_second_space_seed.dart';
import 'package:deskilo/core/failure/app_failure.dart';
import 'package:deskilo/features/money/application/record_payment.dart';
import 'package:deskilo/features/money/application/save_dunning_rules.dart';
import 'package:deskilo/features/money/domain/dunning.dart';
import 'package:deskilo/features/money/domain/dunning_repository.dart';
import 'package:deskilo/features/money/domain/member_account_commands.dart';
import 'package:deskilo/features/money/domain/payment_claims.dart';
import 'package:deskilo/features/money/domain/payment_intent.dart';
import 'package:deskilo/features/money/domain/payment_method.dart';
import 'package:deskilo/features/money/providers/money_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

/// Answers only what the tests below ask; every other member throws, so a
/// consumer that reaches past its port fails loudly.
class _Dunning implements DunningRepository {
  final calls = <String>[];

  @override
  Future<DunningRules> fetchDunningRules(String workspaceId) async {
    calls.add('rules:$workspaceId');
    return DunningRules.defaults;
  }

  @override
  Future<void> setDunningRules(String workspaceId, DunningRules rules) async =>
      calls.add('set:$workspaceId');

  @override
  Future<Map<String, String>> fetchDunningHolds(String workspaceId) =>
      throw UnimplementedError();

  @override
  Future<int> sweepPaymentReminders(String workspaceId) =>
      throw UnimplementedError();

  @override
  Future<void> placeDunningHold(
    String invoiceId, {
    required String reason,
    String note = '',
  }) => throw UnimplementedError();

  @override
  Future<void> releaseDunningHold(String invoiceId) =>
      throw UnimplementedError();
}

class _AccountCommands implements MemberAccountCommands {
  final calls = <String>[];

  @override
  Future<String> recordPayment({
    required String workspaceId,
    required String memberId,
    required int amountCents,
    String note = '',
    PaymentMethod? method,
    DateTime? paidOn,
    String? period,
  }) async {
    calls.add('pay:$workspaceId:$memberId:$amountCents');
    return 'event-1';
  }

  @override
  Future<String> declareInvoicesPaid({
    required String workspaceId,
    required String memberId,
    required InvoiceClaim claim,
  }) async {
    calls.add('declare:${claim.invoiceIds.join(',')}');
    return 'event-2';
  }

  @override
  Future<void> withdrawPaymentClaim({
    required String workspaceId,
    required String paymentId,
  }) async => calls.add('withdraw:$paymentId');

  @override
  Future<void> withdrawPaymentDeclaration({
    required String workspaceId,
    required String eventId,
  }) async => calls.add('take back:$eventId');

  @override
  Future<void> recordServiceCharge({
    required String workspaceId,
    required String subjectMemberId,
    required String serviceId,
    required int quantity,
    String? period,
  }) => throw UnimplementedError();

  @override
  Future<String> buyPackage(String workspaceId, String packageId) =>
      throw UnimplementedError();

  @override
  Future<String> requestUsageCorrection(
    String recordId, {
    String reason = '',
  }) => throw UnimplementedError();

  @override
  Future<String> requestUsageRecordDelete(
    String recordId, {
    String reason = '',
  }) => throw UnimplementedError();
}

void main() {
  test('saving the dunning policy needs the dunning port alone', () async {
    final dunning = _Dunning();
    await SaveDunningRules(dunning).save('w1', DunningRules.defaults);
    expect(dunning.calls, ['set:w1']);
  });

  test('recording a payment needs the account commands alone', () async {
    final commands = _AccountCommands();
    final outcome = await Payments(commands).record(
      workspaceId: 'w1',
      memberId: 'm1',
      amountCents: 1200,
      paidOn: DateTime(2026, 8, 3),
    );
    expect(outcome, isA<CommandDone<PaymentRecorded>>());
    expect(commands.calls, ['pay:w1:m1:1200']);
  });

  group('the demo adapters', () {
    test('read and write the one store the facade reads', () async {
      final money = DemoMoney();
      const rules = DunningRules(levels: 2, betweenDays: 10);
      await money.dunning.setDunningRules('ws-1', rules);
      expect(await money.dunning.fetchDunningRules('ws-1'), same(rules));

      await money.dunning.placeDunningHold('inv-1', reason: 'dispute');
      expect(await money.dunning.fetchDunningHolds('ws-1'), {'inv-1': 'dispute'});

      expect(
        await money.billing.fetchBillingRules('ws-1'),
        same(money.billingRules),
      );
      expect(
        await money.numbering.previewDocumentNumber('ws-1', 'invoice'),
        await money.numbering.previewDocumentNumber('ws-1', 'invoice'),
      );

      await money.accountCommands.recordPayment(
        workspaceId: 'ws-1',
        memberId: 'member-1',
        amountCents: 700,
      );
      expect(money.recordedPayments.single.amountCents, 700);
      expect(money.ledger, isEmpty, reason: 'a payment is only recorded');

      money.paymentIntents.add(
        PaymentIntent(
          id: 'pi-1',
          memberId: 'member-1',
          provider: 'paypal',
          orderId: 'order-1',
          period: '2026-08',
          amountCents: 700,
          status: 'created',
          createdAt: DateTime.utc(2026, 8),
        ),
      );
      expect(
        await money.paymentGateway.fetchPaymentIntents('ws-1'),
        money.paymentIntents,
      );
      expect(
        await money.eInvoices.fetchEInvoiceGateway('ws-1'),
        same(money.einvoiceGateway),
      );
    });

    test('each space answers every money port with its own adapter', () async {
      final fixture = DemoFixture.build();
      final container = ProviderContainer(overrides: demoOverrides(fixture));
      addTearDown(container.dispose);
      container.listen(currentWorkspaceProvider, (_, _) {});
      await container.read(currentWorkspaceProvider.future);

      void expectSpace(DemoMoney money) {
        expect(
          container.read(invoiceQueriesProvider),
          isA<DemoInvoiceQueries>(),
        );
        expect(container.read(dunningRepositoryProvider), same(money.dunning));
        expect(container.read(dunningRepositoryProvider), isA<DemoDunning>());
        expect(
          container.read(billingRulesRepositoryProvider),
          isA<DemoBillingRules>(),
        );
        expect(
          container.read(documentNumberingProvider),
          isA<DemoDocumentNumbering>(),
        );
        expect(
          container.read(memberAccountCommandsProvider),
          isA<DemoMemberAccountCommands>(),
        );
        expect(
          container.read(paymentGatewayRepositoryProvider),
          same(money.paymentGateway),
        );
        expect(
          container.read(paymentGatewayRepositoryProvider),
          isA<DemoPaymentGateway>(),
        );
        expect(
          container.read(eInvoiceTransmissionsProvider),
          isA<DemoEInvoiceTransmissions>(),
        );
        expect(
          container.read(invoiceQueriesProvider),
          same(money.invoiceQueries),
        );
      }

      expectSpace(fixture.money);
      container
          .read(activeWorkspaceIdProvider.notifier)
          .activate(demoSecondSpaceId);
      await container.read(currentWorkspaceProvider.future);
      expectSpace(fixture.secondSpace.money);
    });
  });
}

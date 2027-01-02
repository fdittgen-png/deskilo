// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4718 -- the money ports of the space the scope is looking at: each has its own demo adapter over that space's one
// in-memory store (#2591), and the HMRC port London holds (#2470).
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../data/demo_money.dart';
import '../data/demo_sessions.dart';
import '../data/money/demo_charge_bills.dart';
import '../data/money/demo_credit_moves.dart';
import '../data/money/demo_deliveries_domain.dart' show creditNoteGoodsPortProvider, goodsWithCustomerPortProvider;
import '../data/money/demo_goods_delivery.dart';
import '../data/money/demo_invoice_goods_catalogue.dart';
import '../data/money/demo_payments_left_open.dart';
import '../data/money/demo_settlement_reviews.dart';
import '../data/money/demo_small_business_turnover.dart';
import '../demo_fixture.dart';
import '../seed/demo_deposit_outcomes.dart' show demoKeptDepositKey;
import 'demo_late_deposits.dart';
import 'demo_routing_features.dart';
import 'demo_space_stock_kit.dart';
import 'demo_withdrawals.dart';

/// The money ports of the space [money] answers for, the goods ones over [stocks]' ledger and the rooms it hires out at
/// its [roomRates].
List<Override> demoMoneyPortOverrides(
  DemoMoney Function(Ref ref) money,
  DemoStocks stocks,
  DemoRoomRates roomRates,
) => [
  memberAccountQueriesProvider.overrideWith((ref) => money(ref).accountQueries),
  memberAccountCommandsProvider.overrideWith(
    (ref) => money(ref).accountCommands,
  ),
  creditMoveRepositoryProvider.overrideWith(
    (ref) => DemoCreditMoves(money(ref)),
  ),
  reportTemplateRepositoryProvider.overrideWith(
    (ref) => money(ref).reportTemplates,
  ),
  invoiceCommandsProvider.overrideWith((ref) => money(ref).invoiceCommands),
  // #4165, #4433: sells from the goods ledger; #4561: delivers goods apart; #4715: freezes the terms a draft names
  standaloneInvoiceCommandsProvider.overrideWith(
    (ref) => demoDeliveringCommands(
      money(ref),
      stocks.of(ref).ledger,
      () => ref.read(goodsOnDeliveryProvider),
      (w, id, c) async =>
          (await ref.read(paymentTermProfileRepositoryProvider).profiles(w))
              .where((p) => p.id == id)
              .firstOrNull
              ?.snapshotTerms(c),
    ),
  ),
  demoGoodsDeliveryPort(money, (ref) => stocks.of(ref).ledger),
  creditNoteGoodsPortProvider.overrideWith((ref) => stocks.of(ref).creditedGoods),
  goodsWithCustomerPortProvider.overrideWith((ref) => stocks.of(ref).goodsKept),
  invoiceGoodsCatalogueProvider.overrideWith(
    (ref) => DemoInvoiceGoodsCatalogue(stocks.of(ref).ledger),
  ),
  // #4510
  invoiceServiceCatalogueProvider.overrideWith(
    (ref) => ServiceItemCatalogue(
      money(ref).commercialTerms.fetchServices,
      saleUnitOf: (ws, id) async =>
          (await stocks.of(ref).config.item(ws, id))?.ownSale?.unit,
    ),
  ),
  taxReportingRepositoryProvider.overrideWith((ref) => money(ref).taxReporting),
  commercialTermsProvider.overrideWith((ref) => money(ref).commercialTerms),
  // #3630, #3631, #3632
  ...demoSessionOverrides(
    money,
    (ref) => ref.read(currentWorkspaceProvider).value?.timezone,
    // #3637 -- a kept deposit is treated as the business's settings say, a choice on the services page applying at once
    (ref, ws) async => '${(await ref.read(settingsSourceProvider).load(ws)).effective[demoKeptDepositKey] ?? ''}',
    roomRates,
  ),
  // #3637 -- the deposits paid after their hold ended
  lateDepositPortProvider.overrideWith((ref) => DemoLateDeposits.of(money(ref))),
  // which bill takes a charge, by the same rules as the server
  chargeBillPortProvider.overrideWith((ref) => DemoChargeBills(money(ref))),
  // no pass is sold online in the Demo
  withdrawalPortProvider.overrideWith((ref, workspace) => const DemoWithdrawals()),
  expenseRepositoryProvider.overrideWith((ref) => money(ref).expenses..rights = () => _rightsOf(ref)),
  dunningRepositoryProvider.overrideWith((ref) => money(ref).dunning),
  smallBusinessTurnoverReaderProvider.overrideWith((ref) => DemoSmallBusinessTurnover.of(money(ref))),
  billingRulesRepositoryProvider.overrideWith((ref) => money(ref).billing),
  documentNumberingProvider.overrideWith((ref) => money(ref).numbering),
  paymentsLeftOpenReaderProvider.overrideWith((ref) => DemoPaymentsLeftOpen(money(ref), () => _rightsOf(ref))),
  paymentGatewayRepositoryProvider.overrideWith(
    (ref) => money(ref).paymentGateway,
  ),
  // #3510 — one settlement report waits for review in the Demo.
  settlementReviewsRepositoryProvider.overrideWith(
    (ref) => DemoSettlementReviews(),
  ),
  eInvoiceTransmissionsProvider.overrideWith((ref) => money(ref).eInvoices),
  // #2365
  accountingSourceQueriesProvider.overrideWith(
    (ref) => money(ref).accountingSource,
  ),
];

/// The rights of the person looking, by name. Their membership and the space are waited for, so that a read asked before
/// they answered is not taken for one without rights.
Future<Set<String>> _rightsOf(Ref ref) async {
  await ref.read(myMemberProvider.future);
  await ref.read(currentWorkspaceProvider.future);
  return {for (final p in ref.read(myPermissionsProvider)) p.wireName};
}

/// #2470 — the HMRC port is the Demo's: nothing leaves the process, so the browser's fraud-prevention values are
/// synthetic too and the journey is the same on every build. London holds it, and is built when it is first read.
List<Override> demoHmrcOverrides(DemoFixture fixture) => [
  hmrcRepositoryProvider.overrideWith((ref) => fixture.london.hmrc),
  hmrcClientValuesProvider.overrideWith(
    (ref) async => const HmrcClientValues(
      browserJsUserAgent: 'Demo browser',
      deviceId: 'demo-device',
      timezone: 'UTC+00:00',
      screens: 'width=1280&height=800&scaling-factor=1&colour-depth=24',
      windowSize: 'width=1280&height=720',
      doNotTrack: false,
    ),
  ),
];

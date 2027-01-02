// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 — each space's till: its own counter, its own numbers (#4185: the reference business opens its book with a cash
// sale and a sale whose card answer was lost). The till's ports: its sales, its drawer (following the business's
// settings and the person's rights) and its offline sales. #4718: its own unit.
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:meta/meta.dart' show visibleForTesting;

import '../../settings/settings.dart' show SettingScope, SettingVersion;
import '../data/demo_goods_to_count.dart';
import '../data/demo_money.dart';
import '../data/demo_till.dart';
import '../data/demo_till_card_weekend.dart' show seedDemoCardWeekend;
import '../data/demo_till_drawer.dart';
import '../data/demo_till_saturday.dart' show seedDemoSaturday;
import '../data/demo_till_second_person.dart';
import '../data/demo_tse_connection.dart';
import '../data/demo_tse_counter.dart';
import '../data/demo_tse_signer.dart';
import '../data/event_repository.dart' show FakeEventRepository;
import '../data/till/demo_till_commissioning.dart';
import '../data/till/demo_till_sales_left_out.dart';
import '../demo_fixture.dart';
import '../demo_space_pick.dart';
import 'demo_bank_entry_facts.dart' show demoOpenPurchases;
import 'demo_decision_facts.dart' show demoDecisionFacts;
import 'demo_routing_features.dart';
import 'demo_space_routing_rules.dart';
import 'demo_space_stock_kit.dart' show DemoStocks;
import 'demo_viewer.dart';

/// #5230 -- the setting that holds a business's declaration of a fiscal register obligation.
const _fiscalObligationKey = 'counter.fiscal_obligation';

/// #5230 -- each Demo business declares the case its till runs under, no fiscal register obligation, as its own
/// setting value: the settings editor and the readiness read this one value (the registry default stays the cautious
/// one, `register_required`).
final List<SettingVersion> _declarationSeed = [
  for (final key in DemoSpaceKey.values)
    SettingVersion(
      scope: SettingScope.workspace,
      workspaceId: key.id,
      key: _fiscalObligationKey,
      value: 'none',
      validFrom: 'v1',
    ),
];

/// Three businesses of the Demo want a second person at the till: above a difference of 10.00, and above 50.00 given
/// back, 5.00 in Leipzig, whose till sells mugs.
final List<SettingVersion> _secondPersonSeed = [
  for (final (space, refundMinor) in const [
    (DemoSpaceKey.home, 5000),
    (DemoSpaceKey.leipzig, 500),
    (DemoSpaceKey.shop, 5000),
  ])
    for (final (key, value) in [
      ('counter.refund_second_person', 'above'),
      ('counter.refund_second_person_limit_minor', refundMinor),
      ('counter.difference_second_person', 'above'),
      ('counter.difference_second_person_limit_minor', 1000),
    ])
      SettingVersion(
        scope: SettingScope.workspace,
        workspaceId: space.id,
        key: key,
        value: value,
        validFrom: 'v1',
      ),
];

/// The Demo business that sells coffee at its till takes meal vouchers.
final List<SettingVersion> _mealVoucherSeed = [
  SettingVersion(
    scope: SettingScope.workspace,
    workspaceId: DemoSpaceKey.home.id,
    key: 'counter.meal_vouchers',
    value: true,
    validFrom: 'v1',
  ),
];

/// Every setting value about the till that the Demo starts with.
final List<SettingVersion> demoTillSettingSeed = [..._declarationSeed, ..._secondPersonSeed, ..._mealVoucherSeed];

/// The tills of a Demo session, one per business, each over its own drawer. They belong to the session's fixture, so an
/// open shift, its sales and its cash stand whoever the visitor looks as; a Demo started over has tills of its own.
class DemoTills {
  DemoTills._(DemoFixture fixture)
    : _tills = demoTills(fixture, demoSpacesOf((key) => DemoTillDrawer(currency: key.currency)));

  /// The one [DemoTills] of [fixture], whichever container asks.
  factory DemoTills.on(DemoFixture fixture) => _byFixture[fixture] ??= DemoTills._(fixture);

  /// Kept beside the fixture and not in it: the fixture knows no routing.
  static final _byFixture = Expando<DemoTills>('demo tills');

  final DemoSpaces<DemoTill> _tills;

  /// Hands [money], the money of the business [key], its till: the return, the books and the figures read it there. The till
  /// reads there what the services with a key of their own cost.
  void join(DemoSpaceKey key, DemoMoney money) {
    money.till = () => _tills.at(key).figures;
    final till = _tills.at(key);
    till.madePrice = (id) {
      final made = money.services.where((s) => s.id == id && s.atTill && s.active).firstOrNull;
      final day = till.clock?.call();
      return day != null && (made?.promotion.runsOn(day) ?? false) ? made!.promotion.priceCents : made?.priceCents;
    };
  }

  /// The till of the open business as [ref]'s container looks at it. Whatever a sale or its drawer asks of the person
  /// and the settings is handed over again each time: any port of the till may be the first a container reads.
  DemoTill of(Ref ref) {
    final viewer = DemoViewer.of(ref);
    final source = ref.read(settingsSourceProvider);
    final till = demoPickSpace(ref, _tills)
      // #5230 -- the readiness reads the declaration the business's settings hold, as the server does
      ..declaration = ((ws) async =>
          '${(await source.load(ws)).effective[_fiscalObligationKey] ?? 'register_required'}')
      ..mealVouchers = (() => viewer.settings?.read<bool>('counter.meal_vouchers') ?? false);
    // #4367 -- the till's own drawer (the till seeds it) follows the business's settings and the person's rights
    till.drawer!
      ..rules = (() => switch (viewer.settings) {
        final settings? => demoDrawerSettingsOf(settings),
        null => demoUnsetDrawerSettings,
      })
      ..canSeeFinances = (() => viewer.permissions.contains(WorkspacePermission.viewFinances))
      ..canRecordOutgoing = (() => viewer.permissions.contains(WorkspacePermission.recordOutgoingPayments))
      ..bills.mayPay = (() => viewer.permissions.contains(WorkspacePermission.recordOutgoingPayments))
      ..me = (() => viewer.memberId ?? 'demo-member')
      ..second.me = (() => viewer.memberId ?? 'demo-member')
      ..second.countPin = till.demoCountPin
      ..second.facts = ((ws) => demoDecisionFacts(ref, ws))
      ..second.rule = ((action) => switch (viewer.settings) {
        final settings? => demoSecondPersonRuleOf(settings, action),
        null => (mode: 'off', limitMinor: 0),
      })
      ..second.record = ((actor, payload) => _activityLog(ref)?.recordSoleDecision(actor, payload))
      ..second.log = (() => switch (_activityLog(ref)) {
        final log? => demoDecidedAloneAtTill(log),
        null => const [],
      });
    return till;
  }

  /// The activity log of the open business, read when an entry is written or looked for and not with the till; null once
  /// the container is gone.
  static FakeEventRepository? _activityLog(Ref ref) => switch (ref.mounted ? ref.read(eventRepositoryProvider) : null) {
    final FakeEventRepository log => log,
    _ => null,
  };
}

/// The till ports of the space being looked at.
List<Override> demoTillOverrides(DemoTills tills, DemoStocks stocks, DemoFixture fixture) => [
  // #4811 -- a sale's goods leave the business's own stock ledger (the till checks the ledger is its business's)
  tillPortProvider.overrideWith((ref) {
    final stock = stocks.of(ref);
    return tills.of(ref)
      ..goods = (() => stock.ledger)
      ..countsFrom(demoCountIds(stock.reversals, () => stock.ledger.tillPlace?.id));
  }),
  counterBookPortProvider.overrideWith((ref) => tills.of(ref)),
  counterHangingPortProvider.overrideWith((ref) => tills.of(ref).hanging),
  goodsToCountPortProvider.overrideWith((ref) {
    final till = tills.of(ref);
    final stock = stocks.of(ref);
    return DemoGoodsToCount(
      store: () => till.shortGoods,
      place: () => stock.ledger.tillPlace,
      counts: demoCountIds(stock.reversals, () => stock.ledger.tillPlace?.id),
    );
  }),
  tillSalesLeftOutReaderProvider.overrideWith((ref) {
    final till = tills.of(ref);
    return DemoTillSalesCounts(
      DemoTillSalesLeftOut(
        receipts: (ws) async => (await till.book(ws)).receipts,
        siteOfTill: (ws, id) async => (await till.drawer!.tills(ws)).where((t) => t.id == id).firstOrNull?.siteId,
        defaultSite: () async => (await ref.read(sitesProvider.future)).where((s) => s.isDefault).firstOrNull?.id,
        dayOf: ref.read(invoicingBusinessProvider).dayOf,
      ),
      till.figures,
    );
  }),
  // the cash of a drawer pays the bills of the business whose drawer it is
  tillDrawerPortProvider.overrideWith((ref) {
    final purchases = demoOpenPurchases(ref, fixture);
    return tills.of(ref).drawer!..bills.purchases = (() => purchases);
  }),
  tillBillsRepositoryProvider.overrideWith((ref) {
    final purchases = demoOpenPurchases(ref, fixture);
    return tills.of(ref).drawer!.bills..purchases = (() => purchases);
  }),
  tillSecondPersonPortProvider.overrideWith((ref) => tills.of(ref).drawer!.second),
  tillOfflinePortProvider.overrideWith((ref) => tills.of(ref)),
  // #4369 -- the German TSE, kept in memory
  tseConnectionPortProvider.overrideWithValue(DemoTseConnection()),
  dsfinvkPortProvider.overrideWithValue(DemoDsfinvk()), // #4370
  // #4932 -- the owner's commissioning acts, kept in memory
  tillCommissioningPortProvider.overrideWithValue(DemoTillCommissioning()),
];

/// Each space's till over its own drawer, seeded as its business opens its book. The app takes them from [DemoTills].
@visibleForTesting
DemoSpaces<DemoTill> demoTills(
  DemoFixture fixture,
  DemoSpaces<DemoTillDrawer> drawers,
) => demoSpacesOf((key) {
  // the business's own row: a business that no list shows yet has a till too, and keeps its row aside
  final listed = fixture.space(key).workspaces.workspaces.where((w) => w.id == key.id).firstOrNull;
  final row = listed ?? fixture.listings.firstWhere((l) => l.id == key.id).row!;
  final country = row.countryCode;
  // #4369, #4614 -- one TSE for the till and its drawer
  final signer = drawers.at(key).tse = demoTseSignerFor(country);
  drawers.at(key).clock = () => fixture.seededAt; // #4819 signed cash on the Demo's day
  final till = DemoTill(
    drawer: drawers.at(key),
    country: country,
    currency: key.currency,
    vatPercent: 20,
    // #4436 -- a sale is kept with the Demo's day, so the trace finds it from its track IDs
    clock: () => fixture.seededAt,
    tse: signer,
    // #4718 P4 -- the passes a sale writes
    passes: () => fixture.space(key).money.useCatalogue,
    // #4819 -- food at the business's own reduced rate
    reducedRates: () => [
      for (final r in fixture.space(key).money.vatRates)
        if (r.groupKey == 'reduced' && r.percent > 0) r.percent,
    ],
  );
  return switch (key) {
    // the weekend before it first: the closings are numbered in the order of their days
    DemoSpaceKey.home => seedDemoSaturday(
      seedDemoCardWeekend(
        till
          ..seed()
          ..seedGiftBaskets(),
      ),
    ), // #4367, #4372
    DemoSpaceKey.shop => seedDemoShopClosedAlone(till),
    DemoSpaceKey.leipzig => seedDemoTseCounter(
      till,
    ), // #4369 -- a sale signed, one during an outage
    _ => till,
  };
});

/// The finished sales in the receipts of [workspaceId], each with the instant it was finished.
Future<List<({String currency, int minor, DateTime at})>> demoCounterSales(Ref ref, String workspaceId) async => [
  for (final r in (await ref.read(counterBookPortProvider).book(workspaceId)).receipts)
    if (r.finalized && r.isSale)
      if (r.finalizedAt case final at?) (currency: r.currency, minor: r.totalMinor, at: at),
];

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4366 -- the till's route: it reads the stock's items and hands the till its keys, so the money feature does not
// import the stock.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../core/ui/loading_view.dart';
import '../../features/money/domain/counter_till.dart';
import '../../features/money/domain/service_item.dart';
import '../../features/money/domain/till_category.dart';
import '../../features/money/domain/till_drawer_transport.dart';
import '../../features/money/presentation/till_drawer/cash_reasons_screen.dart';
import '../../features/money/presentation/till_drawer/till_bills_screen.dart';
import '../../features/money/presentation/till_drawer/till_categories_screen.dart';
import '../../features/money/presentation/till_drawer/till_day_screen.dart';
import '../../features/money/presentation/till_drawer/till_drawer_screen.dart';
import '../../features/money/presentation/till_drawer/till_journal_screen.dart';
import '../../features/money/presentation/till_layout/till_layout_screen.dart';
import '../../features/money/presentation/till_screen.dart';
import '../../features/money/providers/business_day_provider.dart';
import '../../features/money/providers/money_providers.dart' show servicesProvider, vatRatesProvider;
import '../../features/money/providers/till_drawer_providers.dart' show tillCategoriesProvider;
import '../../features/money/providers/till_providers.dart' show tillPassKeysProvider, tillStockProvider;
import '../../features/stock/domain/stock_code_resolver.dart';
import '../../features/stock/providers/stock_providers.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../route_access.dart';
import '../route_env.dart';
import 'counter_receipts_route.dart';

/// The keys of the stocked articles [stocked], then those of [beside] no article already stands for: a pass is sold whether its
/// item is kept in stock or not, and what is made on the spot is never kept in stock.
List<TillKey> _withOthers(List<TillKey> beside, List<TillKey> stocked) {
  final there = {for (final k in stocked) k.id};
  return [
    ...stocked,
    for (final k in beside)
      if (there.add(k.id)) k,
  ];
}

/// The keys of the [services] that have one (a coffee, a dish), each under its service category: none of them is counted.
List<TillKey> _madeKeys(
  List<ServiceItem> services, {
  required Map<String, int> prices,
  required Map<String, String> vat,
  required String currency,
}) => [
  for (final s in services)
    if (s.atTill && s.active && s.kind == ItemKind.service)
      TillKey(
        id: s.id,
        name: s.name,
        unit: '',
        grossMinor: prices[s.id],
        category: s.category.isEmpty ? null : s.category,
        vatPercent: vat[s.id],
        currency: currency,
      ),
];

@visibleForTesting
class TillRoute extends ConsumerWidget {
  const TillRoute({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final workspaceId = workspace?.id;
    // the price of each item, gross: what the till falls back on when it sells offline (the server prices every online sale)
    // Not `settled`: a till without a connection keeps the last prices while its re-read fails. Each item names its
    // business, so the ones of a business left before are left out.
    final services = [
      for (final s in ref.watch(servicesProvider).value ?? const <ServiceItem>[]) // empty-ok: the prices only feed the offline fallback, the server prices every online sale
        if (s.workspaceId == workspaceId) s,
    ];
    // #4681 -- at its price of the business's day: a promotion while it runs, as the server prices it online
    final day = ref.watch(businessDayProvider);
    final promotions = ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.promotions);
    final prices = {for (final s in services) s.id: s.priceOn(day, promotionsOn: promotions)};
    // #4373 -- the VAT rate in each price, as an offline receipt states it; an item whose rate is not read prints no split
    final rates = {for (final r in [...?ref.watch(vatRatesProvider).value]) r.id: r.percent}; // empty-ok: the rates only feed the offline receipt's VAT split
    final vat = {for (final s in services) if (rates[s.vatRateId] case final p?) s.id: _percentText(p)};
    // #4520 -- how many are in stock, for the items that show it; none while it is read or where it is not shown
    final stock = workspaceId == null ? const <String, String>{} : ref.watch(tillStockProvider(workspaceId)).value ?? const <String, String>{}; // empty-ok: the stock is information only, a key without it still sells
    // #4530 -- the business's till categories by code: the name and the place of each chip; a code the list does not have shows as stored
    final categories = {for (final c in (workspaceId == null ? null : ref.watch(tillCategoriesProvider(workspaceId)).value) ?? const <TillCategory>[]) c.code: c}; // empty-ok: a key whose category is not read yet shows its code, and sells
    final made = _madeKeys(services, prices: prices, vat: vat, currency: workspace?.currencyCode ?? '');
    final keys = workspaceId == null
        ? const AsyncValue<List<TillKey>>.loading()
        : ref
              .watch(stockItemsProvider(workspaceId))
              .whenData((items) => _withOthers([...ref.watch(tillPassKeysProvider(workspaceId)), ...made], [
                for (final i in items)
                  if (i.active && i.sellable)
                    TillKey(
                      hasVariants: i.hasVariants,
                      id: i.id,
                      name: i.name,
                      unit: i.unit,
                      grossMinor: prices[i.id],
                      category: categories[i.tillCategory]?.name ?? i.tillCategory,
                      categoryOrder: categories[i.tillCategory]?.position,
                      colour: i.quickKeyColour,
                      minAge: i.minAge,
                      weighed: i.soldByWeight,
                      depositItemId: i.depositItemId,
                      inStock: stock[i.id],
                      vatPercent: vat[i.id],
                      currency: workspace?.currencyCode ?? '',
                    ),
              ]));
    return TillScreen(
      workspaceId: workspaceId,
      currency: workspace?.currencyCode ?? '',
      keys: keys,
      scan: workspaceId == null || !ref.watch(stockScanningProvider)
          ? null
          : (code) async => tillScanOf(await ref.read(stockCodeResolverProvider).resolve(workspaceId, code),
              lotTags: ref.read(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterTagSales)),
    );
  }
}

/// [p] as the decimal text the device keeps: `20`, `5.5`, `7.25` (never shown as it is: the receipt formats it).
String _percentText(double p) => p == p.roundToDouble() ? p.round().toString() : '$p';

/// #4367 — the cash drawer: the open business, its currency and whether the person manages the sites (they add the tills).
class _TillDrawerRoute extends ConsumerWidget {
  const _TillDrawerRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final held = ref.watch(myPermissionsProvider);
    final manages = held.contains(WorkspacePermission.manageSites);
    // #4517 -- the till boards, for whom may sell, where till boards are on
    final boards = held.contains(WorkspacePermission.issueInvoices) && ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterEmbeddedTerminal);
    return TillDrawerScreen(
      workspaceId: workspace?.id,
      currency: workspace?.currencyCode ?? '',
      canManage: manages,
      canCloseDay: held.contains(WorkspacePermission.viewFinances),
      showBoards: boards,
      showConsole: boards, // #4627 the console reads what a till board rings up
      // #4368 -- the printer and the board are offered to open a till's drawer only where the business uses them
      drawerTransports: drawerTransportsOffered(
        printer: ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterReceiptPrinter),
        terminal: ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterEmbeddedTerminal),
      ),
      // #4369 -- the German TSE, where the business offers it, to whom manages the sites; only the owner connects it
      showTse: manages && ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterTseDe),
      ownsTse: ref.watch(myMemberProvider).value?.isOwner ?? false,
      // #4370 -- the DSFinV-K export and the registration sheet, to whom may export the data where the German TSE is on
      showFiscalExport: held.contains(WorkspacePermission.exportData) && ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterTseDe),
      // #4371 -- the French till journal's closes and archives, to whoever sees the finances where it is on
      showJournal: held.contains(WorkspacePermission.viewFinances) &&
          ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.counterIscaFr),
    );
  }
}

/// The till id and the till's name in the layout editor's address ([Routes.tillLayoutOf]).
const _tillParam = 'tillId';
const _nameQuery = 'name';

/// #4448 — the layout editor: the open business and the till named in the address.
class _TillLayoutRoute extends ConsumerWidget {
  const _TillLayoutRoute({required this.tillId, required this.tillName});

  final String tillId;
  final String tillName;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider).value;
    if (workspace == null) return const LoadingView();
    return TillLayoutScreen(workspaceId: workspace.id, tillId: tillId, tillName: tillName);
  }
}

/// #4367 — the day close: the open business and its currency; the route is open to whoever may see the finances.
class _TillDayRoute extends ConsumerWidget {
  const _TillDayRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspace = ref.watch(currentWorkspaceProvider).value;
    return TillDayScreen(workspaceId: workspace?.id, currency: workspace?.currencyCode ?? '');
  }
}

/// #4371 — the French till journal of the open business.
class _TillJournalRoute extends ConsumerWidget {
  const _TillJournalRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      TillJournalScreen(workspaceId: ref.watch(currentWorkspaceProvider).value?.id);
}

/// #4514 — the cash reasons of the open business.
class _CashReasonsRoute extends ConsumerWidget {
  const _CashReasonsRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) => CashReasonsScreen(workspaceId: ref.watch(currentWorkspaceProvider).value?.id);
}

/// The bills paid from the drawers of the open business that wait for their payment.
class _TillBillsRoute extends ConsumerWidget {
  const _TillBillsRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) => TillBillsScreen(workspaceId: ref.watch(currentWorkspaceProvider).value?.id);
}

/// #4530 — the till categories of the open business.
class _TillCategoriesRoute extends ConsumerWidget {
  const _TillCategoriesRoute();

  @override
  Widget build(BuildContext context, WidgetRef ref) => TillCategoriesScreen(workspaceId: ref.watch(currentWorkspaceProvider).value?.id);
}

/// #4436 -- what a scanned code rings up at the till: an item by its own code or its tag, one piece by its tag; #4372:
/// where the till reads tags ([lotTags]), a tag on a batch rings up one of its item from that batch. A variant, a package
/// unit or a place is not something the till rings up: it names nothing here.
@visibleForTesting
TillScan tillScanOf(StockCodeResolution r, {bool lotTags = false}) {
  final item = r.item;
  if (item == null || item.id.isEmpty || r.unit != null || r.variantId != null) return TillScanUnknown(r.code);
  final key = TillKey(id: item.id, name: item.name, unit: item.unit);
  if (r.isPieceTag) return TillScanPiece(key, r.code);
  if (lotTags && r.kind == ScannedKind.tag && r.tagBound && r.tagOwnerKind == 'lot' && r.lotId != null) {
    return TillScanLot(key, lotId: r.lotId!, lotCode: r.lotCode ?? r.code);
  }
  if (r.kind == ScannedKind.item || (r.kind == ScannedKind.tag && r.tagBound && r.tagOwnerKind == 'item')) return TillScanItem(key);
  return TillScanUnknown(r.code);
}

/// #4366, #4367 — the till, its cash drawer and its day close.
List<RouteBase> tillRoutes(RouteEnv env) => [
    // #4366 — the till: a full-screen basket served in seconds, on the counter receipt of #4184.
    GoRoute(
      path: '/till',
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.counterReceipts], to: '/money'),
      ),
      builder: (context, state) => const TillRoute(),
      routes: [
        // #4185 — the receipts the till made: share, correct, give back, take back, settle a card answer.
        GoRoute(path: 'receipts', builder: (context, state) => const CounterReceiptsRoute()),
      ],
    ),
    // #4367 — the cash drawer of the tills: open with a float, cash in and out, count and close.
    GoRoute(
      path: '/till/drawer',
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.counterTillSessions], to: '/till'),
      ),
      builder: (context, state) => const _TillDrawerRoute(),
    ),
    // #4448 — the layout editor of one till: who may lay out the tills, where till layouts are on.
    GoRoute(
      path: Routes.tillLayout,
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.counterTillLayout], permission: WorkspacePermission.configureTill, to: '/till/drawer'),
      ),
      builder: (context, state) => _TillLayoutRoute(tillId: state.pathParameters[_tillParam] ?? '', tillName: state.uri.queryParameters[_nameQuery] ?? ''),
    ),
    // #4514 — the cash reasons: who configures the tills names them, where till sessions and cash reasons are on.
    GoRoute(
      path: Routes.tillCashReasons,
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.counterTillSessions, WorkspaceFeature.counterCashReasons], permission: WorkspacePermission.configureTill, to: '/till/drawer'),
      ),
      builder: (context, state) => const _CashReasonsRoute(),
    ),
    // The bills paid from the drawer: who records outgoing payments, where till sessions are on and purchases are kept.
    GoRoute(
      path: Routes.tillBills,
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.counterTillSessions, WorkspaceFeature.purchases], permission: WorkspacePermission.recordOutgoingPayments, to: Routes.money),
      ),
      builder: (context, state) => const _TillBillsRoute(),
    ),
    // #4530 — the till categories: who configures the tills names and orders them, where till sessions and till categories are on.
    GoRoute(
      path: Routes.tillCategories,
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.counterTillSessions, WorkspaceFeature.tillCategories], permission: WorkspacePermission.configureTill, to: '/till/drawer'),
      ),
      builder: (context, state) => const _TillCategoriesRoute(),
    ),
    // #4367 — the day close: the finances close the business day and read its report.
    GoRoute(
      path: '/till/day',
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.counterTillSessions], to: '/till'),
      ),
      builder: (context, state) => const _TillDayRoute(),
    ),
    // #4371 — the French till journal: the finances close its months and years and keep and verify its archives.
    GoRoute(
      path: Routes.tillJournal,
      redirect: env.guard(
        const RouteAccess(features: [WorkspaceFeature.counterTillSessions, WorkspaceFeature.counterIscaFr], permission: WorkspacePermission.viewFinances, to: '/till/drawer'),
      ),
      builder: (context, state) => const _TillJournalRoute(),
    ),
];

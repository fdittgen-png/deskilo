// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3610 — what search offers this person, assembled where the app's
// features meet: the pages of the business's navigation (the entries the
// sidebar and the drawer show, so a page the person may not open is never
// offered), what the person may create, and one record source per kind (members,
// invoices by number, suppliers; customers, search_customer_source.dart; quotes,
// orders, items and projects, search_record_sources.dart; #4936 places and
// today's bookings, search_place_sources.dart; #4834 the guide,
// search_guide_source.dart) on the repositories that exist, and the values
// and functions this person may change (search_settings_source.dart).
// Each is asked whether the person may use it every time the search window
// builds; a record is opened at its address, through the route's own guard
// and the page's own read.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/l10n/context_l10n.dart';
import '../core/navigation/list_detail_route.dart';
import '../core/navigation/routes.dart';
import '../core/text/search_match.dart';
import '../features/money/providers/recorded_invoices.dart';
import '../features/money/providers/supplier_providers.dart';
import '../features/search/domain/search_result.dart';
import '../features/search/presentation/search_palette.dart';
import '../features/take_on/providers/take_on_providers.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/presentation/widgets/report_pages.dart';
import '../features/workspace/providers/workspace_clock_providers.dart' show systemDateOfferedProvider;
import '../features/workspace/providers/workspace_providers.dart';
import '../l10n/app_localizations.dart';
import 'create_actions.dart';
import 'master_data/master_data_kinds.dart';
import 'search_customer_source.dart';
import 'search_guide_source.dart';
import 'search_place_sources.dart';
import 'search_reads.dart';
import 'search_record_sources.dart';
import 'search_settings_source.dart';
import 'shell/desk_frame.dart';
import 'shell/shell_drawer_entries.dart';
import 'shell/shell_menu.dart';
import 'shell/shell_nav_groups.dart';

typedef _F = WorkspaceFeature;
typedef _P = WorkspacePermission;

/// Opens the search window. [later] gives the context and the ref an
/// action opens its sheet with once the window has closed (the router's
/// navigator, the app's own ref).
Future<void> openSearch(
  BuildContext context,
  GoRouter router, {
  required BuildContext? Function() later,
  required WidgetRef appRef,
}) => showSearchPalette(
  context,
  offers: (context, ref) =>
      searchOffers(context, ref, router, later: later, appRef: appRef),
  openRoute: (route) {
    // #4936 — a place opens on Reserve's plan.
    if (!openFoundPlace(appRef, router, route)) {
      _openFound(context, router, route);
    }
  },
);

/// Opens the address the search found. On a large window a record's own
/// page draws nothing — its list draws the record beside it — so a push
/// from any other page would leave that page on screen with nothing new.
/// There the address is gone to: its list and the record together. Below
/// large the record is a page of its own and is pushed over where the
/// person was.
void _openFound(BuildContext context, GoRouter router, String route) {
  if (context.mounted && recordBesideList(context)) {
    router.go(route);
  } else {
    unawaited(router.push(route));
  }
}

/// What [ref]'s person may find now: the lines the window holds itself and
/// the sources it asks. [router] opens a page, [later] and [appRef] a sheet
/// once the window has closed.
@visibleForTesting
SearchOffers searchOffers(
  BuildContext context,
  WidgetRef ref,
  GoRouter router, {
  required BuildContext? Function() later,
  required WidgetRef appRef,
}) => (
  fixed: [
    ..._pages(context, ref, router),
    ..._actions(context, ref, later: later, appRef: appRef),
  ],
  sources: [
    ..._sources(context, ref),
    ...taskSearchSources(context, ref, (later: later, appRef: appRef)),
  ],
);

/// The pages of the business's navigation, as the sidebar offers them.
List<SearchOffer> _pages(BuildContext context, WidgetRef ref, GoRouter router) {
  final l10n = context.l10n;
  final path = router.routeInformationProvider.value.uri.path;
  final menu = ShellMenu.of(
    context,
    ref,
    permanent: true,
    tabs: deskPlaceOf(context, ref, router, path).tabs,
  );
  final fixed = <SearchOffer>[];
  final seen = <String>{};
  void offer(String key, String title, String? group, VoidCallback open, {String? words}) {
    if (!seen.add(key)) return;
    fixed.add(
      SearchOffer(
        SearchResult(
          id: 'page:$key',
          kind: SearchKind.page,
          source: 'pages',
          title: title,
          where: group == null
              ? l10n.searchKindPage
              : '${l10n.searchKindPage} · $group',
        ),
        open,
        words: words,
      ),
    );
  }

  void page(DrawerEntry e, String? group) {
    final route = e.route;
    offer(e.key, e.label, group, route == null ? e.onTap : () => unawaited(router.push(route)), words: e.words);
    // a tab with an address of its own is no menu entry, but still found by its name
    for (final t in e.tabs) {
      offer(t.key, t.label, group, () => unawaited(router.push(t.route)));
    }
  }

  // A page is found under its group's name, whichever second level holds it.
  void group(NavGroup g) {
    for (final e in g.everyEntry) {
      page(e, g.title);
    }
  }

  for (final e in menu.navigation) {
    page(e, null);
  }
  menu.groups.forEach(group);
  for (final e in menu.account) {
    page(e, null);
  }
  // #3617 — the reports that are pages, from their one declaration; one
  // the menu already offers at the same address is not offered twice.
  final routes = {
    for (final g in menu.groups)
      for (final e in g.everyEntry) ?e.route,
    for (final e in menu.navigation) ?e.route,
  };
  final member = ref.watch(myMemberProvider).value;
  for (final r in reportPagesFor(
    features: ref.watch(enabledFeaturesSyncProvider),
    permissions: ref.watch(myPermissionsProvider),
    isAdmin: member?.isAdmin ?? false,
    actsAsOwner: member?.actsAsOwner ?? false,
  )) {
    if (routes.contains(r.route)) continue;
    fixed.add(
      SearchOffer(
        SearchResult(
          id: 'report:${r.id}',
          kind: SearchKind.page,
          source: 'pages',
          title: r.name(l10n),
          where: '${l10n.searchKindPage} · ${l10n.uxReportsTitle}',
        ),
        () => unawaited(router.push(r.route)),
      ),
    );
  }
  // the pages under Master data that people call by other words than their name
  for (final kind in masterDataKindsFor(ref.watch(enabledFeaturesSyncProvider).contains, ref.watch(myPermissionsProvider))) {
    final words = kind.searchWords(l10n);
    if (words.isEmpty) continue;
    fixed.add(
      SearchOffer(
        SearchResult(
          id: 'page:${kind.name}',
          kind: SearchKind.page,
          source: 'pages',
          title: kind.title(l10n),
          where: '${l10n.searchKindPage} · ${l10n.deploymentKindMasterData}',
        ),
        () => unawaited(router.push(kind.route)),
        words: words,
      ),
    );
  }
  // a list inside the settings of the business, found by its own name
  if (ref.watch(enabledFeaturesSyncProvider).contains(_F.whatsappIntegration) && ref.watch(myPermissionsProvider).contains(_P.workspaceSettings)) {
    fixed.add(
      SearchOffer(
        SearchResult(
          id: 'page:whatsapp-groups',
          kind: SearchKind.page,
          source: 'pages',
          title: l10n.whatsappGroupsTitle,
          where: '${l10n.searchKindPage} · ${l10n.workspaceSettingsTitle}',
        ),
        () => unawaited(router.push('${Routes.workspaceSettings}?section=community')),
        words: l10n.searchWordsWhatsappGroups,
      ),
    );
  }
  fixed.addAll(_datePage(l10n, ref, router));
  // a page under Master data, with no entry of its own in the menu
  if (ref.watch(takeOnKindsProvider).isNotEmpty) {
    fixed.add(
      SearchOffer(
        SearchResult(
          id: 'page:take-on',
          kind: SearchKind.page,
          source: 'pages',
          title: l10n.featureDataTakeOnTitle,
          where: '${l10n.searchKindPage} · ${l10n.deploymentKindMasterData}',
        ),
        () => unawaited(router.push(Routes.takeOn)),
        words: l10n.searchWordsFunctionDataTakeOn,
      ),
    );
  }
  return fixed;
}

/// The page of the date of a test business, which opens from the settings of the business; nothing where it is not open to the person.
List<SearchOffer> _datePage(AppLocalizations l10n, WidgetRef ref, GoRouter router) {
  final id = ref.watch(currentWorkspaceProvider.select((w) => w.value?.id));
  if (id == null || !ref.watch(systemDateOfferedProvider(id))) return const [];
  return [
    SearchOffer(
      SearchResult(
        id: 'page:system-date',
        kind: SearchKind.page,
        source: 'pages',
        title: l10n.systemDatePageTitle,
        where: '${l10n.searchKindPage} · ${l10n.workspaceSettingsTitle}',
      ),
      () => unawaited(router.push(Routes.systemDate)),
      words: l10n.searchWordsFunctionSystemDate,
    ),
  ];
}

/// What the person may create (createActions), from a new invoice to an invitation: each where its form opens.
List<SearchOffer> _actions(
  BuildContext context,
  WidgetRef ref, {
  required BuildContext? Function() later,
  required WidgetRef appRef,
}) {
  final where = context.l10n.searchKindAction;
  return [
    for (final a in createActions(context, ref, appRef: appRef))
      SearchOffer(
        SearchResult(id: 'action:${a.id}', kind: SearchKind.action, source: 'actions', title: a.label, where: where),
        () {
          final at = later();
          if (at != null && at.mounted) a.run(at);
        },
        words: a.words,
      ),
  ];
}

/// One source per kind of record the person may read.
List<SearchSource> _sources(BuildContext context, WidgetRef ref) {
  final l10n = context.l10n;
  final features = ref.watch(enabledFeaturesSyncProvider);
  final perms = ref.watch(myPermissionsProvider);
  final member = ref.watch(myMemberProvider).value;
  final wsId = ref.watch(currentWorkspaceProvider.select((w) => w.value?.id));
  final money = features.contains(_F.invoicing);
  final readsInvoices = perms.any(
    {_P.viewMyMoney, _P.viewFinances, _P.issueInvoices}.contains,
  );
  return [
    if (features.contains(_F.memberPage) &&
        (perms.contains(_P.manageMembers) || (member?.isAdmin ?? false)))
      _MemberSource(ref, l10n.searchKindMember),
    if (money && readsInvoices) _InvoiceSource(ref, l10n.invoicingColInvoice),
    ...customerSearchSources(context, ref),
    if (wsId != null &&
        suppliersOpenWith(features) &&
        perms.any({_P.viewFinances, _P.managePurchases}.contains))
      _SupplierSource(ref, wsId, l10n.purchasesSupplier),
    ...recordSearchSources(context, ref),
    ...placeSearchSources(context, ref),
    // #4834 — the guide, for everyone, as the help is.
    guideSearchSource(context, ref),
  ];
}

class _MemberSource implements SearchSource {
  _MemberSource(this._ref, this._what);

  final WidgetRef _ref;
  final String _what;

  @override
  String get id => 'members';

  @override
  Future<List<SearchResult>> search(String query) async {
    final names = await searchRead(_ref, memberNamesProvider.future);
    final members = await searchRead(_ref, workspaceMembersProvider.future);
    return [
      for (final m in members)
        if (names[m.id] case final name? when searchMatches(query, [name]))
          SearchResult(
            id: 'member:${m.id}',
            kind: SearchKind.record,
            source: id,
            title: name,
            where: _what,
            route: '/member/${m.id}',
          ),
    ];
  }
}

class _InvoiceSource implements SearchSource {
  _InvoiceSource(this._ref, this._what);

  final WidgetRef _ref;
  final String _what;

  @override
  String get id => 'invoices';

  @override
  Future<List<SearchResult>> search(String query) async => [
    for (final i in await searchRead(_ref, shownInvoicesReadProvider))
      if (searchMatches(query, [i.number, i.clientName]))
        SearchResult(
          id: 'invoice:${i.id}',
          kind: SearchKind.record,
          source: id,
          title: i.number,
          where: '$_what · ${i.clientName}',
          route: '/invoices/${i.id}',
        ),
  ];
}

/// Opened at the supplier's own address (#3615), beside the suppliers
/// table on a large window.
class _SupplierSource implements SearchSource {
  _SupplierSource(this._ref, this._workspaceId, this._what);

  final WidgetRef _ref;
  final String _workspaceId;
  final String _what;

  @override
  String get id => 'suppliers';

  @override
  Future<List<SearchResult>> search(String query) async => [
    for (final s in await searchRead(_ref, suppliersProvider(_workspaceId).future))
      if (s.isActive && searchMatches(query, [s.name, s.number, s.city]))
        SearchResult(
          id: 'supplier:${s.id}',
          kind: SearchKind.record,
          source: id,
          title: s.name,
          where: s.city.isEmpty ? _what : '$_what · ${s.city}',
          // #3615 — the supplier's own address.
          route: '/money/suppliers/${Uri.encodeComponent(s.id)}',
        ),
  ];
}

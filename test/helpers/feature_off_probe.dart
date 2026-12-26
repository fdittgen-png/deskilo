// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person is offered while a function is off, read from the running app without opening a page: the menu beside the
// page, the settings cards and what the search finds, each with the address it leads to. The app is started once; the
// probe lies over it, builds the same lists the app builds and is built again when the functions of the business change.
import 'package:deskilo/app/master_data/master_data_kinds.dart';
import 'package:deskilo/app/search_wiring.dart';
import 'package:deskilo/app/shell/desk_frame.dart' show shellTabsAt;
import 'package:deskilo/app/shell/shell_drawer_entries.dart';
import 'package:deskilo/app/shell/shell_menu.dart';
import 'package:deskilo/core/demo/data/workspace_repository.dart';
import 'package:deskilo/features/profile/presentation/screens/settings_screen.dart';
import 'package:deskilo/features/search/presentation/search_palette.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'router_paths.dart';

/// Stands in for the app's router in front of the lists: what an entry opens is written down instead of opened. Every
/// question about the page shown now goes to the app's own router.
class RecordingRouter implements GoRouter {
  /// Writes down for [app].
  RecordingRouter(this.app);

  /// The router of the running app.
  final GoRouter app;

  /// The address the last entry opened, or null.
  String? opened;

  /// The address [run] opens, or null when it opens none.
  String? addressOf(VoidCallback run) {
    opened = null;
    run();
    return opened;
  }

  @override
  void go(String location, {Object? extra}) => opened = location;

  @override
  Future<T?> push<T extends Object?>(String location, {Object? extra}) {
    opened = location;
    return SynchronousFuture<T?>(null);
  }

  @override
  GoRouterDelegate get routerDelegate => app.routerDelegate;

  @override
  GoRouteInformationProvider get routeInformationProvider => app.routeInformationProvider;

  @override
  GoRouteInformationParser get routeInformationParser => app.routeInformationParser;

  @override
  RouteConfiguration get configuration => app.configuration;

  @override
  GoRouterState get state => app.state;

  @override
  bool canPop() => app.canPop();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// One entry by its key, with the address it leads to: null for an entry that opens no page.
typedef OfferedEntries = Map<String, String?>;

/// All a person is offered at one moment; the cards of the master data stand among those of the settings. [sources] are the kinds of records the search reads.
typedef Offered = ({OfferedEntries menu, OfferedEntries settings, OfferedEntries search, Set<String> sources});

/// The probe over the running app: [read] gives what is offered with the functions the business has now.
class FeatureOffProbe {
  FeatureOffProbe._(this._tester, this._workspace, this._app, this._router);

  final WidgetTester _tester;
  final FakeWorkspaceRepository _workspace;
  final ({GoRouter router, BuildContext context}) _app;
  final RecordingRouter _router;

  /// The entries that open no page: a window or an action. The first two are never tried, because signing out ends what the
  /// probe looks at and a new supplier asks the server for the ones there are; the others are found by trying them once.
  final Set<String> _noPage = {'settings settings-about-section-auth-sign-out', 'search action:new-supplier'};

  late BuildContext _context;
  late ShellMenu _menu;
  late SearchOffers _search;
  late List<MasterDataKind> _masterData;

  /// Lays the probe over [app], whose business is the first of [workspace].
  static Future<FeatureOffProbe> over(
    WidgetTester tester,
    ({GoRouter router, BuildContext context}) app,
    FakeWorkspaceRepository workspace,
  ) async {
    final probe = FeatureOffProbe._(tester, workspace, app, RecordingRouter(app.router));
    final settings = _routeOf(app.router.configuration.routes, '/settings')!;
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .overlay!
        .insert(
          OverlayEntry(
            builder: (_) => Offstage(
              child: InheritedGoRouter(
                goRouter: probe._router,
                child: Consumer(
                  builder: (context, ref, _) {
                    probe._build(context, ref);
                    return settings.builder!(context, app.router.state);
                  },
                ),
              ),
            ),
          ),
        );
    await tester.pumpAndSettle();
    return probe;
  }

  /// The route of [routes] at [path], whichever shell holds it.
  static GoRoute? _routeOf(List<RouteBase> routes, String path) {
    for (final r in routes) {
      if (r is GoRoute && r.path == path) return r;
      final below = _routeOf(r.routes, path);
      if (below != null) return below;
    }
    return null;
  }

  /// Builds the menu, the cards of the master data and the search as the desk builds them.
  void _build(BuildContext context, WidgetRef ref) {
    _context = context;
    final path = _router.routeInformationProvider.value.uri.path;
    _menu = ShellMenu.of(context, ref, permanent: true, tabs: shellTabsAt(context, ref, _router, path));
    _masterData = masterDataKindsFor(ref.watch(enabledFeaturesSyncProvider).contains, ref.watch(myPermissionsProvider));
    _search = searchOffers(context, ref, _router, later: () => context, appRef: ref);
  }

  /// Gives the business in [country] exactly the functions [on] and waits until the app knows it.
  Future<void> switchTo(Set<WorkspaceFeature> on, {required String country}) async {
    final container = ProviderScope.containerOf(_context);
    _workspace.workspaces[0] = _workspace.workspaces[0].copyWith(
      countryCode: country,
      featureFlags: {for (final f in WorkspaceFeature.values) f.dbKey: on.contains(f)},
    );
    container.invalidate(myWorkspacesProvider);
    await container.read(enabledFeaturesProvider.future);
    await _tester.pumpAndSettle();
    expect(container.read(enabledFeaturesSyncProvider), effectiveFeatures(on, country: country));
  }

  /// Where a link to [location] ends now.
  Future<String> landingOf(String location) => resolveRoute(_app, location);

  /// What the person is offered now.
  Future<Offered> read() async {
    final menu = <String, String?>{}, settings = <String, String?>{}, search = <String, String?>{};
    final entries = {
      for (final e in [..._menu.navigation, ..._menu.account, for (final g in _menu.groups) ...g.everyEntry]) e.key: e,
    };
    for (final DrawerEntry(:key, :route, :onTap) in entries.values) {
      menu[key] = route ?? await _addressOf('menu $key', onTap);
    }
    for (final (name, tile) in _settingsTiles()) {
      settings[name] = await _addressOf('settings $name', tile.onTap ?? () {});
    }
    for (final kind in _masterData) {
      settings['master-data-${kind.name}'] = kind.route;
    }
    for (final offer in _search.fixed) {
      search[offer.result.id] = await _addressOf('search ${offer.result.id}', offer.open);
    }
    return (menu: menu, settings: settings, search: search, sources: {for (final s in _search.sources) s.id});
  }

  /// The address the entry [name] opens with [run]; a window it opens instead is closed again.
  Future<String?> _addressOf(String name, VoidCallback run) async {
    if (_noPage.contains(name)) return null;
    final address = _router.addressOf(run);
    if (address != null) return address;
    _noPage.add(name);
    await _tester.pump(const Duration(milliseconds: 300));
    if (_context.mounted) {
      Navigator.of(_context, rootNavigator: true).popUntil((r) => r is! PopupRoute);
    }
    await _tester.pumpAndSettle();
    return null;
  }

  /// The lines of the settings page, each under the key that names it.
  List<(String, ListTile)> _settingsTiles() {
    final found = <(String, ListTile)>[];
    void visit(Element element, String? name) {
      final widget = element.widget;
      final key = widget.key;
      final named = key is ValueKey<String> ? key.value : name;
      if (widget is ListTile) {
        final title = widget.title;
        found.add((named ?? (title is Text ? title.data ?? '?' : '?'), widget));
        return;
      }
      element.visitChildren((child) => visit(child, named));
    }

    find.byType(SettingsScreen, skipOffstage: false).evaluate().last.visitChildren((e) => visit(e, null));
    return found;
  }
}

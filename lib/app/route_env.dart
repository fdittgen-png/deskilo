// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — what the router's route lists and redirect read: the providers
// behind one small object, so a route list takes an environment instead of
// the router's closure over `ref`.
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart' show Provider;
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/navigation/routes.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/domain/workspace_permission.dart';
import '../features/workspace/providers/workspace_providers.dart';
import 'closed_page_notice.dart';
import 'open_rights.dart';
import 'page_waits.dart';
import 'resume_places.dart';
import 'route_access.dart';
import 'route_classes.dart' show kDefaultHome;
import 'shell/desk_scaffold.dart' show deskShownAt;
import 'shell/main_activities.dart' show startPageFor;
import 'shell/main_activity_lead.dart';
import 'start_page.dart';

/// #4844 -- whether the person may open Money now: its tab enabled and one
/// of the permissions `/money` asks held. What a screen outside Money asks
/// before it sends someone there, so it never sends them to a refusal.
final moneyOpensProvider = Provider.autoDispose<bool>((ref) =>
    ref.watch(enabledFeaturesSyncProvider).contains(WorkspaceFeature.moneyTab) &&
    mayOpen(Routes.money, ref.watch(myPermissionsProvider)));

/// The router's view of the app: an [AccessContext] over providers, read
/// at the moment a redirect asks (nothing is cached; the one thing written
/// is why a page was closed, for the page the person lands on: #4866).
class RouteEnv implements AccessContext {
  RouteEnv(this.ref);

  final Ref ref;

  /// A rebuilt router may be asked once more; it answers "stay".
  bool get mounted => ref.mounted;

  @override
  bool featureEnabled(WorkspaceFeature feature) =>
      !ref.mounted || enabledFeatures.contains(feature);

  @override
  Set<WorkspaceFeature> get enabledFeatures =>
      ref.read(enabledFeaturesSyncProvider);

  @override
  Set<WorkspacePermission> get permissions => ref.read(myPermissionsProvider);

  @override
  bool get actsAsOwner =>
      ref.read(myMemberProvider).value?.actsAsOwner ?? false;

  @override
  bool get canAdminister =>
      ref.read(myMemberProvider).value?.canAdminister ?? false;

  @override
  bool get isAdmin => ref.read(myMemberProvider).value?.isAdmin ?? false;

  @override
  bool get hasPairedTwin =>
      ref.read(currentWorkspaceProvider).value?.pairId.isNotEmpty ?? false;

  @override
  String get startPage => startPageFor(
    enabledFeatures,
    permissions,
    lead: ref.read(mainActivityLeadProvider),
  );

  /// Where a person who asked for no page opens: their start page, or null while the business is still read or the place
  /// they left last is still looked up. That place wins over the start page (resume_places.dart).
  String? get _home {
    final keeper = ref.read(resumeKeeperProvider);
    if (!keeper.started) {
      final left = ref.read(startPlaceProvider);
      if (left.pending || left.location != null) return null;
    }
    final page = ref.read(startPageProvider);
    if (page != null) {
      keeper
        ..startPage = page
        // Their business is read, so the link that opened the app was followed.
        ..openedByLink = false;
    }
    return page;
  }

  /// [_home], or [kDefaultHome] for the time before it is known.
  String get home => _home ?? kDefaultHome;

  /// Somebody who asked for no page was sent [to] a location: on [kDefaultHome] they wait for their start page while it
  /// is not known.
  void sentHome(String? to) {
    if (to != kDefaultHome || _home != null) return;
    ref.read(resumeKeeperProvider)
      ..awaitsHome = true
      ..sentThere = true;
  }

  /// The start page for somebody who waits for it at [at], as soon as it is known; null to stay. Whoever went on to
  /// another page meanwhile, or to [kDefaultHome] of their own will, waits no longer.
  String? homeFrom(Uri at) {
    final keeper = ref.read(resumeKeeperProvider);
    final wentThere = !keeper.reasking && !keeper.sentThere;
    keeper.sentThere = false;
    if (!keeper.awaitsHome) return null;
    if (wentThere || at.path != kDefaultHome || at.hasQuery) {
      keeper.awaitsHome = false;
      return null;
    }
    final home = _home;
    if (home == null) return null;
    keeper.awaitsHome = false;
    return home == kDefaultHome ? null : home;
  }

  /// The redirect of the plan in a business without places: the start page, without a word, since the old links and
  /// bookmarks of a business still name the plan. Null while the business is read: the functions known until then may be
  /// those of the business before, and the router asks again once it is.
  String? withoutPlaces() => _home;

  /// #4866 — a page closed for [reason], [feature] when a function is
  /// switched off: the person is told why where they land, [to] or their own
  /// start page.
  String closed(RouteRefusal reason, {WorkspaceFeature? feature, String? to}) {
    ref.read(closedPageNoticesProvider).hold(reason, feature: feature);
    ref.read(resumeKeeperProvider).turnedAway();
    return to ?? startPage;
  }

  /// #1085 — the redirect of a route declared with [access]. The door asks
  /// EXACTLY what the entry point's tile asks: `myPermissions` is the one
  /// client-side gate, and a route that reads a role flag instead drifts
  /// from its own menu entry the moment an owner delegates.
  GoRouterRedirect guard(RouteAccess access) => (context, state) => _askedOf(access, state.uri.path);

  /// Where [access] sends whoever asks for the page at [path], null to stay.
  String? _askedOf(RouteAccess access, String path) => refusedOrWaits(
    path,
    () => access.refusalFor(this),
    (refusal) => closed(refusal, feature: access.switchedOffFor(this), to: access.to),
  );

  /// Whether the open business, its functions and the person's membership are read (open_rights.dart).
  bool get businessRead => !ref.mounted || ref.read(openRightsProvider).business;

  /// The one place that turns a refusal into a way out: [refusal] says why the page at [path] is closed, null when it is
  /// open, and [away] where the person goes. While the rights that decide are not known the page waits instead, and is
  /// asked about again: a refusal waits for all of them, a page that opens only for the business itself, since the roles
  /// can only add rights.
  String? refusedOrWaits(String path, RouteRefusal? Function() refusal, String? Function(RouteRefusal) away) {
    if (!ref.mounted) return null;
    final rights = ref.read(openRightsProvider);
    final refused = refusal();
    if (refused == null ? rights.business : rights.whole) return refused == null ? null : away(refused);
    // The page the app opens on says itself that the business or the membership could not be read, and offers the help.
    if (path == kDefaultHome && !rights.business && rights.error != null) return null;
    ref.read(pageWaitsProvider).hold(path, () => refusedOrWaits(path, refusal, away));
    return null;
  }

  /// #3926 — `/money/cash`: refused without the money tab; at the desk,
  /// where its doors are the Cash group's entries, the first one the person
  /// may open ([cashDeskLanding]), and they are told so. A phone keeps the page.
  ///
  /// Only who arrives is sent on. A page that changes under an open form takes
  /// the form with it, so a cash page opened before the window became the
  /// desk's stays when the router asks about it again.
  String? cashRedirect(BuildContext context, GoRouterState state) {
    if (!ref.mounted) return null;
    const access = RouteAccess(features: [WorkspaceFeature.moneyTab]);
    if (_askedOf(access, state.uri.path) case final away?) return away;
    // Where the desk leads depends on the person's rights too.
    if (!ref.read(openRightsProvider).whole) return null;
    if (_stands(context, state.matchedLocation)) return null;
    return deskShownAt(context, '/money/cash', inBusiness: true)
        ? closed(RouteRefusal.cashInMenu, to: cashDeskLanding(this))
        : null;
  }

  /// Whether the page of [location] is open now, on top or beneath another.
  bool _stands(BuildContext context, String location) =>
      GoRouter.maybeOf(context)?.routerDelegate.currentConfiguration.matches.any((page) => page.matchedLocation == location) ??
      false;
}

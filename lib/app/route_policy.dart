// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1650 — the route-requirements policy, beside the router and out of it.
//
// The router's redirect used to be one 120-line closure reading nine
// providers, and its rules had grown boundaries nobody had chosen: every
// signed-out route bounced to /auth, the Server screen included, so a
// person could not even say WHICH server before signing in; the
// zero-workspace rule let only onboarding through, so a fresh account
// could not reach its own account pages or the help; a pending
// membership locked the person out of switching to the workspace where
// they were active. Each was a redirect that was right for the route it
// was written against and wrong for the routes added since.
//
// So the rules are here, as a pure function over FACTS the router
// collects — signed in or not, consent given or not, how many
// workspaces, which membership, kiosk or not — over the classes in
// route_classes.dart. A public entry needs nothing; a native account page
// needs a session and consent and NO workspace; an operator control is
// authorised by its own credentials in its own flow; a workspace route
// needs a membership; a route nobody registered is refused. This is
// classification and navigation, not authorisation: every screen behind
// a workspace route still asks its permission, and the server enforces
// its own.
//
// `resolveDestination` returns one hop; `settleDestination` follows the
// hops to the fixed point, and the table in test/app/route_policy_test.dart
// proves that every row settles in one — a redirect that lands on a
// location the policy would redirect again is a loop by another name.
import 'package:meta/meta.dart';
import '../core/demo/demo_link.dart';
import '../core/instance/app_compatibility.dart';
import '../core/instance/schema_compatibility.dart';
import '../features/mcp/providers/business_moved_providers.dart' show MovedFact;
import '../features/workspace/domain/workspace_feature.dart';
import 'moved_gate.dart';
import 'route_classes.dart';
import 'schema_gate.dart';

/// What was asked for: a path and its query, never a whole URL.
class RouteRequest {
  const RouteRequest(this.location, {this.query = const {}});

  factory RouteRequest.parse(String location) {
    final uri = Uri.parse(location);
    return RouteRequest(uri.path, query: uri.queryParameters);
  }

  final String location;
  final Map<String, String> query;
}

/// The session, as the router sees it. The two #1649 states between
/// signed out and signed in are named so a table can say what each
/// resolves to: both stay on the sign-in screen, which owns the step,
/// and the intent that brought the person there is retained, not lost.
enum AuthFact {
  loading,
  signedOut,
  verificationRequired,
  recoveryInProgress,
  signedIn,
}

/// The consent, once the profile query has settled. `unavailable` is a
/// failed fetch: it is NOT "not accepted" — the consent screen shows a
/// retry, never a fresh legal acceptance over an unknown state.
enum PrivacyFact { loading, accepted, notAccepted, unavailable }

/// The membership list. `unavailable` is a failed fetch: it is NOT
/// "none", so it never becomes a demand to create a workspace.
enum WorkspacesFact { loading, none, some, unavailable }

/// My row in the ACTIVE workspace.
enum MembershipFact { loading, none, active, pending, inactive }

/// #1823 — whether THIS person has a space to be in: the space they
/// last entered (their server default, or this device's memory of them)
/// and still hold a membership in. [none] opens Me instead.
enum SpaceFact { loading, none, chosen }

/// [SpaceFact] from what the router reads: whether the chosen space is
/// still being resolved, which it is, and the spaces I hold.
SpaceFact spaceFactOf({required bool resolving, String? chosen,
        Iterable<String> spaces = const []}) =>
    resolving
        ? SpaceFact.loading
        : (chosen != null && spaces.contains(chosen)
            ? SpaceFact.chosen
            : SpaceFact.none);

/// [WorkspacesFact] from the membership list: [count] is null while it
/// holds no value, and a list being refreshed is loading whatever it held.
WorkspacesFact workspacesFactOf({required bool loading, int? count,
        required bool failed}) =>
    loading
        ? WorkspacesFact.loading
        : count != null
            ? (count == 0 ? WorkspacesFact.none : WorkspacesFact.some)
            : (failed ? WorkspacesFact.unavailable : WorkspacesFact.loading);

/// [PrivacyFact] once the profile query is read (#751): a failed fetch is
/// its own fact, never "not accepted".
PrivacyFact privacyFactOf({required bool loading, required bool failed,
        required bool accepted}) =>
    loading
        ? PrivacyFact.loading
        : failed
            ? PrivacyFact.unavailable
            : (accepted ? PrivacyFact.accepted : PrivacyFact.notAccepted);

/// The wall-tablet lock (0043), already combined with the kioskMode flag
/// by whoever builds the facts: a kiosk account with the module off is
/// [notKiosk].
enum KioskFact { notKiosk, gatePending, locked, released }

bool _everythingOn(WorkspaceFeature _) => true;

/// Everything the policy is allowed to know. Building it reads; the
/// policy itself writes nothing.
class RouteFacts {
  const RouteFacts({
    required this.auth,
    this.schema = SchemaCompatibility.unknown,
    this.hostSchema = SchemaCompatibility.unknown,
    this.appFloor = AppFloorVerdict.unknown,
    this.hostAppFloor = AppFloorVerdict.unknown,
    this.privacy = PrivacyFact.accepted,
    this.workspaces = WorkspacesFact.some,
    this.membership = MembershipFact.active,
    this.space = SpaceFact.chosen,
    this.kiosk = KioskFact.notKiosk,
    this.featureEnabled = _everythingOn,
    this.home = kDefaultHome,
    this.moved = MovedFact.unknown,
  });

  final AuthFact auth;
  final SchemaCompatibility schema;

  /// #3729 — how the installation hosting the CURRENT workspace compares with
  /// what this app needs. Judged on its own: a business on an old
  /// installation closes its own routes, never the account's (Me, the
  /// Server screen, the help) and never another installation's.
  final SchemaCompatibility hostSchema;

  /// #3726 — how the installation's floor judges this app.
  final AppFloorVerdict appFloor;

  /// #3726 — how the floor of the installation hosting the CURRENT
  /// workspace judges this app: below it, that workspace's routes go to the
  /// app update screen and the account's pages stay open.
  final AppFloorVerdict hostAppFloor;
  final PrivacyFact privacy;
  final WorkspacesFact workspaces;
  final MembershipFact membership;
  final SpaceFact space;
  final KioskFact kiosk;

  /// Whether the current business has moved to another server.
  final MovedFact moved;
  final bool Function(WorkspaceFeature) featureEnabled;

  /// The validated destination a signed-in person returns to: the
  /// original intent when there is one (#1650 C3), else the person's start
  /// page, and [kDefaultHome] while that is not known.
  final String home;

  bool get signedIn => auth == AuthFact.signedIn;
}

/// Why a hop was taken — a table asserts the reason beside the location,
/// so two rules sending to the same screen for different causes stay
/// distinguishable.
enum RouteReason {
  schemaBehind,
  schemaCurrent,

  /// #3729 — the installation hosting the workspace is older than the app
  /// needs: the workspace's routes go to the notice, the account's stay.
  hostSchemaBehind,

  /// #3726 — the installation accepts only newer apps.
  appBelowFloor,

  /// #3726 — the installation hosting the workspace accepts only newer
  /// apps: the workspace's routes go to the notice, the account's stay.
  hostAppBelowFloor,

  /// #3726 — the app is accepted: the update screen sends home.
  appAccepted,
  signInRequired,
  alreadySignedIn,

  /// #3235 — the older `/auth?demo=1` link: the demo entry, whoever asks.
  demoLink,
  kioskGate,
  kioskLocked,
  kioskReleased,
  consentRequired,
  profileUnavailable,
  consentAlreadyGiven,
  noWorkspace,
  workspacesUnavailable,

  /// #1823 — signed in with spaces, none of them entered yet: Me.
  noSpaceChosen,
  firstRunDone,
  membershipPending,

  /// The business has moved to another server: the page that says so comes before anything else of it.
  businessMoved,
  notMoved,
  notPending,
  featureOff,
  unknownRoute,

  /// `settleDestination` saw a location twice. The safe answer is to
  /// stay where the person asked: staying cannot loop.
  loopAverted,
}

/// One hop: stay, or go to [redirect] because [reason].
class RouteDecision {
  const RouteDecision.stay()
      : redirect = null,
        reason = null;
  const RouteDecision.go(String this.redirect, this.reason);
  const RouteDecision._averted()
      : redirect = null,
        reason = RouteReason.loopAverted;

  final String? redirect;
  final RouteReason? reason;

  bool get stays => redirect == null;

  @override
  String toString() =>
      stays ? 'stay${reason == null ? '' : ' ($reason)'}' : '$redirect ($reason)';
}

/// #3235 — `/auth?demo=1&...` was the public demo link. It opens the same
/// entry as `/demo`, signed in or not, and carries only what the demo link
/// parser accepts; the sign-in screen is not shown to a signed-in person for
/// it, and the kiosk lock still decides on the next hop.
RouteDecision? _demoLinkRedirect(RouteRequest request) {
  if (request.location != '/auth' || request.query['demo'] != '1') return null;
  final query = DemoLink.parse(request.query).toQuery();
  return RouteDecision.go(
    Uri(path: '/demo', queryParameters: query.isEmpty ? null : query)
        .toString(),
    RouteReason.demoLink,
  );
}

/// The kiosk lock (0043) behind the kiosk gate, for a signed-in person at
/// [path]: null when nothing about the pad changes where they may be.
RouteDecision? _kioskDecision(RouteFacts facts, String path) {
  final atKiosk = path == '/kiosk';
  final atGate = path == '/kiosk-gate';
  switch (facts.kiosk) {
    case KioskFact.gatePending:
      return atGate
          ? const RouteDecision.stay()
          : const RouteDecision.go('/kiosk-gate', RouteReason.kioskGate);
    case KioskFact.locked:
      return atKiosk
          ? const RouteDecision.stay()
          : const RouteDecision.go('/kiosk', RouteReason.kioskLocked);
    case KioskFact.released:
    case KioskFact.notKiosk:
      return atKiosk || atGate
          ? RouteDecision.go(facts.home, RouteReason.kioskReleased)
          : null;
  }
}

/// #1312 — a server older than the app gates every route but the way out,
/// and is then the ONLY rule; an unanswered check changes nothing. Null:
/// the rules below decide.
///
/// #3247 — the Demo runs on no server (its scope answers the schema itself),
/// so a skew does not lock out its entry, nor the older link to it
/// ([demoEntry]): both go on to the rules below, where the kiosk lock still
/// decides first.
RouteDecision? _schemaDecision(
  RouteRequest request,
  RouteFacts facts,
  RouteDecision? demoEntry,
) {
  final path = request.location;
  final schemaGate = schemaGateRedirect(facts.schema, path);
  if (facts.schema != SchemaCompatibility.behind) {
    if (facts.hostSchema == SchemaCompatibility.behind &&
        !(path == '/demo' || demoEntry != null)) {
      if (path == kSchemaUpdateRoute) return const RouteDecision.stay();
      if (classifyRoute(path) == RouteClass.workspace) {
        return const RouteDecision.go(
          kSchemaUpdateRoute,
          RouteReason.hostSchemaBehind,
        );
      }
    }
    return schemaGate == null
        ? _appFloorDecision(request, facts, demoEntry)
        : RouteDecision.go(facts.home, RouteReason.schemaCurrent);
  }
  if (path == '/demo' || demoEntry != null) return null;
  return schemaGate == null
      ? const RouteDecision.stay()
      : RouteDecision.go(schemaGate, RouteReason.schemaBehind);
}

/// #3726 — an installation that accepts only newer apps gates every route
/// but the way out, after the schema gate and in the same shape: the Demo
/// and its older link go on to the rules below. Null: the rules below decide.
RouteDecision? _appFloorDecision(
  RouteRequest request,
  RouteFacts facts,
  RouteDecision? demoEntry,
) {
  final path = request.location;
  final gate = appFloorGateRedirect(facts.appFloor, path);
  if (facts.appFloor != AppFloorVerdict.below) {
    if (facts.hostAppFloor == AppFloorVerdict.below &&
        !(path == '/demo' || demoEntry != null)) {
      if (path == kAppUpdateRoute) return const RouteDecision.stay();
      if (classifyRoute(path) == RouteClass.workspace) {
        return const RouteDecision.go(
          kAppUpdateRoute,
          RouteReason.hostAppBelowFloor,
        );
      }
    }
    return gate == null ? null : RouteDecision.go(facts.home, RouteReason.appAccepted);
  }
  if (path == '/demo' || demoEntry != null) return null;
  return gate == null
      ? const RouteDecision.stay()
      : RouteDecision.go(gate, RouteReason.appBelowFloor);
}

/// Where a signed-in person is sent home at once: from the sign-in page, and from the bare address ('/', or
/// none at all), which is the way in (#4695: only a truly unknown address stays and is named).
RouteReason? _signedInEntry(String path) => switch (path) {
      '/auth' => RouteReason.alreadySignedIn,
      '/' || '' => RouteReason.unknownRoute,
      _ => null,
    };

/// The policy: one hop for [request] under [facts]. Pure — reads its
/// arguments and nothing else, writes nothing.
@visibleForTesting
RouteDecision resolveDestination(RouteRequest request, RouteFacts facts) {
  final path = request.location;
  final demoEntry = _demoLinkRedirect(request);
  final schemaHop = _schemaDecision(request, facts, demoEntry);
  if (schemaHop != null) return schemaHop;
  if (facts.auth == AuthFact.loading) return const RouteDecision.stay();
  if (demoEntry != null) return demoEntry;

  final kind = classifyRoute(path);
  final home = facts.home;
  if (!facts.signedIn) {
    return switch (kind) {
      RouteClass.publicEntry || RouteClass.operator =>
        const RouteDecision.stay(),
      RouteClass.unknown => const RouteDecision.go(
          '/auth', RouteReason.unknownRoute),
      _ => const RouteDecision.go('/auth', RouteReason.signInRequired),
    };
  }
  if (_signedInEntry(path) case final reason?) {
    return RouteDecision.go(home, reason);
  }
  // #4695 -- a signed-in person stays on an unknown address: the router's not-found page names it in the business's
  // chrome (router.dart errorBuilder), never a silent landing on the home. It passes the business's gates below.

  // Kiosk lock (0043) behind the kiosk gate: accepted collapses every
  // route to the kiosk view until the pad restarts; rejected lets this
  // run behave normally. A wall device has no personal consent to give,
  // so the lock is decided before the consent (#771).
  final kioskHop = _kioskDecision(facts, path);
  if (kioskHop != null) return kioskHop;

  // #751 — the GDPR consent gates everything but the public entries and
  // itself. Fails CLOSED once the profile query has settled; a fetch
  // that FAILED is its own reason, and the screen it lands on answers it
  // with a retry rather than an acceptance form.
  final atConsent = path == '/consent';
  final consentFree = atConsent || kind == RouteClass.publicEntry;
  switch (facts.privacy) {
    case PrivacyFact.loading:
      break;
    case PrivacyFact.accepted:
      if (atConsent && request.query['review'] != '1') {
        return RouteDecision.go(home, RouteReason.consentAlreadyGiven);
      }
    case PrivacyFact.notAccepted:
      if (!consentFree) {
        return const RouteDecision.go('/consent', RouteReason.consentRequired);
      }
    case PrivacyFact.unavailable:
      if (!consentFree) {
        return const RouteDecision.go('/consent', RouteReason.profileUnavailable);
      }
  }

  switch (kind) {
    case RouteClass.publicEntry:
      return const RouteDecision.stay();
    case RouteClass.nativeAccount:
      // The forced first-run visit to onboarding (`first=1`) is bounced
      // once a workspace exists; a deliberate visit (#89 add a profile)
      // is never hijacked.
      if (path == '/onboarding' &&
          request.query['first'] == '1' &&
          facts.workspaces == WorkspacesFact.some) {
        return RouteDecision.go(home, RouteReason.firstRunDone);
      }
      return const RouteDecision.stay();
    case RouteClass.operator:
      // #977 — the wizard's flag is a WORKSPACE's answer; with no
      // workspace there is nobody to have switched it off.
      if (facts.workspaces == WorkspacesFact.some &&
          !facts.featureEnabled(WorkspaceFeature.instanceWizard)) {
        return const RouteDecision.go('/server', RouteReason.featureOff);
      }
      return const RouteDecision.stay();
    case RouteClass.workspace:
    case RouteClass.unknown:
      break;
  }

  switch (facts.workspaces) {
    case WorkspacesFact.loading:
      return const RouteDecision.stay();
    case WorkspacesFact.none:
      // First run opens the personal home with discovery and invitation entry.
      return const RouteDecision.go(
          kMeHome, RouteReason.noWorkspace);
    case WorkspacesFact.unavailable:
      // Not "none": the chooser shows the failure and offers the retry;
      // onboarding would demand a creation over an unknown state.
      return const RouteDecision.go(
          '/profiles', RouteReason.workspacesUnavailable);
    case WorkspacesFact.some:
      break;
  }

  if (_beforeBusiness(facts, path) case final hop?) return hop;
  // #1823 — a space is entered, never assumed: without one of THIS
  // person's to return to, the account's own home opens instead.
  switch (facts.space) {
    case SpaceFact.loading:
    case SpaceFact.chosen:
      return const RouteDecision.stay();
    case SpaceFact.none:
      return const RouteDecision.go(kMeHome, RouteReason.noSpaceChosen);
  }
}

/// What comes before every page of the business: where it is now when it has moved, then the waiting room (0052) until the validators
/// approve. Account pages stay reachable, the person may be active in another workspace and switch to it. Null: the business opens.
RouteDecision? _beforeBusiness(RouteFacts facts, String path) {
  if (movedGate(facts, path) case final moved?) return moved;
  final atPending = path == '/pending';
  if (facts.membership == MembershipFact.pending) {
    return atPending
        ? const RouteDecision.stay()
        : const RouteDecision.go('/pending', RouteReason.membershipPending);
  }
  return atPending ? RouteDecision.go(facts.home, RouteReason.notPending) : null;
}

/// Follows [resolveDestination] to its fixed point. The router calls this
/// so one navigation is one redirect; a location seen twice is a loop,
/// which is averted by staying put (and reported, so a test can fail on
/// it) rather than handed to GoRouter's redirect limit.
RouteDecision settleDestination(RouteRequest request, RouteFacts facts) {
  final first = resolveDestination(request, facts);
  if (first.stays) return first;
  final seen = <String>{request.location};
  var hop = first;
  while (true) {
    final target = RouteRequest.parse(hop.redirect!);
    if (!seen.add(target.location)) return const RouteDecision._averted();
    final next = resolveDestination(target, facts);
    if (next.stays) return RouteDecision.go(hop.redirect!, first.reason);
    hop = next;
  }
}

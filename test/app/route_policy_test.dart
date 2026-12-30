// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1650 — the route policy resolves every entry state to ONE exact
// destination, for a stated reason, and the destination is never itself
// redirected. Each row is a request, the facts, the first hop and — when
// the hops go further — where they settle. The fixed-point property over
// every route and every fact lives in route_policy_grid_test.dart; this
// is the table a person reads to know what the app does.
import 'package:deskilo/app/route_policy.dart';
import 'package:deskilo/core/instance/app_compatibility.dart';
import 'package:deskilo/core/instance/schema_compatibility.dart';
import 'package:deskilo/features/mcp/providers/business_moved_providers.dart' show MovedFact;
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

bool _wizardOff(WorkspaceFeature f) => f != WorkspaceFeature.instanceWizard;

const out = RouteFacts(auth: AuthFact.signedOut);
const member = RouteFacts(auth: AuthFact.signedIn);
const zero = RouteFacts(auth: AuthFact.signedIn, workspaces: WorkspacesFact.none);
const noSpace = RouteFacts(auth: AuthFact.signedIn, space: SpaceFact.none);
const movedAway = RouteFacts(auth: AuthFact.signedIn, moved: MovedFact.pageFirst);
const pendingA = RouteFacts(auth: AuthFact.signedIn, membership: MembershipFact.pending);
const unconsented = RouteFacts(auth: AuthFact.signedIn, privacy: PrivacyFact.notAccepted);
const profileDown = RouteFacts(auth: AuthFact.signedIn, privacy: PrivacyFact.unavailable);
const listDown = RouteFacts(auth: AuthFact.signedIn, workspaces: WorkspacesFact.unavailable);
const behindOut = RouteFacts(auth: AuthFact.signedOut, schema: SchemaCompatibility.behind);
const behindIn = RouteFacts(auth: AuthFact.signedIn, schema: SchemaCompatibility.behind);
const behindLocked = RouteFacts(auth: AuthFact.signedIn, schema: SchemaCompatibility.behind, kiosk: KioskFact.locked);
const hostBehind = RouteFacts(auth: AuthFact.signedIn, hostSchema: SchemaCompatibility.behind);
const hostBehindOut = RouteFacts(auth: AuthFact.signedOut, hostSchema: SchemaCompatibility.behind);
const hostRefuses = RouteFacts(auth: AuthFact.signedIn, appFloor: AppFloorVerdict.accepted, hostAppFloor: AppFloorVerdict.below);
const gate = RouteFacts(auth: AuthFact.signedIn, kiosk: KioskFact.gatePending);
const locked = RouteFacts(auth: AuthFact.signedIn, kiosk: KioskFact.locked);
const released = RouteFacts(auth: AuthFact.signedIn, kiosk: KioskFact.released);

typedef Row = (String name, String at, RouteFacts facts, String? first, RouteReason? why, String? settled);

Row stay(String name, String at, RouteFacts facts) => (name, at, facts, null, null, null);
Row go(String name, String at, RouteFacts facts, String to, RouteReason why, {String? settled}) =>
    (name, at, facts, to, why, settled);

final rows = <Row>[
  // signed out
  go('signed out: a workspace route asks to sign in', '/reserve', out, '/auth', RouteReason.signInRequired),
  stay('signed out: the server chooser is reachable', '/server', out),
  stay('signed out: the help is reachable', '/help', out),
  stay('signed out: the privacy page is reachable', '/privacy', out),
  stay('signed out: the wizard authorises itself', '/server/new-instance', out),
  go('signed out: an account page asks to sign in', '/profiles', out, '/auth', RouteReason.signInRequired),
  go('signed out: an unknown route is refused to sign-in', '/nowhere', out, '/auth', RouteReason.unknownRoute),
  go('signed out: the schema notice with a current schema', '/server-update', out, '/reserve', RouteReason.schemaCurrent, settled: '/auth'),
  stay('still loading: nothing moves', '/money', const RouteFacts(auth: AuthFact.loading)),
  // the #1649 states own the sign-in screen
  go('verification required: the target waits', '/reserve', const RouteFacts(auth: AuthFact.verificationRequired), '/auth', RouteReason.signInRequired),
  stay('verification required: stays on sign-in', '/auth', const RouteFacts(auth: AuthFact.verificationRequired)),
  go('recovery in progress: the target waits', '/money', const RouteFacts(auth: AuthFact.recoveryInProgress), '/auth', RouteReason.signInRequired),
  stay('recovery in progress: stays on sign-in', '/auth', const RouteFacts(auth: AuthFact.recoveryInProgress)),
  // signed in
  go('signed in on sign-in goes home', '/auth', member, '/reserve', RouteReason.alreadySignedIn),
  go('signed in on sign-in returns to the validated target', '/auth', const RouteFacts(auth: AuthFact.signedIn, home: '/money'), '/money', RouteReason.alreadySignedIn),
  // #3235 — the demo entry is public, for a signed-in person too, and the
  // older `/auth?demo=1` link opens it instead of the sign-in screen.
  stay('signed out: the demo entry is reachable', '/demo', out),
  stay('signed in: the demo entry is reachable', '/demo', member),
  stay('signed in: the demo entry keeps its link', '/demo?space=pezenas&persona=owner&to=%2Ffeatures', member),
  stay('not accepted yet: the demo entry is a public entry', '/demo', unconsented),
  go('signed out: the older demo link opens the entry', '/auth?demo=1&space=leipzig&persona=member&to=/calendar', out, '/demo?space=leipzig&persona=member&to=%2Fcalendar', RouteReason.demoLink),
  go('signed in: the older demo link opens the entry, not the sign-in', '/auth?demo=1&space=leipzig&persona=member&to=/calendar', member, '/demo?space=leipzig&persona=member&to=%2Fcalendar', RouteReason.demoLink),
  go('older demo link: only validated values are kept', '/auth?demo=1&space=ws-real&to=https://evil.example&token=x', member, '/demo', RouteReason.demoLink),
  go('signed in: a plain sign-in still goes home', '/auth?foo=1', member, '/reserve', RouteReason.alreadySignedIn),
  go('kiosk locked: the demo entry is no way out of the lock', '/demo', locked, '/kiosk', RouteReason.kioskLocked),
  go('kiosk locked: the older demo link ends at the kiosk', '/auth?demo=1', locked, '/demo', RouteReason.demoLink, settled: '/kiosk'),
  go('kiosk gate pending: the demo entry waits behind the gate', '/demo', gate, '/kiosk-gate', RouteReason.kioskGate),
  stay('member: a workspace route opens', '/reserve', member),
  stay("member: a permission route is the guard's business", '/settings', member),
  // #4695 -- an unknown address is said on a page of its own, never a silent landing
  stay('unknown route stays: the not-found page names it', '/nowhere', member),
  go('the bare address opens the home', '/', member, '/reserve', RouteReason.unknownRoute),
  go('the bare address with no workspace settles on Me', '/', zero, '/reserve', RouteReason.unknownRoute, settled: '/me'),
  go('unknown route with no workspace settles on Me', '/nowhere', zero, '/me', RouteReason.noWorkspace),
  // consent
  go('not accepted: a workspace route asks for consent', '/reserve', unconsented, '/consent', RouteReason.consentRequired),
  go('not accepted: an account page asks for consent', '/profiles', unconsented, '/consent', RouteReason.consentRequired),
  stay('not accepted: the help stays open', '/help', unconsented),
  stay('not accepted: the server chooser stays open', '/server', unconsented),
  stay('not accepted: the consent itself stays', '/consent', unconsented),
  go('profile unavailable: its own reason, not a fresh acceptance', '/reserve', profileDown, '/consent', RouteReason.profileUnavailable),
  stay('profile unavailable: the consent screen stays (retry lives there)', '/consent', profileDown),
  go('accepted: the consent bounces home', '/consent', member, '/reserve', RouteReason.consentAlreadyGiven),
  stay('accepted: reviewing the consent stays', '/consent?review=1', member),
  stay('profile loading: nothing moves', '/reserve', const RouteFacts(auth: AuthFact.signedIn, privacy: PrivacyFact.loading)),
  // zero workspaces
  go('no workspace: a workspace route goes to Me', '/reserve', zero, '/me', RouteReason.noWorkspace),
  stay('no workspace: Me opens', '/me', zero),
  stay('no workspace: the account pages open', '/profiles', zero),
  stay('no workspace: linked accounts open', '/linked-accounts', zero),
  stay('no workspace: the server chooser opens', '/server', zero),
  stay('no workspace: the help opens', '/help', zero),
  stay('no workspace: onboarding opens', '/onboarding?first=1', zero),
  stay('no workspace: the join scanner opens', '/scan-join', zero),
  // #2521 — the person's settings and the device diagnostics are no
  // workspace's: they open before any workspace and while pending.
  stay('no workspace: the account settings open', '/settings', zero),
  stay('no workspace: the device diagnostics open', '/developer', zero),
  stay('pending: the account settings stay open', '/settings', pendingA),
  stay('no workspace: the wizard is not behind a workspace flag', '/server/new-instance', const RouteFacts(auth: AuthFact.signedIn, workspaces: WorkspacesFact.none, featureEnabled: _wizardOff)),
  stay('instance admin without membership reviews the server', '/server', zero),
  stay('workspaces loading: nothing moves', '/reserve', const RouteFacts(auth: AuthFact.signedIn, workspaces: WorkspacesFact.loading)),
  // unavailable is not "none"
  go('unavailable: the chooser, never a creation demand', '/reserve', listDown, '/profiles', RouteReason.workspacesUnavailable),
  stay('unavailable: the chooser stays', '/profiles', listDown),
  stay('unavailable: a deliberate onboarding visit still opens', '/onboarding', listDown),
  // with a workspace
  go('first-run onboarding bounces once a workspace exists', '/onboarding?first=1', member, '/reserve', RouteReason.firstRunDone),
  stay('a deliberate onboarding visit is never hijacked', '/onboarding', member),
  go('wizard off in the workspace sends to the server screen', '/server/new-instance', const RouteFacts(auth: AuthFact.signedIn, featureEnabled: _wizardOff), '/server', RouteReason.featureOff),
  stay('wizard on opens', '/server/new-instance', member),
  // pending A / active B
  go('pending: a workspace route waits', '/reserve', pendingA, '/pending', RouteReason.membershipPending),
  go('pending: money waits too', '/money', pendingA, '/pending', RouteReason.membershipPending),
  stay('pending: the waiting room stays', '/pending', pendingA),
  stay('pending: the help stays open', '/help', pendingA),
  stay('pending: the account pages stay open', '/profiles', pendingA),
  stay('pending: switching identity stays open', '/linked-accounts', pendingA),
  // a business that has moved to another server
  go('moved: its page comes before anything of the business', '/money', movedAway, '/moved', RouteReason.businessMoved),
  stay('moved: its page stays', '/moved', movedAway),
  stay('moved: the page of the move stays open for its owner', '/settings/business-move', movedAway),
  stay('moved: the question about the old records too', '/settings/old-records', movedAway),
  stay('gone: the page of a business nobody belongs to any more opens without a business', '/moved/ws-gone', const RouteFacts(auth: AuthFact.signedIn, space: SpaceFact.none)),
  stay('moved: the data of the person stays open', '/me/data', movedAway),
  stay('moved: the account pages stay open', '/profiles', movedAway),
  go('moved: whoever still waits reads it too', '/pending', const RouteFacts(auth: AuthFact.signedIn, membership: MembershipFact.pending, moved: MovedFact.pageFirst), '/moved', RouteReason.businessMoved),
  stay('moved and looked into: the business opens', '/money', const RouteFacts(auth: AuthFact.signedIn, moved: MovedFact.lookedInto)),
  go('not moved, at rest or not: the page of a move bounces home', '/moved', const RouteFacts(auth: AuthFact.signedIn, moved: MovedFact.here), '/reserve', RouteReason.notMoved),
  stay('not known yet: nobody is sent anywhere', '/money', const RouteFacts(auth: AuthFact.signedIn)),
  go('active in B: the waiting room bounces home', '/pending', member, '/reserve', RouteReason.notPending),
  stay('no membership row: nothing moves', '/reserve', const RouteFacts(auth: AuthFact.signedIn, membership: MembershipFact.none)),
  // #1823 — a space is entered, never assumed
  go('no space of mine to return to: Me', '/reserve', noSpace, '/me', RouteReason.noSpaceChosen),
  go('no space chosen: sign-in lands on Me', '/auth', noSpace, '/reserve', RouteReason.alreadySignedIn, settled: '/me'),
  stay('no space chosen: Me opens', '/me', noSpace),
  stay('no space chosen: the account pages open', '/linked-accounts', noSpace),
  stay('the chosen space still resolving: nothing moves', '/reserve', const RouteFacts(auth: AuthFact.signedIn, space: SpaceFact.loading)),
  go('pending and no space chosen: the waiting room first', '/reserve', const RouteFacts(auth: AuthFact.signedIn, membership: MembershipFact.pending, space: SpaceFact.none), '/pending', RouteReason.membershipPending),
  // kiosk
  go('kiosk gate pending owns every route', '/help', gate, '/kiosk-gate', RouteReason.kioskGate),
  stay('kiosk gate stays', '/kiosk-gate', gate),
  go('kiosk locked collapses to the kiosk', '/reserve', locked, '/kiosk', RouteReason.kioskLocked),
  stay('kiosk locked stays', '/kiosk', locked),
  go('kiosk rejected leaves the kiosk view', '/kiosk', released, '/reserve', RouteReason.kioskReleased),
  go('a regular member never lands on the kiosk', '/kiosk', member, '/reserve', RouteReason.kioskReleased),
  go('a regular member never lands on the gate', '/kiosk-gate', member, '/reserve', RouteReason.kioskReleased),
  // schema behind
  go('behind: every route goes to the notice', '/money', behindIn, '/server-update', RouteReason.schemaBehind),
  go('behind, signed out: the notice, not sign-in', '/auth', behindOut, '/server-update', RouteReason.schemaBehind),
  stay('behind: the server screen is the way out', '/server', behindOut),
  stay('behind: the wizard is the way out', '/server/new-instance', behindOut),
  stay('behind: the notice stays', '/server-update', behindIn),
  // #3247 — the Demo runs on no server: a skew does not lock it out.
  stay('behind, signed out: the demo entry opens', '/demo', behindOut),
  stay('behind, signed in: the demo entry opens', '/demo?space=pezenas&persona=owner', behindIn),
  go('behind, signed out: the older demo link opens the entry, not the notice', '/auth?demo=1&space=leipzig', behindOut, '/demo?space=leipzig', RouteReason.demoLink),
  go('behind, signed in: the older demo link opens the entry, not the notice', '/auth?demo=1', behindIn, '/demo', RouteReason.demoLink),
  go('behind: a plain sign-in is still the notice', '/auth?foo=1', behindOut, '/server-update', RouteReason.schemaBehind),
  go('behind: the live routes still go to the notice', '/reserve', behindIn, '/server-update', RouteReason.schemaBehind),
  go('behind, kiosk locked: the lock decides first, and the pad (a live route) ends at the notice', '/demo', behindLocked, '/kiosk', RouteReason.kioskLocked, settled: '/server-update'),
  go('current: the notice bounces home', '/server-update', member, '/reserve', RouteReason.schemaCurrent),
  // #3729 — the installation hosting the workspace is behind, the account's own is not.
  go('host behind: a workspace route goes to the notice', '/money', hostBehind, '/server-update', RouteReason.hostSchemaBehind),
  go('host behind: the live routes go to the notice', '/reserve', hostBehind, '/server-update', RouteReason.hostSchemaBehind),
  stay('host behind: the notice stays', '/server-update', hostBehind),
  stay('host behind: Me stays reachable', '/me', hostBehind),
  stay('host behind: the account pages stay reachable', '/profiles', hostBehind),
  stay('host behind: the server screen is the way out', '/server', hostBehind),
  stay('host behind: the help stays', '/help', hostBehind),
  stay('host behind: the demo entry opens', '/demo', hostBehind),
  stay('host behind, signed out: sign-in is not blocked', '/auth', hostBehindOut),
  go('host current: the notice bounces home', '/server-update', const RouteFacts(auth: AuthFact.signedIn, hostSchema: SchemaCompatibility.current), '/reserve', RouteReason.schemaCurrent),
  go('host unknown: nothing is gated', '/server-update', member, '/reserve', RouteReason.schemaCurrent),
  // #3726 — the installation hosting the workspace refuses this app, the account's own does not.
  go('host refuses the app: a workspace route goes to the app notice', '/money', hostRefuses, '/app-update', RouteReason.hostAppBelowFloor),
  stay('host refuses the app: the notice stays', '/app-update', hostRefuses),
  stay('host refuses the app: Me stays reachable', '/me', hostRefuses),
  stay('host refuses the app: the server screen is the way out', '/server', hostRefuses),
  stay('host refuses the app: the demo entry opens', '/demo', hostRefuses),
  go('host accepts the app: the app notice bounces home', '/app-update', const RouteFacts(auth: AuthFact.signedIn, hostAppFloor: AppFloorVerdict.accepted), '/reserve', RouteReason.appAccepted),
  stay('host floor unknown (the default): nothing is gated', '/money', const RouteFacts(auth: AuthFact.signedIn)),
];

void main() {
  for (final (name, at, facts, first, why, settled) in rows) {
    test(name, () {
      final request = RouteRequest.parse(at);
      final hop = resolveDestination(request, facts);
      expect(hop.redirect, first, reason: 'first hop from $at');
      expect(hop.reason, why);
      final end = settleDestination(request, facts);
      expect(end.reason, isNot(RouteReason.loopAverted));
      expect(end.redirect, settled ?? first, reason: 'where $at settles');
      final landing = end.redirect ?? at;
      expect(resolveDestination(RouteRequest.parse(landing), facts).redirect,
          isNull, reason: '$landing is redirected again — a loop by another name');
    });
  }
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — the router's one global redirect. The rules live in
// route_policy.dart as a pure function over facts, and who may open which
// workspace screen in route_access.dart; this file only collects the facts
// and asks. Building them reads; nothing here writes except what a redirect
// holds for the page it lands on (an invitation link, an accounting
// sign-in, the reason a page was closed: #4866) and a signed-out request.
//
// Navigation policy, not security: the backend stays authoritative.
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/backend/app_floor.dart';
import '../core/backend/schema_version.dart';
import '../core/instance/app_compatibility.dart';
import '../core/instance/schema_compatibility.dart';
import '../core/looking_around/look_providers.dart' show lookingAroundProvider;
import '../core/navigation/routes.dart' show Routes, kHomeAddress;
import '../features/auth/providers/auth_providers.dart';
import '../features/calendar/providers/calendar_view_request.dart' show CalendarAddressWords;
import '../features/kiosk/providers/kiosk_mode.dart';
import '../features/mcp/providers/business_moved_providers.dart';
import '../features/members/domain/whatsapp_group_address.dart';
import '../features/money/application/arrived_accounting_sign_in.dart';
import '../features/money/domain/accounting_sign_in_return.dart';
import '../features/profile/providers/profile_providers.dart';
import '../features/workspace/application/pending_invitation.dart';
import '../features/workspace/domain/member.dart';
import '../features/workspace/domain/workspace_feature.dart';
import '../features/workspace/providers/workspace_providers.dart';
import '../features/workspace/providers/workspace_schema_providers.dart';
import 'decisions_access.dart';
import 'entry_intent.dart';
import 'entry_intents.dart';
import 'entry_resumption.dart';
import 'page_waits.dart';
import 'resume_places.dart';
import 'route_access.dart';
import 'route_env.dart';
import 'route_policy.dart';

/// Where [state] is redirected, or null to stay.
String? appRedirect(RouteEnv env, GoRouterState state) {
  final ref = env.ref;
  if (!ref.mounted) return null; // a rebuilt router may be asked once more
  // #1652 — an invitation link opened from outside: the link (and the
  // code in it) leaves the location at once, is held in memory for
  // the join field, and Join is selected. Nothing is joined here.
  if (isInvitationLink(state.uri)) {
    ref
        .read(arrivedInvitationsProvider)
        .hold(Uri(scheme: 'deskilo', host: 'join', query: state.uri.query)
            .toString());
    return const EntryIntent.join('invitation-link').destination;
  }
  // The QR code of a WhatsApp group names its page: from here on it is an address like any other, which waits through a sign-in.
  if (WhatsappGroupAddress.of(state.uri) case final group?) {
    return Routes.whatsappGroupOf(group.groupId, workspaceId: group.workspaceId);
  }
  // #3906 — an accounting target's sign-in sent back: its code and state
  // leave the address at once and are held in memory for the page that
  // completes it, which can then wait through a sign-in like any page.
  if (SignInReturn.fromUri(state.uri) case final back?) {
    ref.read(arrivedAccountingSignInProvider).hold(back);
    return accountingSignInReturnPath;
  }
  final intent = ref.read(entryIntentsProvider);
  final auth = ref.read(authStateProvider);
  // Nothing else is read until the session is known: a read flushes a
  // provider the scheduler is about to rebuild, and while a scope is
  // being updated that is a rebuild twice in one frame. The policy
  // knows AuthFact.loading for its table; the router never sends it.
  if (auth.isLoading) return null;
  if (ref.read(lookingAroundProvider) && !isOpenToVisitors(state.uri.path)) return env.closed(RouteRefusal.notForVisitors);
  ref.read(pageWaitsProvider).asks(state.uri.path);
  // A cold start opens where the account was last; the policy then
  // decides about that location as about any other.
  if (startRedirect(ref, state.uri) case final start?) return start;
  final facts = _factsOf(env, intent, signedIn: auth.value != null);
  final request =
      RouteRequest(state.uri.path, query: state.uri.queryParameters);
  final decision = settleDestination(request, facts);
  if (_asksNothing(intent)) env.sentHome(decision.redirect);
  // #1650 — the one write the redirect asks for: a signed-out
  // person's request, kept as the place to come back to. Spending
  // happens on arrival (entry_resumption.dart), never here.
  if (decision.reason == RouteReason.signInRequired) {
    captureRequest(ref, state.uri, intent);
  }
  if (decision.redirect == null) {
    if (env.homeFrom(state.uri) case final home?) return home;
  }
  // #4866 — a page the person's role does not open: their own start page,
  // with the word why.
  return decision.redirect ?? _refusedByPermissions(env, facts, state.uri);
}

/// Beyond what every member has, a screen opens only for someone who
/// holds one of its permissions (route_access.dart); whoever does not is sent
/// to their start page. Until the rights are known the page waits: a
/// delegate's grants arrive with the roles, and a deep link must not bounce.
String? _refusedByPermissions(RouteEnv env, RouteFacts facts, Uri at) {
  final path = at.path;
  final admitted = facts.membership == MembershipFact.active || facts.membership == MembershipFact.loading;
  if (!admitted || !asksForRight(path)) return null;
  if (_isKioskAccount(env, env.ref.read(myMemberProvider).value)) return null;
  return env.refusedOrWaits(
    path,
    () => mayOpen(path, env.permissions) || path == Routes.events && env.ref.read(readsDecisionsProvider)
        ? null
        : RouteRefusal.notOpen,
    // the alerts in the calendar have a page of their own for who decides and does not open the calendar
    (refusal) => path == Routes.calendar && at.queryParameters[CalendarAddressWords.view] == CalendarAddressWords.alerts && env.ref.read(readsDecisionsProvider)
        ? Routes.events
        : env.closed(refusal),
  );
}

bool _isKioskAccount(RouteEnv env, Member? me) =>
    me != null && me.isKiosk && env.featureEnabled(WorkspaceFeature.kioskMode);

RouteFacts _factsOf(
  RouteEnv env,
  EntryIntent? intent, {
  required bool signedIn,
}) {
  final ref = env.ref;
  final profile = ref.read(myProfileProvider);
  final workspaces = ref.read(myWorkspacesProvider);
  final member = ref.read(myMemberProvider);
  final chosen = ref.read(activeWorkspaceIdProvider);
  final me = member.value;
  final kioskAccount = _isKioskAccount(env, me);
  return RouteFacts(
    schema: ref.read(schemaCompatibilityProvider).value ??
        SchemaCompatibility.unknown,
    hostSchema:
        ref.read(currentWorkspaceInstallationSchemaProvider)?.verdict ??
            SchemaCompatibility.unknown,
    hostAppFloor:
        ref.read(currentWorkspaceInstallationSchemaProvider)?.floor ??
            AppFloorVerdict.unknown,
    appFloor: ref.read(appFloorProvider).value ?? AppFloorVerdict.unknown,
    auth: signedIn ? AuthFact.signedIn : AuthFact.signedOut,
    privacy: privacyFactOf(
        loading: profile.isLoading,
        // #4414 kept: a redirect's fact, not a view
        failed: profile.hasError,
        accepted: profile.value?.privacyAcceptedVersion ==
            ref.read(requiredPrivacyVersionProvider)),
    // A list being REFRESHED is loading, whatever it held before: the
    // signed-out answer is an empty list, and reading it as "none"
    // in the frame after sign-in sent everybody through onboarding.
    workspaces: workspacesFactOf(
        loading: workspaces.isLoading,
        count: workspaces.value?.length,
        // #4414 kept: a redirect's fact, not a view
        failed: workspaces.hasError),
    membership: member.isLoading && !member.hasValue
        ? MembershipFact.loading
        : switch (me?.status) {
            null => MembershipFact.none,
            MemberStatus.active => MembershipFact.active,
            MemberStatus.pending => MembershipFact.pending,
            _ => MembershipFact.inactive,
          },
    space: spaceFactOf(
        resolving: chosen.isLoading, // #1823: a refresh is not an answer
        chosen: chosen.value,
        spaces: [...?workspaces.value?.map((w) => w.id)]),
    kiosk: !kioskAccount
        ? KioskFact.notKiosk
        : switch (ref.read(kioskModeProvider)) {
            KioskModeDecision.pending => KioskFact.gatePending,
            KioskModeDecision.accepted => KioskFact.locked,
            KioskModeDecision.rejected => KioskFact.released,
          },
    moved: ref.read(movedFactProvider),
    featureEnabled: env.featureEnabled,
    home: _asksNothing(intent) ? env.home : intent!.destination!,
  );
}

/// Whether [intent] names no page: nothing was asked for, or only the business itself.
bool _asksNothing(EntryIntent? intent) => switch (intent?.destination) {
      null || kHomeAddress => true,
      _ => false,
    };

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Route-registry contract (#1863): a route cannot be added, duplicated
// or ungated silently.
//
// It used to pin how many times `GoRoute(` was spelled in router.dart. A
// count stays the same when a route's path changes or its
// `featureEnabled(...)` redirect goes missing, and moves when a
// correct refactor re-spells a route. This reads the routes the live
// GoRouter registers and resolves a deep link to each through every
// redirect it really has.
//
// Adding a route? Still walk the checklist:
//  1. If the surface belongs to a WorkspaceFeature: `featureEnabled`
//     redirect on the route AND the hidden entry point.
//  2. A RouteRule in lib/app/route_classes.dart
//     (route_policy_registry_test).
//  3. The Features screen itself stays ungated — always reachable.
import 'dart:io';

import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/router_paths.dart';
import '../helpers/which_me.dart';

/// #2521 — the STRUCTURAL workspace routes: always on, because switching
/// one off would lock the owner out of running the space or leave the
/// product with nothing to do. Reviewed 2026-10-25 (decision on #2521).
/// Each names why no flag may own it; its sub-options keep their flags.
const Map<String, String> _structural = {
  '/messages': 'the landing and fallback route; pending requests arrive here',
  '/plan': 'alias of /reserve',
  '/pending': 'the waiting room exists before a membership, so no flag is read',
  '/moved': 'the server let the business go, so its page shows whatever functions the business had switched on',
  '/workspace-code': 'joining by invitation is infrastructure (#917, #1652)',
  '/whatsapp-group/:workspaceId/:groupId':
      'the printed code can name another business than the open one: the server asks that one for the function, and the page says so',
  '/business-privacy': 'Privacy & data from the sidebar, in the shell (#4057)',
  '/features': 'the switch that turns everything back on (#1327)',
  '/workspace-settings': 'the identity every money and date rule reads',
  '/settings/units': 'the units every picker reads, whatever the units feature says (#4485)',
  '/settings/master-data': 'opens only the existing screens, each behind its own flag; the units are always among them (#4485)',
  '/settings/customer-links': 'a business is asked to confirm it is another business\'s customer whether or not it invoices: the answer is never switched off with a feature of its own (#4168)',
  '/reports': 'its documents section is part of workspace settings (#2301)',
  '/members': 'admission and roles cannot be managed without it',
  '/members/:id': 'one member of /members, beside its table (#3618)',
  '/validation': 'admission and every pending request run through it',
  '/settings/assistants':
      'narrows assistant exposure; not behind mcpAccess (#1826)',
  '/settings/assistant-setup':
      'turns assistants on; not behind mcpAccess (#1827)',
  '/settings/public-page':
      'owner only: withdrawing the page switches publicListings off, and '
      'its editor is where the next publication is prepared (#3870)',
  '/settings/system-date': 'owner only: a test business that stands on a chosen date finds the way back to real time here, whatever is switched off',
};

/// The structural routes a deep link never stays on: the alias resolves
/// to its target, the waiting room opens only for a pending member, and the page of a
/// move only for a business that has moved.
const Set<String> _structuralRedirects = {'/plan', '/pending', '/moved'};

/// The routes outside any workspace, by class: an account page (the
/// person's own, no workspace decides it), a device page, a public entry
/// (reachable signed out) or the platform (the instance operator's). No
/// workspace flag can own them.
const Map<String, String> _notWorkspace = {
  '/me': 'account',
  '/me/calendar': 'account -- the person\'s own calendar, always there; the person hides it in their settings (#4758)',
  '/onboarding': 'account',
  '/settings':
      'account — sign-out and status; workspace sections gate inside (#2521)',
  '/profiles': 'account',
  '/server': 'entry',
  '/developer': 'device — local trace diagnostics (#144, #2521)',
  '/help': 'entry',
  '/privacy': 'entry',
  '/me/formats': 'account — the person\'s own Region & formats, from Me (#3697)',
  '/linked-accounts': 'account',
  '/organisation/:id/overview': 'account — an organisation\'s houses side by side, across businesses (#4007)',
  '/scan-join': 'account',
  '/member-before': 'account',
  '/moved/:business': 'account — where a business is whose old records are gone here: the person belongs to it no more',
  '/mcp/confirm/:id': 'account',
  '/assistants': 'account',
  '/database/assistant-approvals': 'account',
  // #1827 B — installation-wide; the server (0341) refuses everyone else.
  '/installation/assistants': 'platform',
  // #4731 — installation-wide; the server (1127) refuses everyone else.
  '/installation/diagnostics': 'platform',
  // a test business whose day is stuck; the server refuses the date to everybody it does not concern
  '/settings/system-date/:business': 'platform',
  '/oauth/consent': 'account',
  '/account-activity': 'account',
  '/discover': 'entry',
  // #3235 — the demo's public entry: the demoMode flag is answered on the
  // page itself, which says so instead of redirecting.
  '/demo': 'entry',
  // the made-up businesses this server shows to anybody
  '/look': 'entry',
  // #2211 — readable by anyone, signed in or not.
  '/p/:id': 'entry',
  '/connections': 'account',
  '/account-messages': 'account',
  '/applications': 'account',
  // #1865 — the account's own recordings on this device; starting one is
  // gated by taskRecorder inside the screen.
  '/task-recorder': 'account',
  '/task-wizard': 'account',
  // #2388 — pages opened over an account screen.
  '/me/messages/starred': 'account',
  '/me/messages/new-group': 'account',
  '/account-activity/history': 'account',
  '/help/support-bundle': 'entry',
  // #1872 — the local workbench: no account, no workspace, no flag.
  '/task-workbench': 'device',
};

/// The pages the new Me has and the old one does not: all of them the account's own, behind no workspace's flag.
const Set<String> _onlyNewMe = {
  '/me/account',
  '/me/account/connections',
  '/me/account/linked',
  '/me/account/personal',
  '/me/account/privacy',
  '/me/data',
  '/me/discover',
  '/me/messages',
  '/me/messages/new',
  '/me/messages/:ref',
  '/me/spaces',
  '/me/spaces/manage',
};

/// The addresses of the old Me that lead on to the page of the new one which holds the same.
const Set<String> _movedByNewMe = {
  '/profiles',
  '/linked-accounts',
  '/connections',
  '/account-messages',
  '/account-activity',
};

/// The route table under each of the two Mes: the installation decides which one it is, and both are reviewed.
final _bothMes = [
  (name: 'the old Me', me: oldMe(), open: _openWithEveryFeatureOff),
  (name: 'the new Me', me: newMe(), open: _openWithEveryFeatureOff.difference(_movedByNewMe).union(_onlyNewMe)),
];

/// What an owner can still open with EVERY feature switched off: the
/// structural workspace routes and the routes outside any workspace.
/// A route that joins this set lost its feature gate, or was added
/// without one; a route that leaves it gained one. Either way the change
/// is a decision, so it is written above with its reason.
final Set<String> _openWithEveryFeatureOff = {
  ..._structural.keys.where((p) => !_structuralRedirects.contains(p)),
  ..._notWorkspace.keys,
};

void main() {
  for (final which in _bothMes) {
    testWidgets('${which.name}: the router registers every path once', (tester) async {
      final app = await bootRouter(tester, me: which.me);
      final paths = registeredRoutePaths(app.router.configuration.routes);
      final seen = <String>{};
      final twice = [
        for (final p in paths)
          if (!seen.add(p)) p,
      ];
      expect(paths, isNotEmpty);
      expect(twice, isEmpty, reason: 'registered more than once: $twice');
    });
  }

  for (final which in _bothMes) {
    testWidgets('${which.name}: with every feature off, only the reviewed routes open', (
      tester,
    ) async {
      final app = await bootRouter(
        tester,
        me: which.me,
        featureFlags: {for (final f in WorkspaceFeature.values) f.dbKey: false},
      );
      final open = <String>{};
      for (final p in registeredRoutePaths(app.router.configuration.routes)) {
        final location = concreteRoute(p);
        if (await resolveRoute(app, location) == location) open.add(p);
      }
      expect(
        open.difference(which.open),
        isEmpty,
        reason:
            'these deep links open with every feature off — add the '
            "route's featureEnabled redirect, or review it into the set",
      );
      expect(
        which.open.difference(open),
        isEmpty,
        reason:
            'these no longer open with every feature off — remove '
            'them from the reviewed set',
      );
    });
  }

  for (final which in _bothMes) {
    testWidgets('${which.name}: each reviewed route has its class; a structural route that '
        'redirects lands on a structural one', (tester) async {
      final app = await bootRouter(
        tester,
        me: which.me,
        featureFlags: {for (final f in WorkspaceFeature.values) f.dbKey: false},
      );
      final registered = registeredRoutePaths(app.router.configuration.routes);
      expect(
        _structural.keys.where((p) => !registered.contains(p)),
        isEmpty,
        reason: 'a structural route the router does not register',
      );
      // The class each entry names is the class the route policy applies.
      for (final p in _structural.keys) {
        expect(classifyRoute(p), RouteClass.workspace, reason: p);
      }
      for (final p in _notWorkspace.keys) {
        expect(classifyRoute(p), isNot(RouteClass.workspace), reason: p);
      }
      for (final p in _structuralRedirects) {
        final landing = await resolveRoute(app, concreteRoute(p));
        expect(landing, isNot(p));
        expect(
          _structural.keys,
          contains(landing),
          reason: '$p lands on $landing',
        );
      }
    });
  }

  // #4422 — a screen names the page it opens by a `Routes` symbol; a
  // symbol whose path the router no longer registers is a dead link.
  for (final which in _bothMes) {
    testWidgets('${which.name}: every Routes symbol names a route the router registers', (
      tester,
    ) async {
      final app = await bootRouter(tester, me: which.me);
      final registered = registeredRoutePaths(app.router.configuration.routes);
      final source = File(
        'lib/core/navigation/routes.dart',
      ).readAsStringSync();
      expect(routeSymbolLocations(source), isNotEmpty);
      expect(
        unregisteredRouteSymbols(source, registered),
        isEmpty,
        reason: 'these Routes symbols name no registered route — rename '
            'the symbol with the route, or delete it',
      );
    });
  }

  test('a Routes symbol without a registered route is found', () {
    const fixture = '''
  static const settings = '/settings?tab=me';
  static const gone = '/no-such-page';
  static String thing(String id) => '/things/\$id';
  static String other(String id) =>
      '/others/\${Uri.encodeComponent(id)}/edit';
''';
    expect(
      unregisteredRouteSymbols(fixture, ['/settings', '/things/:id']),
      ['gone', 'other'],
    );
  });
}

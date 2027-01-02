// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #2493 — feature route list: the Me layer and public profiles.
// A route is one GoRoute and its RouteAccess here; router.dart only composes
// the lists.
//
// The `personalShell` flag decides the route TABLE, not a redirect: on, Me is
// one StatefulShellRoute with six branches — Today, Calendar, My spaces, Messages,
// Discover, My data (the last opened from the avatar menu, #4921) — each a route-owned destination with its own navigator,
// so a switch restores the branch's stack; off, `/me` is the four-tab shell
// exactly as before (a plain route, so pushing Me over pages stacked above it
// keeps working), and every other personal-shell address leads to the legacy
// screen that holds the same thing. The flag is WATCHED here: the router is
// rebuilt when it flips, which is the one way a route table changes.
import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/navigation/routes.dart';
import '../../features/auth/presentation/screens/linked_accounts_screen.dart';
import '../../features/auth/providers/auth_providers.dart';
import '../../features/directory/domain/conversation_link.dart';
import '../../features/directory/presentation/account_messenger_screen.dart';
import '../../features/directory/presentation/connections_screen.dart';
import '../../features/directory/presentation/directory_pages.dart';
import '../../features/me/domain/me_calendar.dart';
import '../../features/me/domain/me_typed_day.dart';
import '../../features/me/presentation/me_account_page.dart';
import '../../features/me/presentation/me_calendar_entry.dart';
import '../../features/me/presentation/me_calendar_screen.dart';
import '../../features/me/presentation/me_data_tab.dart';
import '../../features/me/presentation/me_discover.dart';
import '../../features/me/presentation/me_home_tab.dart';
import '../../features/me/presentation/me_messages_tab.dart';
import '../../features/me/presentation/me_personal_shell.dart';
import '../../features/me/presentation/me_shell.dart';
import '../../features/me/presentation/personal_branch_storage.dart';
import '../../features/me/presentation/personal_spaces_view.dart';
import '../../features/me/presentation/public_person_screen.dart';
import '../../features/me/providers/me_calendar_providers.dart';
import '../../features/me/providers/personal_return_providers.dart';
import '../../features/me/providers/personal_shell_providers.dart';
import '../../features/money/presentation/my_finances_route.dart';
import '../../features/money/presentation/screens/my_finances_screen.dart';
import '../../features/money/providers/asked_invoice_provider.dart';
import '../../features/profile/presentation/screens/personal_info_screen.dart';
import '../../features/profile/presentation/screens/privacy_screen.dart';
import '../../features/profile/presentation/screens/profiles_screen.dart';
import '../../features/profile/presentation/widgets/regional_formats_section.dart';
import '../../features/reservations/domain/my_reservations_composition.dart';
import '../../features/reservations/presentation/widgets/my_reservations_body.dart';
import '../../features/sessions/domain/my_sessions_list.dart';
import '../../features/sessions/presentation/my_sessions_list_section.dart';
import '../../features/sessions/providers/my_sessions_providers.dart';
import '../../features/workspace/providers/workspace_providers.dart';
import '../decisions_access.dart';
import '../route_env.dart';
import '../shell/space_entry.dart';
import 'me_adapters.dart';

/// Routes of the me feature.
List<RouteBase> meRoutes(RouteEnv env) => [
      if (env.ref.watch(personalShellEnabledProvider))
        _personalShell(env)
      else ...[
        ..._legacyMe(),
        // #4735 — the person's own calendar, a page of its own under the legacy shell; #4921: a destination of the
        // personal shell, below. #4758: always there unless the person hid it.
        _calendarRoute(env),
      ],
      GoRoute(
        path: '/p/:id',
        builder: (context, state) =>
            PublicPersonScreen(userId: state.pathParameters['id'] ?? ''),
      ), // #2211
    ];

/// A business of the person's calendar they are a member of, entered as from its card.
Future<void> _openMeBusiness(BuildContext context, WidgetRef ref, String businessId) async {
  final spaces = await ref.read(myWorkspacesProvider.future);
  if (!context.mounted) return;
  for (final space in spaces) {
    if (space.id == businessId) return enterSpace(context, ref, space);
  }
}

/// Opens a date of the person's calendar where it belongs: an invoice in their own finances of its business, work given to
/// them on their page Time, anything else in the business it is a date of.
Future<void> _openMeRecord(BuildContext context, WidgetRef ref, MeCalendarItem item) async {
  if (item.kind.received) {
    if (item.opensInvoice case final invoice?) {
      ref.read(askedInvoiceProvider.notifier).ask((workspaceId: item.businessId, invoiceId: invoice));
    }
    return unawaited(context.push(myFinancesRoute(workspaceId: item.businessId)));
  }
  final location = switch (item.kind) {
    MeCalendarKind.booking => Routes.reservation(Uri.encodeComponent(item.id)),
    MeCalendarKind.teaching => Routes.sessionRosterOf(Uri.encodeComponent(item.id)),
    MeCalendarKind.project when item.own => Routes.memberTime,
    MeCalendarKind.project => Routes.moneyProject(Uri.encodeComponent(item.id), tab: ProjectTab.work),
    MeCalendarKind.request || MeCalendarKind.decision => Routes.events,
    _ => null,
  };
  if (location == null) return;
  if (item.kind.onRequest) ref.read(askedThereProvider.notifier).came(item.businessId);
  final spaces = await ref.read(myWorkspacesProvider.future);
  if (!context.mounted) return;
  for (final space in spaces) {
    if (space.id == item.businessId) return enterSpace(context, ref, space, recordLocation: location);
  }
}

String _query(GoRouterState state, String key) =>
    state.uri.queryParameters[key] ?? '';

/// The four-tab shell at `/me` (#1823), and every personal-shell address
/// leading to the legacy screen that holds the same thing.
List<RouteBase> _legacyMe() => [
      // #4795 slice 9c -- without the personal shell, pages of their own,
      // ahead of `${MeTab.messages.path}/:ref`.
      for (final page in meMessagesPages) page.route(),
      GoRoute(
        path: MeTab.home.path,
        builder: (context, state) => MeShell(
          tab: MeTab.fromQuery(state.uri.queryParameters['tab']),
          link: state.uri.queryParameters[ConversationLink.parameter],
        ),
      ),
      GoRoute(path: MeTab.spaces.path, redirect: (context, state) => '/me'),
      GoRoute(
        path: personalSpacesManagePath,
        redirect: (context, state) => '/profiles',
      ),
      GoRoute(
        path: MeTab.discover.path,
        redirect: (context, state) => '/me?tab=discover',
      ),
      GoRoute(
        path: MeTab.messages.path,
        // #2556 — a link to one conversation is followed here too.
        redirect: (context, state) => withQuery('/me', {
          'tab': MeTab.messages.wire,
          ...pickQuery(state.uri, const [ConversationLink.parameter]),
        }),
      ),
      GoRoute(
        path: '${MeTab.messages.path}/new',
        redirect: (context, state) => withQuery('/account-messages',
            pickQuery(state.uri, const ['source', 'name'])),
      ),
      GoRoute(
        path: '${MeTab.messages.path}/:ref',
        redirect: (context, state) => withQuery('/account-messages', {
          ...pickQuery(state.uri, const ['source', 'name']),
          'recipient': state.pathParameters['ref'] ?? '',
        }),
      ),
      GoRoute(
        path: MeTab.data.path,
        redirect: (context, state) => withQuery(
            '/account-activity', pickQuery(state.uri, const ['workspace'])),
      ),
      GoRoute(path: MeTab.me.path, redirect: (context, state) => '/me?tab=me'),
      for (final (page, before) in const [
        ('connections', '/connections'),
        ('linked', Routes.linkedAccounts),
        ('privacy', Routes.privacy),
        ('personal', Routes.settingsPersonalInfo),
      ])
        GoRoute(path: '${MeTab.me.path}/$page', redirect: (context, state) => before),
      // #3697 — the person's own Region & formats: no business and no feature needed (they apply on every personal page)
      GoRoute(
        path: Routes.meFormats,
        builder: (context, state) => const RegionalFormatsScreen(mine: true),
      ),
    ];

/// A destination's page, keeping its scroll offsets beyond the shell.
PersonalBranchStorage _kept(MeTab tab, Widget page) =>
    PersonalBranchStorage(branch: tab.wire, child: page);

/// #4735 / #4921 -- the person's own calendar: gone (back to Me) while the person hides it.
GoRoute _calendarRoute(RouteEnv env) => GoRoute(
      path: MeCalendarEntry.path,
      redirect: (context, state) => env.ref.read(meCalendarEnabledProvider) ? null : '/me',
      // #4921 S8 -- `?day=2026-12-15` opens the calendar on that day
      builder: (context, state) => MeCalendarScreen(
        openBusiness: _openMeBusiness,
        openRecord: _openMeRecord,
        // #5236 -- a day that does not exist (`?day=2026-02-31`) opens today, never the day it would roll into
        day: MeTypedDay.ofAddress(_query(state, 'day')),
      ),
    );

/// Me's bare home, reached again after a stay in a space, lands where the
/// person entered the space from (personal_return_providers.dart).
String? _resume(RouteEnv env, GoRouterState state) {
  final uri = state.uri;
  if (!env.mounted) return null;
  if (uri.path != MeTab.home.path || uri.query.isNotEmpty) return null;
  return env.ref
      .read(personalReturnProvider)
      .resumeFor(env.ref.read(authStateProvider).value);
}

/// The personal shell: five branches, the account utility under Overview,
/// the conversation pages under Messages.
StatefulShellRoute _personalShell(RouteEnv env) =>
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) => MePersonalShell(
        navigationShell: navigationShell,
        path: state.uri.path,
      ),
      branches: [
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: MeTab.home.path,
              // A legacy `tab` names its destination; a return from a space
              // the place it was entered from.
              redirect: (context, state) =>
                  personalShellAddressOf(state.uri) ?? _resume(env, state),
              builder: (context, state) =>
                  _kept(MeTab.home, const MeHomeTab()),
              routes: [
                GoRoute(
                  path: 'account',
                  builder: (context, state) => const MeAccountPage(),
                  routes: [
                    GoRoute(
                      path: 'connections',
                      builder: (context, state) => const ConnectionsScreen(),
                    ),
                    GoRoute(
                      path: 'linked',
                      builder: (context, state) => const LinkedAccountsScreen(),
                    ),
                    // `/privacy` stays the page for whoever is not signed in, and a step of the consent
                    GoRoute(
                      path: 'privacy',
                      builder: (context, state) =>
                          PrivacyScreen(place: PrivacyPlace.me, myDataPath: meDataRoute(view: MeDataView.profile)),
                    ),
                    GoRoute(
                      path: 'personal',
                      builder: (context, state) => const PersonalInfoScreen(mine: true),
                    ),
                  ],
                ),
                GoRoute(
                  path: 'formats',
                  builder: (context, state) => const RegionalFormatsScreen(mine: true),
                ),
              ],
            ),
          ],
        ),
        // #4921 -- Calendar, the second destination.
        StatefulShellBranch(routes: [_calendarRoute(env)]),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: MeTab.spaces.path,
              // #2554 — every space my account names, by its host.
              builder: (context, state) =>
                  _kept(MeTab.spaces, const PersonalSpacesView()),
              routes: [
                // This server's spaces to manage: default, home site,
                // environments, the platform tools.
                GoRoute(
                  path: 'manage',
                  builder: (context, state) => const ProfilesScreen(),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: MeTab.messages.path,
              // #2556 — `?conversation=` selects one once its source says
              // it is this person's (ConversationLink).
              builder: (context, state) => _kept(
                MeTab.messages,
                MeMessagesTab(
                  link: state.uri.queryParameters[ConversationLink.parameter],
                ),
              ),
              routes: [
                // #4795 slices 9c and 9d -- a conversation about something,
                // a space's inquiries, the starred messages and a new group,
                // drawn beside the dock; listed first, so they match ahead
                // of `:ref`.
                for (final page in meMessagesPages)
                  page.route(under: MeTab.messages.path),
                GoRoute(
                  path: 'new',
                  // #2556 — a person or group picked here opens in the
                  // messenger's pane.
                  builder: (context, state) => AccountMessengerScreen(
                    source: _query(state, 'source'),
                    name: _query(state, 'name'),
                    handOffTo: MeTab.messages.path,
                  ),
                ),
                GoRoute(
                  path: ':ref',
                  builder: (context, state) => AccountMessengerScreen(
                    source: _query(state, 'source'),
                    recipient: state.pathParameters['ref'],
                    name: _query(state, 'name'),
                  ),
                ),
              ],
            ),
          ],
        ),
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: MeTab.discover.path,
              builder: (context, state) => _kept(
                MeTab.discover,
                // #4921 S7 -- a place opens in Me's peek
                MeDiscover(
                  focusSearch: state.uri.queryParameters['focus'] == 'search',
                  // #3554 — `?kind=` opens Discover narrowed to that kind.
                  initialKind: state.uri.queryParameters['kind'],
                  // #4921 S8 -- `?peek=place:<id>`: the place in the peek
                  peek: _query(state, MeDiscover.parameter),
                ),
              ),
            ),
          ],
        ),
        _dataBranch(),
      ],
    );

/// My data: the finances, the reservations with the classes, and what each business keeps about the person.
StatefulShellBranch _dataBranch() => StatefulShellBranch(
  routes: [
    GoRoute(
      path: MeTab.data.path,
      builder: (context, state) => _kept(
        MeTab.data,
        MeDataTab(
          view: MeDataView.fromQuery(state.uri.queryParameters['view']),
          workspaceId: state.uri.queryParameters['workspace'],
          finances: (viewOf) => MyFinancesScreen(
            workspaceId: state.uri.queryParameters['workspace'],
            viewOf: viewOf,
          ),
          // #3634 -- the person's classes under the place bookings of each tab
          reservations: (viewOf) => MyReservationsBody(
            viewOf: viewOf,
            tests: (ref) => ref.watch(myDevelopmentWorkspaceIdsProvider),
            beside: (
              businesses: (ref, query) => switch (ref.watch(shownMySessionsProvider(query))) {
                final read? => myReservationsBusinesses(read, nameOf: (row) => row.workspaceName),
                _ => const {},
              },
              list: (query, filter, orElse) => MySessionsListSection(
                query: query,
                tab: MySessionsTab.values.byName(filter.tab.name),
                source: filter.business?.source,
                workspaceId: filter.business?.id,
                orElse: orElse,
              ),
            ),
          ),
        ),
      ),
    ),
  ],
);

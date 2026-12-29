// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #1823 — the Me layer: the person's own home, owned by nobody else.
//
// Four tabs, reachable with zero workspaces: Home (my spaces), Discover,
// Messages and Me. The layer wears DesKilo's own ink-blue and never a
// workspace's colour or its development strip — that is decided above
// the navigator, by route (app/shell/layer_chrome.dart), so every page
// pushed from here wears it too.
//
// This is the shell of an installation that switched `personalShell` off; on, as it is unless somebody chose, the
// five-destination personal shell (me_personal_shell.dart) takes the same
// MeTab table and the router owns the selected destination.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/shell/shell_drawer.dart';
import '../../../core/backend/backend_settings.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/navigation_style.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/trace/trace_logger.dart';
import '../../../core/ui/adaptive/window_class.dart';
import '../../../core/ui/kit/page_title.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../l10n/app_localizations.dart';
import '../../directory/presentation/directory_screen.dart';
import '../../directory/providers/messenger_providers.dart';
import '../../profile/presentation/widgets/personal_avatar.dart';
import '../../workspace/application/pending_invitation.dart';
import '../domain/me_functions.dart';
import '../providers/me_providers.dart';
import 'me_account_tab.dart';
import 'me_calendar_entry.dart';
import 'me_home_tab.dart';
import 'me_messages_tab.dart';
import 'task_wizard_entry.dart';

/// The one table of Me's destinations: the wire name is the legacy `tab`
/// query value, [path] the personal shell's address. [legacy] is the
/// four-tab shell's bar order (the flag off); [destinations] the five
/// branches of the personal shell (the flag on); [me] is a tab in the first
/// and the account utility in the second. Each is one destination of the
/// bar, the drawer, the rail and the sidebar alike.
enum MeTab {
  home('home', 'me-tab-home', Icons.wb_sunny_outlined, Icons.wb_sunny, '/me'),
  // #4921 -- the person's calendar is one of the five destinations (owner, 11 Dec).
  calendar('calendar', 'me-tab-calendar', Icons.calendar_month_outlined, Icons.calendar_month, '/me/calendar'),
  spaces('spaces', 'me-tab-spaces', Icons.workspaces_outline,
      Icons.workspaces, '/me/spaces'),
  discover('discover', 'me-tab-discover', Icons.travel_explore_outlined,
      Icons.travel_explore, '/me/discover'),
  messages('messages', 'me-tab-messages', Icons.forum_outlined, Icons.forum,
      '/me/messages'),
  data('data', 'me-tab-data', Icons.folder_shared_outlined,
      Icons.folder_shared, '/me/data'),
  me('me', 'me-tab-me', Icons.person_outline, null, '/me/account');

  const MeTab(
      this.wire, this.destinationKey, this.icon, this.selectedIcon, this.path);

  final String wire;

  /// The key of this tab's destination in the bar, the drawer, the rail and
  /// the sidebar alike, written out so the task recorder names each tab.
  final String destinationKey;
  final IconData icon;

  /// The bar's icon while the tab is open; null for Me, which shows the
  /// person's own avatar instead.
  final IconData? selectedIcon;

  /// Where the personal shell opens this destination.
  final String path;

  /// The four-tab shell, in bar order.
  static const List<MeTab> legacy = [home, discover, messages, me];

  /// The branches of the personal shell, in branch order: the five of [navigation], then My data, which the avatar
  /// menu opens (#4921).
  static const List<MeTab> destinations = [home, calendar, spaces, messages, discover, data];

  /// The five destinations the dock, the rail and the bar show (#4921, owner 11 Dec): Today, Calendar, Places,
  /// Messages, Discover. My data and the account are in the avatar menu.
  static const List<MeTab> navigation = [home, calendar, spaces, messages, discover];

  /// The four-tab shell's wording.
  String label(AppLocalizations l10n) => switch (this) {
    home => l10n.meTabHome,
    spaces => l10n.meMySpaces,
    discover => l10n.meTabDiscover,
    messages => l10n.messagesTitle,
    data => l10n.meTabData,
    me => l10n.uxProfileAccount,
    calendar => l10n.meCalendarTitle,
  };

  /// The personal shell's wording: Overview leads, and the account is the
  /// Confidentiality-and-account utility.
  String destinationLabel(AppLocalizations l10n) => switch (this) {
    home => l10n.meTabToday,
    me => l10n.meUtilityAccount,
    _ => label(l10n),
  };

  /// The personal shell's wording on a phone's bottom bar.
  String compactLabel(AppLocalizations l10n) => switch (this) {
    home => l10n.meTabToday,
    spaces => l10n.meTabSpacesShort,
    data => l10n.meTabDataShort,
    _ => destinationLabel(l10n),
  };

  /// The legacy tab a `tab` query names; Home for anything else.
  static MeTab fromQuery(String? wire) =>
      legacy.where((t) => t.wire == wire).firstOrNull ?? MeTab.home;

  /// The destination whose branch holds [path]: a page nested under a
  /// destination belongs to it (`/me/account` to Overview, `/me/messages/x`
  /// to Messages).
  static MeTab destinationOf(String path) {
    MeTab best = home;
    for (final tab in destinations) {
      final under = path == tab.path || path.startsWith('${tab.path}/');
      if (under && tab.path.length >= best.path.length) best = tab;
    }
    return best;
  }
}

/// #1652 — an invitation kept on this device is offered once per server
/// when Me opens on its home; [stillOnHome] is asked again after each wait,
/// since the person may have moved on meanwhile.
Future<void> offerKeptInvitation(
  WidgetRef ref,
  BuildContext context, {
  required bool Function() stillOnHome,
}) async {
  final invitations = ref.read(pendingInvitationsProvider);
  final arrived = ref.read(arrivedInvitationsProvider);
  try {
    final active = await ref.read(activeBackendProvider.future);
    if (!context.mounted || arrived.wasOfferedOn(active.url)) return;
    if (await invitations.movedTo(active)) {
      if (!context.mounted || !stillOnHome()) return;
      arrived.markOfferedOn(active.url);
      await invitations.clear();
      if (context.mounted) context.go(Routes.memberBefore);
      return;
    }
    final text = await invitations.offeredOn(active);
    if (!context.mounted || text == null || !stillOnHome()) return;
    arrived
      ..markOfferedOn(active.url)
      ..hold(text);
    context.go(Routes.onboardingJoin);
  } on Object catch (e, st) {
    TraceLogger.instance.warn(
      'workspace',
      'kept invitation unreadable',
      error: e,
      stackTrace: st,
    );
  }
}

/// #4758 -- the tabs of [tabs] the person did not hide (Discover and Messages may be hidden; the others always show).
List<MeTab> visibleMeTabs(List<MeTab> tabs, Set<MeFunction> hidden) => [
  for (final tab in tabs)
    if (switch (tab) {
      MeTab.discover => !hidden.contains(MeFunction.discover),
      MeTab.messages => !hidden.contains(MeFunction.messages),
      MeTab.calendar => !hidden.contains(MeFunction.calendar),
      _ => true,
    })
      tab,
];

class MeShell extends ConsumerStatefulWidget {
  const MeShell({super.key, this.tab = MeTab.home, this.link});

  final MeTab tab;

  /// A link to one conversation (`conversation`), followed by Messages.
  final String? link;

  @override
  ConsumerState<MeShell> createState() => _MeShellState();
}

class _MeShellState extends ConsumerState<MeShell> {
  late MeTab _tab = widget.tab;

  @override
  void initState() {
    super.initState();
    if (widget.tab == MeTab.home) {
      unawaited(offerKeptInvitation(ref, context,
          stillOnHome: () => mounted && _tab == MeTab.home &&
              GoRouter.of(context).state.uri.path == '/me'));
    }
  }

  /// Tabs are built on first visit and kept: Discover searches and
  /// Messages keeps its own polling once opened; before then only its badge refreshes.
  late final Set<MeTab> _visited = {widget.tab};

  @override
  void didUpdateWidget(MeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.tab != widget.tab) {
      _tab = widget.tab;
      _visited.add(widget.tab);
    }
  }

  void _show(MeTab tab) {
    if (_tab == tab) return;
    context.go(tab == MeTab.home ? '/me' : '/me?tab=${tab.wire}');
  }

  Widget _page(MeTab tab) => switch (tab) {
    MeTab.home => const MeHomeTab(),
    MeTab.discover => const DirectoryScreen(),
    MeTab.messages => MeMessagesTab(link: widget.link),
    MeTab.me => const MeAccountTab(),
    // Branches of the personal shell only; never a tab of this one.
    MeTab.spaces || MeTab.data || MeTab.calendar => const SizedBox.shrink(),
  };

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    // Messages keeps its own polling once opened; before then only its
    // badge refreshes.
    if (!_visited.contains(MeTab.messages)) ref.watch(inboxBadgeRefreshProvider);
    final inbox = ref.watch(messengerInboxProvider);
    final unread = inbox.isReloading ? 0 : inbox.value?.unread ?? 0;
    Widget icon(MeTab tab, IconData data) => tab == MeTab.messages && unread > 0
        ? Badge.count(count: unread, maxCount: 99, child: Icon(data)) : Icon(data);
    final menu = ref.watch(webShellProvider);
    // #4758 -- the tabs the person did not hide; a hidden one opened by a link shows Home
    final tabs = visibleMeTabs(MeTab.legacy, ref.watch(meHiddenFunctionsProvider).value ?? const {}); // empty-ok: every tab shows until the person's own choice is read
    final shown = tabs.contains(_tab) ? _tab : MeTab.home;
    final wideNavigation = menu &&
        WindowClass.of(context).atLeast(WindowClass.expanded) &&
        MediaQuery.textScalerOf(context).scale(100) <= kWideNavigationMaxTextScale;
    final selected = MeTab.legacy.indexOf(shown);
    Widget destination(MeTab tab, {required bool permanent}) => ListTile(
          key: ValueKey(tab.destinationKey),
          leading: icon(tab, tab.icon),
          title: Text(tab.label(l10n)),
          selected: shown == tab,
          selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
          selectedColor: Theme.of(context).colorScheme.onSecondaryContainer,
          onTap: () {
            if (!permanent) Navigator.of(context).pop();
            _show(tab);
          },
        );
    Widget navigation({bool permanent = false}) => SafeArea(
                child: ListView(
                  children: [
                    ListTile(
                      leading: const PersonalAvatar(radius: 20),
                      title: Text(
                        '${l10n.appTitle} · ${l10n.meTabMe}',
                      ),
                    ),
                    const Divider(),
                    for (final tab in tabs.takeWhile((t) => t != MeTab.me))
                      destination(tab, permanent: permanent),
                    // The task wizard sits between Messages and the profile.
                    MeCalendarEntry(entryKey: 'me-drawer-calendar', closesDrawer: !permanent),
                    TaskWizardEntry(
                        entryKey: 'me-drawer-task-wizard', closesDrawer: !permanent),
                    destination(MeTab.me, permanent: permanent),
                  ],
                ),
              );
    return Scaffold(
      key: const ValueKey('me-shell'),
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${l10n.appTitle} · ${l10n.meTabMe}',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            NamesPage(
              _tab.label(l10n),
              child: Text(
                _tab.label(l10n),
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            key: const ValueKey('me-profile-settings'),
            tooltip: l10n.uxProfileAccount,
            onPressed: () => _show(MeTab.me),
            icon: const PersonalAvatar(),
          ),
        ],
      ),
      drawer: menu && !wideNavigation
          ? Drawer(key: const ValueKey('me-drawer'), child: navigation()) : null,
      body: Row(children: [
        if (wideNavigation) ...[
          SizedBox(width: 220, child: Material(
            key: const ValueKey('me-sidebar'),
            color: Theme.of(context).colorScheme.surfaceContainerLow,
            child: navigation(permanent: true))),
          const VerticalDivider(width: 1),
        ],
        // the bar above says the name of the page
        Expanded(child: MePageScope(titled: false, child: IndexedStack(
        index: selected,
        children: [
          for (final tab in MeTab.legacy)
            TickerMode(
              enabled: shown == tab,
              child: _visited.contains(tab)
                  ? _page(tab)
                  : const SizedBox.shrink(),
            ),
        ],
      ))),
      ]),
      bottomNavigationBar: menu
          ? null
          : NavigationBar(
              selectedIndex: tabs.indexOf(shown),
              onDestinationSelected: (i) => _show(tabs[i]),
              destinations: [
                for (final tab in tabs)
                  NavigationDestination(
                    key: ValueKey(tab.destinationKey),
                    icon: icon(tab, tab.icon),
                    selectedIcon: switch (tab.selectedIcon) {
                      final selected? => icon(tab, selected),
                      null => const PersonalAvatar(),
                    },
                    label: tab.label(l10n),
                  ),
              ],
            ),
    );
  }
}

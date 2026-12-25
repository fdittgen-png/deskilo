// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The personal shell: Me as five route-owned destinations.
//
// The router owns the selected destination (one StatefulShellRoute branch
// per destination, lib/app/routes/me_routes.dart); this widget composes the
// chrome around the branch navigators from the one MeTab table — a 248 dp
// sidebar on a wide window, an 80 dp rail on a medium one, a bottom bar on a
// phone, or the labelled navigation menu when the bar has no room or the
// person chose the menu. One header, one avatar, the Personal scope badge.
// A page open over a branch root (a conversation, the account) brings its
// own header and Back: the shell then draws no second header and, on a
// phone, no competing bar, and the branch keeps its stack for the way back.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/shell/shell_drawer.dart';
import '../../../core/help/guide_site.dart';
import '../../../core/l10n/context_l10n.dart';
import '../../../core/navigation/routes.dart';
import '../../../core/shortcuts/app_shortcuts.dart';
import '../../../core/shortcuts/bare_keys_switch.dart';
import '../../../core/shortcuts/shortcut_scope.dart';
import '../../../core/theme/personal_theme.dart';
import '../../../core/ui/lies_over.dart';
import '../../../core/ui/me_kit/me_item_keys.dart';
import '../../../core/ui/me_kit/me_page.dart';
import '../../../core/ui/me_kit/me_tokens.dart';
import '../../directory/presentation/messenger/conversation_pane.dart';
import '../../directory/providers/conversation_pane_providers.dart';
import '../../directory/providers/messenger_providers.dart';
import '../providers/me_calendar_providers.dart' show meCalendarFeedFollowsProvider;
import '../providers/me_providers.dart' show meHiddenFunctionsProvider;
import '../providers/personal_return_providers.dart';
import 'me_commands.dart';
import 'me_dock.dart';
import 'me_shell.dart';

class MePersonalShell extends ConsumerStatefulWidget {
  const MePersonalShell({
    super.key,
    required this.navigationShell,
    required this.path,
  });

  final StatefulNavigationShell navigationShell;

  /// The location's path: which page of which branch is open.
  final String path;

  @override
  ConsumerState<MePersonalShell> createState() => _MePersonalShellState();
}

class _MePersonalShellState extends ConsumerState<MePersonalShell>
    with WidgetsBindingObserver {
  /// Branches opened so far: Messages polls on its own once opened, and
  /// before then only its badge refreshes.
  late final Set<int> _visited = {widget.navigationShell.currentIndex};

  /// The frame around the pages, whose menu a page's head opens.
  final _frame = GlobalKey<ScaffoldState>(debugLabel: 'me-frame');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Back in Me: a return kept from entering a space is spent.
    ref.read(personalReturnProvider).arrived();
    if (widget.path == MeTab.home.path) {
      unawaited(offerKeptInvitation(ref, context,
          stillOnHome: () =>
              mounted && GoRouter.of(context).state.uri.path == MeTab.home.path));
    }
  }

  /// Another page is shown below: what lies over the shell belongs to the page before, whoever changed it.
  @override
  void didUpdateWidget(MePersonalShell old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) closeOver(Navigator.of(context));
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  /// The window changed: the layout class is read again from it.
  @override
  void didChangeMetrics() => setState(() {});

  /// Opens [tab]'s branch, restoring the stack it had — a reselect never
  /// resets a page the person left open.
  void _open(MeTab tab) =>
      widget.navigationShell.goBranch(MeTab.destinations.indexOf(tab));

  void _openAccount() => context.go(MeTab.me.path);

  /// #4921 S8 -- Me's keys (ME_DESIGN_LANGUAGE.md §7.5): G then a destination's letter, J and K through the items,
  /// and E, S, X to the item the keyboard is in. A destination the person hides is not offered.
  Map<AppShortcutId, VoidCallback> _keys(List<MeTab> tabs) => {
        AppShortcutId.goToday: () => _open(MeTab.home),
        if (tabs.contains(MeTab.calendar)) AppShortcutId.goCalendar: () => _open(MeTab.calendar),
        if (tabs.contains(MeTab.spaces)) AppShortcutId.goPlaces: () => _open(MeTab.spaces),
        if (tabs.contains(MeTab.messages)) AppShortcutId.goMessages: () => _open(MeTab.messages),
        if (tabs.contains(MeTab.discover)) AppShortcutId.goDiscover: () => _open(MeTab.discover),
        AppShortcutId.nextItem: () => FocusManager.instance.primaryFocus?.nextFocus(),
        AppShortcutId.previousItem: () => FocusManager.instance.primaryFocus?.previousFocus(),
        AppShortcutId.doItem: () => MeItemIntent.sendToFocused(MeItemAct.main),
        AppShortcutId.snoozeItem: () => MeItemIntent.sendToFocused(MeItemAct.snooze),
        AppShortcutId.declineItem: () => MeItemIntent.sendToFocused(MeItemAct.decline),
      };

  /// Whether a page of the account is open: it is under Today's branch, but the person's avatar leads to it.
  bool get _atAccount => widget.path.startsWith(MeTab.me.path) || widget.path == Routes.meFormats;

  /// #4921 -- the avatar menu: the account (with Who sees me), my data, help.
  List<MeAvatarEntry> _menu({required bool atData}) {
    final l10n = context.l10n;
    return [
      (key: 'me-menu-account', icon: Icons.manage_accounts_outlined, label: l10n.meUtilityAccount,
          open: _atAccount, onSelected: _openAccount),
      (key: 'me-menu-data', icon: MeTab.data.icon, label: l10n.meTabData,
          open: atData, onSelected: () => _open(MeTab.data)),
      (key: 'me-utility-help', icon: Icons.help_outline, label: l10n.meUtilityHelp,
          open: false, onSelected: () => unawaited(openGuide(ref, context))),
    ];
  }

  /// [action] once the drawer slides shut. The drawer closes itself: popping the navigator would take the page away on a
  /// second tap while it is still on the way.
  void _leaveDrawer(VoidCallback action) {
    _frame.currentState?.closeDrawer();
    action();
  }

  /// The room the dock takes beside the page, in a [layout] that has one.
  static double _dockSpan(PersonalLayout layout) => switch (layout) {
        PersonalLayout.sidebar => MeLayout.dockWidth + 2 * MeLayout.dockInset,
        PersonalLayout.rail => MeLayout.dockCompactWidth + 2 * MeLayout.dockInset,
        _ => 0,
      };

  /// The page, with what the dock says where there is room for one: the door to the other pages, the Personal badge and
  /// the person's avatar stand in the page's own head on a phone. Where all of Me was opened over a business's page, as its
  /// alerts open the messages, the way back there stands before the name.
  Widget _page(PersonalLayout layout, {required bool docked, required List<MeAvatarEntry> menu}) => MePageScope(
        start: ModalRoute.of(context)?.impliesAppBarDismissal ?? false
            ? BackButton(key: const ValueKey('me-shell-back'), onPressed: () => context.pop())
            : layout == PersonalLayout.menu
            ? IconButton(
                key: const ValueKey('me-open-menu'),
                tooltip: MaterialLocalizations.of(context).openAppDrawerTooltip,
                icon: const Icon(Icons.menu_rounded),
                onPressed: () => _frame.currentState?.openDrawer(),
              )
            : null,
        above: docked ? null : const _MeScopeBadge(),
        end: docked ? null : MeAvatarMenu(entries: menu, selected: menu.any((e) => e.open)),
        child: widget.navigationShell,
      );

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final shell = widget.navigationShell;
    final branch = MeTab.destinations[shell.currentIndex];
    // #4829 -- the calendar address calls busy times by this language's word
    ref.watch(meCalendarFeedFollowsProvider(l10n.meCalendarFeedBusyWord));
    // #4758 -- the destinations the person did not hide; a hidden one left open goes back to Today
    final tabs = visibleMeTabs(MeTab.navigation, ref.watch(meHiddenFunctionsProvider).value ?? const {}); // empty-ok: every tab shows until the person's own choice is read
    if (!tabs.contains(branch) && branch != MeTab.data) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _open(MeTab.home);
      });
    }
    // #4921 -- an avatar-menu page (the account under Today's branch, my data) selects the avatar, not a destination.
    final menu = _menu(atData: branch == MeTab.data);
    final avatarPage = menu.any((e) => e.open);
    final current = avatarPage ? null : branch;
    _visited.add(shell.currentIndex);
    if (!_visited.contains(MeTab.destinations.indexOf(MeTab.messages))) {
      ref.watch(inboxBadgeRefreshProvider);
    }
    final inbox = ref.watch(messengerInboxProvider);
    final unread = inbox.isReloading ? 0 : inbox.value?.unread ?? 0;
    // The WINDOW decides the layout — not the reading column a frame may
    // lay the page in, and not the keyboard, which never changes the
    // window's size: the class does not jump while typing or on a frame
    // change.
    final view = View.of(context);
    final window = view.physicalSize / view.devicePixelRatio;
    final layout = personalLayoutOf(
      width: window.width,
      height: window.height,
      textScalePercent: MediaQuery.textScalerOf(context).scale(100),
      menuPreferred: ref.watch(webShellProvider),
    );
    final docked = layout == PersonalLayout.sidebar || layout == PersonalLayout.rail;
    final body = window.width - _dockSpan(layout);
    // A conversation focused on a narrow Messages page is a page over the
    // list: it brings its own header and Back, and no bar competes.
    final focused = branch == MeTab.messages &&
        ref.watch(conversationSelectionProvider) != null &&
        !messengerSplits(body);
    final nested = MeTab.destinationOf(widget.path).path != widget.path || focused;
    final t = MeTokens.of(context);
    // #4921 S8 -- Me answers its keys and Ctrl K (⌘K) wherever the keyboard is in it
    return ShortcutHost(
      enabled: true,
      bareKeys: bareKeysOn(ref),
      dialogContext: () => mounted ? context : null,
      onSearch: () => unawaited(MeCommands(context, ref, tabs: tabs, open: _open).show()),
      handlers: _keys(tabs),
      // the keys arrive before anything in Me has the keyboard
      child: Focus(autofocus: true, skipTraversal: true, child: KeyedSubtree(
      key: const ValueKey('me-shell'),
      child: Scaffold(
      key: _frame,
      backgroundColor: t.canvas,
      drawer: layout == PersonalLayout.menu
          ? MeDrawer(
              key: const ValueKey('me-drawer'),
              tabs: tabs,
              current: current,
              unread: unread,
              onOpen: (tab) => _leaveDrawer(() => _open(tab)),
              menu: [
                for (final e in menu)
                  (key: e.key, icon: e.icon, label: e.label, open: e.open, onSelected: () => _leaveDrawer(e.onSelected)),
              ],
            )
          : null,
      body: Row(children: [
        if (docked)
          MeDock(
            tabs: tabs,
            current: current,
            avatarSelected: avatarPage,
            unread: unread,
            onOpen: _open,
            menu: menu,
            compact: layout == PersonalLayout.rail,
          ),
        // A branch's semantics must not hide the navigation beside it.
        // #4795 slice 9 -- Me composes its own measure: the canvas, centred, at most MeLayout.canvasMaxWidth
        Expanded(
          child: Semantics(
            container: true,
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                key: const ValueKey('me-canvas'),
                constraints: const BoxConstraints(maxWidth: MeLayout.canvasMaxWidth),
                child: _page(layout, docked: docked, menu: menu),
              ),
            ),
          ),
        ),
      ]),
      // #4921 -- the floating bar rides over the canvas.
      extendBody: true,
      bottomNavigationBar: layout == PersonalLayout.bar && !nested
          ? MeBar(
              key: const ValueKey('me-bar'),
              tabs: tabs,
              selectedIndex: tabs.contains(current) ? tabs.indexOf(current!) : null,
              unread: unread,
              onOpen: _open,
            )
          : null,
    ))),
    );
  }
}

/// The Personal scope badge: this is the person's own layer, never a space.
class _MeScopeBadge extends StatelessWidget {
  const _MeScopeBadge();

  @override
  Widget build(BuildContext context) {
    final t = MeTokens.of(context);
    return Container(
      key: const ValueKey('me-scope-badge'),
      padding: const EdgeInsets.symmetric(horizontal: MeSpace.s2, vertical: MeSpace.hair),
      decoration: BoxDecoration(color: t.accentTint, borderRadius: MeRadius.pillAll),
      child: Text(
        context.l10n.meContextPersonal,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(color: t.accent).meSelected,
      ),
    );
  }
}

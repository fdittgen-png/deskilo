// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The WEB shell's navigation: a hamburger drawer instead of the bottom
// bar and its raised Reserve button. A browser window has the width a
// phone lacks and none of the thumb-reach the bar was built for; the
// drawer keeps the whole height for content and puts EVERY destination
// — the tabs, the Reserve hub, the administration screens, the account
// — grouped by task. Native platforms keep the bar untouched.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../core/l10n/context_l10n.dart';
import '../../core/navigation/navigation_style.dart';
import '../../core/navigation/routes.dart';
import '../../core/theme/app_spacing.dart';
import '../../features/events/providers/attention_providers.dart';
import '../../features/money/domain/bank/bank_records.dart';
import '../../features/money/domain/purchase_approval_reads.dart';
import '../../features/money/presentation/widgets/purchases_sheet.dart';
import '../../features/money/providers/purchase_approval_provider.dart';
import '../../features/profile/presentation/widgets/personal_avatar.dart';
import '../../features/workspace/domain/member.dart' show CoOwnerStatus;
import '../../features/workspace/domain/workspace.dart';
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../features/workspace/presentation/widgets/workspace_emblem.dart';
import '../../features/workspace/providers/attention_providers.dart'
    show attentionMenuCountProvider, invoicesMenuCountProvider;
import '../../features/workspace/providers/workspace_providers.dart';
import '../route_ownership.dart' show RouteOwnership, currentRouteOf;
import 'desk_rail.dart';
import 'house_switch.dart';
import 'purchase_approval_badge.dart';
import 'shell_destinations.dart';
import 'shell_drawer_entries.dart';
import 'shell_drawer_tiles.dart';
import 'shell_menu.dart';
import 'shell_nav_groups.dart';
import 'space_entry.dart';

part 'shell_drawer.g.dart';

/// #2414 — the navigation a device that never chose gets. "Everyday
/// only" is a member whose permissions in this space are the everyday
/// six at most; outside a space (Me), one who runs no space at all.
@Riverpod(keepAlive: true)
NavigationStyle navigationDefault(Ref ref) {
  final inSpace = ref.watch(myMemberProvider).value != null;
  final everydayOnly = inSpace
      ? holdsOnlyEverydayPermissions(ref.watch(myPermissionsProvider))
      : !(ref.watch(myMembershipsProvider).value ?? const []).any(
          (m) => m.isOwner || m.isAdmin || m.coOwner == CoOwnerStatus.active,
        );
  return defaultNavigationStyle(
    isPhone: ref.watch(deviceIsPhoneProvider),
    everydayOnly: everydayOnly,
  );
}

/// #3070 — the documents waiting for the signed-in person's decision; read
/// only for who may decide, so nobody else loads the list for a badge.
AsyncValue<PurchaseApprovalPage>? _waitingApprovals(
  WidgetRef ref,
  String? workspaceId,
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) {
  if (workspaceId == null ||
      !features.contains(WorkspaceFeature.purchases) ||
      !permissions.contains(WorkspacePermission.approveExpenses)) {
    return null;
  }
  return ref.watch(
    purchaseApprovalPageProvider((workspaceId: workspaceId, after: null)),
  );
}

void _openToPay(
  BuildContext context,
  String workspaceId,
  Set<WorkspacePermission> permissions, {
  required bool permanent,
}) {
  // #3603 — the desk sits above the router's navigator: the sheet opens on
  // that navigator, over the page.
  final navigator = permanent
      ? GoRouter.of(context).routerDelegate.navigatorKey.currentState!
      : Navigator.of(context);
  leaveDrawer(context, permanent: permanent);
  unawaited(showPurchasesSheet(
    navigator.context,
    workspaceId,
    canCapture: permissions.contains(WorkspacePermission.managePurchases),
    canPay: permissions.contains(WorkspacePermission.recordOutgoingPayments),
    canDecide: permissions.contains(WorkspacePermission.approveExpenses),
    canOffset: permissions.contains(WorkspacePermission.issueInvoices),
    toPay: true,
  ));
}

/// #3926 — who may read the bank statements: the owner, or a reader.
bool _readsBank(WidgetRef ref, Set<WorkspacePermission> permissions) =>
    (ref.watch(myMemberProvider).value?.isOwner ?? false) ||
    permissions.any((p) => bankStatementReaders.contains(p.wireName));

/// #3926 — the bank statements, from the desk's Cash group, on the router's
/// navigator over the page (as [_openToPay]).
void _openBankStatements(
  BuildContext context,
  WidgetRef ref,
  String workspaceId,
  String currency,
  Set<WorkspacePermission> permissions, {
  required bool permanent,
}) {
  // #5136 -- the statements are a page: load the file, map its movements
  final router = GoRouter.of(context);
  leaveDrawer(context, permanent: permanent);
  router.go(Routes.moneyBank);
}

/// Whether the shell navigates through the drawer — the web build
/// always, native per the user's choice (#969) or the device's default
/// (#2414), and tests that ask for it.
@Riverpod(keepAlive: true)
bool webShell(Ref ref) => shellUsesMenu(
      platformIsWeb: ref.watch(platformIsWebProvider),
      override: ref.watch(navigationStyleControllerProvider).value,
      fallback: ref.watch(navigationDefaultProvider),
    );

class ShellDrawer extends ConsumerWidget {
  const ShellDrawer({
    super.key,
    required this.tabTitles,
    required this.visibleBranches,
    required this.currentIndex,
    required this.onBranch,
    required this.pendingEvents,
    this.permanent = false,
    this.rail = false,
    this.navs,
  });

  /// The menu over [tabs], the shell's tabs as the page around it knows them.
  ShellDrawer.of(ShellTabs tabs, {required int pendingEvents, bool permanent = false, bool rail = false, Key? key})
    : this(
        key: key,
        tabTitles: tabs.tabTitles,
        visibleBranches: tabs.visibleBranches,
        navs: tabs.navs,
        currentIndex: tabs.currentIndex,
        onBranch: tabs.onBranch,
        pendingEvents: pendingEvents,
        permanent: permanent,
        rail: rail,
      );

  final List<String> tabTitles;
  final List<int> visibleBranches;

  /// #3551 — the destinations of the shell's table; null: one per branch.
  final List<ShellNav>? navs;
  final int currentIndex;
  final ValueChanged<int> onBranch;
  final int pendingEvents;
  final bool permanent;

  /// #3603 — the desk's narrow form: icons with short labels, the groups
  /// as flyouts. Only with [permanent].
  final bool rail;

  /// Every badge opens the content it counts (#1306 S3): the events
  /// entry while the bell is on, the Calendar entry when the calendar
  /// carries the decisions instead.
  Map<String, int> _badges(WidgetRef ref, Set<WorkspaceFeature> features) => {
      'drawer-events': ref.watch(shownAttentionProvider).total,
      'drawer-attention': ref.watch(attentionMenuCountProvider),
      'drawer-invoices': ref.watch(invoicesMenuCountProvider),
      'drawer-tab-${ShellBranch.money}': ref.watch(shownAttentionProvider).money,
      if (decisionSignalOnCalendar(features))
        'drawer-tab-${ShellBranch.calendar}': pendingEvents,
  };

  // #1306 — the bar's own icon table; one list, one set of icons.
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final uri = currentRouteOf(GoRouter.of(context));
    final features = ref.watch(enabledFeaturesSyncProvider);
    final workspace = ref.watch(currentWorkspaceProvider).value;
    final perms = ref.watch(myPermissionsProvider);
    final menu = ShellMenu.of(
      context,
      ref,
      permanent: permanent,
      tabs: (
        tabTitles: tabTitles,
        visibleBranches: visibleBranches,
        navs: navs,
        currentIndex: currentIndex,
        onBranch: onBranch,
      ),
      openToPay: workspace == null
          ? null
          : () => _openToPay(context, workspace.id, perms, permanent: permanent),
      openBankStatements: workspace == null ||
              !features.contains(WorkspaceFeature.bankImport) ||
              !_readsBank(ref, perms)
          ? null
          : () => _openBankStatements(context, ref, workspace.id,
              workspace.currencyCode, perms, permanent: permanent),
    );
    final navigation = menu.navigation;
    final account = menu.account;
    final groups = menu.groups;
    // #4836 — the one entry that owns the page: one highlighted row.
    final active = menu.activeAt(uri);
    void backToMe() {
      leaveDrawer(context, permanent: permanent);
      context.go(Routes.me);
    }

    final approvals = _waitingApprovals(ref, workspace?.id, features, perms);
    final badges = _badges(ref, features);
    int badgeOf(DrawerEntry e) => badges[e.key] ?? 0;
    Widget tile(DrawerEntry e, [int depth = 0]) => DrawerTile(
      entry: e,
      selected: e.key == active.entry,
      depth: depth,
      badge: badgeOf(e),
      trailing: e.key == 'drawer-purchase-approvals' && approvals != null
          ? PurchaseApprovalBadge(value: approvals)
          : null,
    );
    // #4129 -- one list of houses for the rail, the sidebar's head and the
    // phone's chip.
    final houses = otherHousesOf(ref, workspace?.id);
    // #3603 — the desk's rail: the same destinations and groups.
    if (rail) {
      return DeskRail(
        destinations: navigation,
        groups: groups,
        account: account,
        active: active,
        badgeOf: badgeOf,
        onBackToMe: backToMe,
        current: workspace,
        houses: houses,
        onHouse: (house) => unawaited(enterSpace(context, ref, house)),
      );
    }
    // A group, then its second levels: each open as the table says. A
    // module folds beside the others ([folds]): one open at a time.
    Widget group(NavGroup g, [ModuleFold Function(NavGroup, {required bool keep})? folds]) => DrawerGroup(
      group: g,
      tile: tile,
      expanded: g.opensAt(active),
      fold: folds?.call(g, keep: g.opensAt(active)),
      after: [for (final s in g.sub) if (!s.isEmpty) group(s)],
    );

    // #4836 — the business and the way back to Me stay above the list: a
    // long menu scrolls under them, never them away.
    final content = SafeArea(
      child: ListTileTheme(
        data: ListTileThemeData(
          titleTextStyle: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurface,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _drawerHead(
              context,
              ref,
              current: workspace,
              houses: houses,
              onBackToMe: backToMe,
            ),
            Expanded(
              // #3943 — built whole: as Tab scrolls the navigation, every
              // entry stays a stop (a lazily built list dropped those
              // scrolled away). Its own traversal group: Tab walks it in
              // its order while it scrolls under the fixed head.
              child: FocusTraversalGroup(
                child: SingleChildScrollView(
                  key: const ValueKey('drawer-list'),
                  padding: AppSpacing.smH,
                  child: ModuleFolds(
                    builder: (context, fold) => Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // #4836 — three parts: the person's activities, the
                      // modules (Manage), what belongs to the space (This
                      // space); a part with no row is not drawn.
                      for (final e in navigation)
                        _mainTile(e, groups, active, fold) ?? tile(e),
                      if (groups.any((g) => !g.isEmpty))
                        MenuPartLabel(label: context.l10n.billingCustomerManage),
                      // Each group hides itself when empty (shell_nav_groups.dart).
                      for (final g in groups) group(g, fold),
                      if (account.isNotEmpty)
                        MenuPartLabel(label: context.l10n.navPartThisSpace),
                      for (final e in account) tile(e),
                    ],
                  ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    return permanent
        ? Material(
            key: const ValueKey('shell-sidebar'),
            color: theme.colorScheme.surfaceContainerLow,
            child: content,
          )
        : Drawer(key: const ValueKey('shell-drawer'), child: content);
  }
}

/// #4836 — a first-level row whose page its module also lists: highlighted
/// only while that module is folded, else the module's row is. Null for any
/// other row.
Widget? _mainTile(
  DrawerEntry e,
  List<NavGroup> groups,
  NavActive active,
  ModuleFold Function(NavGroup, {required bool keep}) folds,
) {
  final holder = e.key == active.entry
      ? groups.where((g) => g.holds(active)).firstOrNull
      : null;
  if (holder == null) return null;
  return FoldWatch(
    fold: folds(holder, keep: holder.opensAt(active)).controller,
    builder: (context, {required open}) =>
        DrawerTile(entry: e, selected: !open, badge: 0),
  );
}

/// #4836 — the part of the menu that never scrolls: the business, its other
/// houses, and the way back to Me.
Widget _drawerHead(
  BuildContext context,
  WidgetRef ref, {
  required Workspace? current,
  required List<Workspace> houses,
  required VoidCallback onBackToMe,
}) {
  final l10n = context.l10n;
  return FocusTraversalGroup(
    child: Padding(
      key: const ValueKey('drawer-head'),
      padding: AppSpacing.smH,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _drawerHeading(
            context,
            current: current,
            houses: houses,
            onHouse: (house) => unawaited(enterSpace(context, ref, house)),
            onBackToMe: onBackToMe,
          ),
          // A node of its own: it is the only line of the head, and without
          // one its tap would be that of everything around the sidebar.
          MergeSemantics(
            child: ListTile(
              key: const ValueKey('drawer-back-to-me'),
              leading: const PersonalAvatar(),
              title: Text(l10n.spaceBackToMe),
              subtitle: Text(l10n.meMySpaces),
              onTap: onBackToMe,
            ),
          ),
          const Divider(),
        ],
      ),
    ),
  );
}

/// The sidebar's head: the business's name; where the person has other
/// houses of its organisation it is a menu button, with a visible mark, that
/// lists them, each `Name — Country · CUR`, then the way back to Me (#4129).
Widget _drawerHeading(
  BuildContext context, {
  required Workspace? current,
  required List<Workspace> houses,
  required ValueChanged<Workspace> onHouse,
  required VoidCallback onBackToMe,
}) {
  final l10n = context.l10n;
  final theme = Theme.of(context);
  final title = Text(
    current?.name ?? 'DesKilo',
    key: const ValueKey('drawer-workspace-name'),
    style: theme.textTheme.titleLarge,
  );
  return Padding(
    padding: AppSpacing.lgAll,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (houses.isEmpty)
          title
        else
          // #4795 slice 7 — the houses' menu under this button at the desk.
          Builder(
            // The hint is read with the button's name, as one node.
            builder: (button) => MergeSemantics(child: Tooltip(
              message: l10n.spaceOtherHouses,
              child: TextButton.icon(
                key: const ValueKey('drawer-houses'),
                style: TextButton.styleFrom(
                  alignment: AlignmentDirectional.centerStart,
                  minimumSize: const Size(0, kMinInteractiveDimension),
                  padding: EdgeInsets.zero,
                  foregroundColor: theme.colorScheme.onSurface,
                ),
                iconAlignment: IconAlignment.end,
                icon: const Icon(Icons.arrow_drop_down),
                label: title,
                onPressed: () async {
                  final picked = await openHouses(
                    button,
                    current: current,
                    houses: houses,
                    keys: HouseMenuKeys.sidebar,
                    onBackToMe: onBackToMe,
                  );
                  if (picked != null) onHouse(picked);
                },
              ),
            )),
          ),
        const WorkspaceEmblem(key: ValueKey('drawer-emblem')),
      ],
    ),
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
import 'package:flutter/material.dart';

import '../../core/navigation/routes.dart';
import '../../features/sessions/domain/studio_pages.dart' show mayReadDeskCustomers;
import '../../features/workspace/domain/workspace_feature.dart';
import '../../features/workspace/domain/workspace_permission.dart';
import '../../l10n/app_localizations.dart';
import 'main_activities.dart';
import 'shell_branch.dart';

export 'shell_branch.dart';

/// #1306 — THE list of bar destinations for a workspace's features, in bar
/// order. The bottom bar and the web drawer both render this one list, so
/// they cannot drift apart, and no feature combination can produce a
/// duplicate or an empty slot. The Reserve hub is the centre button, not a
/// bar destination, and is never in the list.
/// The calendar hub is where alerts and events live (they were the Messages
/// destination): with it on, that destination leaves the bar and its path
/// opens the calendar. [effective] is the workspace's effective feature set.
bool calendarHoldsAlerts(Set<WorkspaceFeature> effective) =>
    effective.contains(WorkspaceFeature.calendarTab) &&
    effective.contains(WorkspaceFeature.calendarHub) &&
    // Nothing to merge while the alerts are switched off: the Messages
    // destination stays, as the door to the messenger.
    effective.contains(WorkspaceFeature.eventsTab);

@visibleForTesting
List<int> visibleShellBranches(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) =>
    [
      if (permissions.contains(WorkspacePermission.useMessages) &&
          !(calendarHoldsAlerts(features) &&
              permissions.contains(WorkspacePermission.viewCalendar)))
        ShellBranch.messages,
      if (features.contains(WorkspaceFeature.calendarTab) &&
          permissions.contains(WorkspacePermission.viewCalendar))
        ShellBranch.calendar,
      // #707 — Members left of Finances (owner's call): a roster you
      // consult, not a thing that arrives.
      if (features.contains(WorkspaceFeature.membersDirectory) &&
          permissions.contains(WorkspacePermission.viewDirectory))
        ShellBranch.directory,
      if (features.contains(WorkspaceFeature.moneyTab) &&
          (permissions.contains(WorkspacePermission.viewMyMoney) ||
              permissions.contains(WorkspacePermission.viewFinances) ||
              permissions.contains(WorkspacePermission.issueInvoices) ||
              permissions.contains(WorkspacePermission.manageBilling)))
        ShellBranch.money,
    ];

/// #3551 — one destination of the bar and the menu: the branch that holds
/// it and, where a branch holds two destinations, the location it opens and
/// the paths it is selected on. Branch 0 holds both the overview and the
/// messages of a business without places; each is selected by its location.
class ShellNav {
  const ShellNav(this.id, this.branch, {this.location});

  /// Stable id: `overview`, `messages`, `calendar`, `directory`, `money`.
  final String id;
  final int branch;

  /// The location a destination of a shared branch opens; null for a
  /// destination that is its whole branch (opened with `goBranch`).
  final String? location;

  /// Whether it opens its branch's own page. The others are pages of their own that lie in the branch (the overview,
  /// the classes) or elsewhere (a studio's customers): what is placed on the tab is not theirs.
  bool get isTab => location == null || location == Routes.messages;

  /// Whether this destination is the one on screen.
  bool selectedAt({required int branch, required String path}) =>
      location == null ? this.branch == branch : path.startsWith(location!);
}

const _branchIds = {
  ShellBranch.messages: 'messages',
  ShellBranch.calendar: 'calendar',
  ShellBranch.directory: 'directory',
  ShellBranch.money: 'money',
};

/// #3551 — THE destinations, in bar order. A business that books places
/// keeps the branch list of [visibleShellBranches]. One that books none
/// leads with what it works with: Overview, Clients, Invoices, Messages,
/// then the Calendar; Services stay inside Invoices (Sales).
/// #4620 — the person's main activities that are destinations here lead,
/// in their role's order ([lead]: what the business puts first), as they lead the menu; the rest keep their place.
/// Classes, where the business gives sessions and the person may book, are a destination (`classes`) beside the
/// Reserve hub.
List<ShellNav> shellNavFor(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions, {
  MainActivityLead lead = MainActivityLead.none,
}) {
  final navs = _destinationsFor(features, permissions);
  final first = [
    for (final a in mainActivitiesFor(features, permissions, lead: lead))
      ...navs.where((n) => n.id == a.name),
  ];
  return [...first, ...navs.where((n) => !first.contains(n))];
}

List<ShellNav> _destinationsFor(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) {
  final branches = visibleShellBranches(features, permissions);
  final classes = _offersClasses(features, permissions);
  if (features.contains(WorkspaceFeature.placeBooking)) {
    return [
      if (classes) _classes,
      for (final b in branches)
        // Classes share branch 0: the messages are then selected by their location.
        ShellNav(_branchIds[b]!, b, location: classes && b == ShellBranch.messages ? Routes.messages : null),
    ];
  }
  return [
    if (classes) _classes,
    if (features.contains(WorkspaceFeature.workspaceOverview)) _overview,
    // with sessions on, Clients opens the studio's customers table for whoever may read it, not the members' directory
    if (branches.contains(ShellBranch.directory))
      ShellNav(
        'directory',
        ShellBranch.directory,
        location: features.contains(WorkspaceFeature.sessions) && mayReadDeskCustomers(permissions)
            ? Routes.sessionCustomers
            : null,
      ),
    if (branches.contains(ShellBranch.money))
      const ShellNav('money', ShellBranch.money),
    if (branches.contains(ShellBranch.messages))
      const ShellNav('messages', ShellBranch.messages, location: Routes.messages),
    if (branches.contains(ShellBranch.calendar))
      const ShellNav('calendar', ShellBranch.calendar),
  ];
}

/// The overview, a page of branch 0 beside the messages.
const _overview = ShellNav('overview', ShellBranch.messages, location: Routes.workspaceOverview);

/// The classes to book, a page of branch 0 like the overview.
const _classes = ShellNav('classes', ShellBranch.messages, location: Routes.sessionBooking);

/// The name of the page at [path] that shares a tab's branch, also for somebody whose menu does not offer it; null for
/// a tab's own page. [studio]: see [shellPageNavLabel].
String? shellBranchPageName(String path, AppLocalizations l10n, {required bool studio}) {
  for (final page in const [_overview, _classes]) {
    if (page.location == path) return shellPageNavLabel(page, l10n, studio: studio);
  }
  return null;
}

/// Whether the business gives sessions and the person may book one: the
/// rule of the classes' route (session_routes.dart), so the entry and the
/// page agree.
bool _offersClasses(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions,
) =>
    features.contains(WorkspaceFeature.sessions) &&
    permissions.contains(WorkspacePermission.makeReservations);

/// A destination that is a page of its own rather than a branch: its icon.
IconData? shellPageNavIcon(ShellNav nav, {bool selected = false}) =>
    switch (nav.id) {
      'overview' => selected ? Icons.space_dashboard : Icons.space_dashboard_outlined,
      'classes' => selected ? Icons.self_improvement : Icons.self_improvement_outlined,
      _ => null,
    };

/// A destination that is a page of its own rather than a branch: its label, in the menu and in the bottom bar. [studio]:
/// the studio's pages show too (studioPagesShown). #4836 — the member's entry then says what it does, as its page does,
/// so that it does not read like the studio's own list of classes.
String? shellPageNavLabel(ShellNav nav, AppLocalizations l10n, {required bool studio}) =>
    switch (nav.id) {
      'overview' => l10n.overviewTitle,
      'classes' => studio ? l10n.navBookClass : l10n.sessionBookingTitle,
      // it opens the studio's customers, and is called as their page is
      'directory' when !nav.isTab => l10n.deskCustomersTitle,
      _ => null,
    };

/// #3551 — what the raised centre button does.
enum ShellCenterAction { reserve, newInvoice, none }

/// The centre action: the booking where places are booked (for someone who
/// may book, or while the membership is not known yet); without places, a
/// new invoice where invoicing is on and the member may issue; else none.
ShellCenterAction shellCenterActionFor(
  Set<WorkspaceFeature> features,
  Set<WorkspacePermission> permissions, {
  bool membershipKnown = true,
}) {
  if (features.contains(WorkspaceFeature.placeBooking)) {
    return !membershipKnown ||
            permissions.contains(WorkspacePermission.makeReservations)
        ? ShellCenterAction.reserve
        : ShellCenterAction.none;
  }
  return features.contains(WorkspaceFeature.invoicing) &&
          features.contains(WorkspaceFeature.moneyTab) &&
          permissions.contains(WorkspacePermission.issueInvoices)
      ? ShellCenterAction.newInvoice
      : ShellCenterAction.none;
}

/// The icon a destination shows, outlined or filled when [selected] — one
/// table for the bar and the drawer.
IconData shellBranchIcon(int branch, {bool selected = false}) =>
    switch (branch) {
      ShellBranch.calendar =>
        selected ? Icons.calendar_month : Icons.calendar_month_outlined,
      ShellBranch.directory => selected ? Icons.people : Icons.people_outline,
      ShellBranch.money => selected
          ? Icons.account_balance_wallet
          : Icons.account_balance_wallet_outlined,
      ShellBranch.reserve =>
        selected ? Icons.event_seat : Icons.event_seat_outlined,
      _ => selected ? Icons.forum : Icons.forum_outlined,
    };

/// #1306 S2 — where a pending decision is signalled.
///
/// The events bell carries it while `eventsTab` is on. A workspace that
/// switches the bell off — the association's profile does, to calm the
/// menu — would otherwise have NO path to a decision at all. When the
/// Calendar destination shows decisions on its timeline
/// (`calendarValidations`, which needs the calendar hub), the pending count
/// moves there instead: the Calendar badge counts them and the calendar
/// opens on them. One home, never also a banner. [effective] is the
/// workspace's effective feature set, so a stored child under a switched-
/// off parent does not claim the signal.
bool decisionSignalOnCalendar(Set<WorkspaceFeature> effective) =>
    // The calendar holds the alerts now: it carries the pending count
    // whether or not the bell shortcut is on.
    calendarHoldsAlerts(effective) ||
    (!effective.contains(WorkspaceFeature.eventsTab) &&
        effective.contains(WorkspaceFeature.calendarTab) &&
        effective.contains(WorkspaceFeature.calendarValidations));

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3551 — the shell as one table from (features, permissions) to the
// destinations in order, the one selected for a location, the landing and the
// centre action. A business with places keeps its branch list; one without
// leads with Overview, Clients, Invoices, Messages, then Calendar. #4620: the
// person's main activities among them (overview, calendar) lead, in their
// role's order.
import 'package:deskilo/app/shell/shell_destinations.dart';
import 'package:deskilo/features/workspace/domain/bi_modules.dart';
import 'package:deskilo/features/workspace/domain/kpi_classes.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter_test/flutter_test.dart';

const _all = {
  WorkspaceFeature.placeBooking,
  WorkspaceFeature.workspaceOverview,
  WorkspaceFeature.calendarTab,
  WorkspaceFeature.membersDirectory,
  WorkspaceFeature.moneyTab,
  WorkspaceFeature.eventsTab,
  WorkspaceFeature.invoicing,
};

const _owner = {
  WorkspacePermission.useMessages,
  WorkspacePermission.viewCalendar,
  WorkspacePermission.viewDirectory,
  WorkspacePermission.viewFinances,
  WorkspacePermission.issueInvoices,
  WorkspacePermission.makeReservations,
  WorkspacePermission.workspaceSettings,
};

Set<WorkspaceFeature> _without(WorkspaceFeature f) => {..._all}..remove(f);

List<String> _ids(Set<WorkspaceFeature> f, Set<WorkspacePermission> p) => [
  for (final n in shellNavFor(f, p)) n.id,
];

void main() {
  test('a business with places keeps its branches; the calendar leads', () {
    for (final perms in [
      _owner,
      {WorkspacePermission.useMessages},
      {WorkspacePermission.viewFinances, WorkspacePermission.viewDirectory},
    ]) {
      expect(
        {for (final n in shellNavFor(_all, perms)) n.branch},
        visibleShellBranches(_all, perms).toSet(),
      );
      expect(shellNavFor(_all, perms).every((n) => n.location == null), isTrue);
    }
    expect(_ids(_all, _owner), ['calendar', 'messages', 'directory', 'money']);
    expect(
      _ids(_all, {WorkspacePermission.useMessages}),
      ['messages'],
      reason: 'without the calendar right nothing moves',
    );
  });

  test('without places: Overview and Calendar lead, then Clients, Invoices, '
      'Messages', () {
    final noPlaces = _without(WorkspaceFeature.placeBooking);
    expect(_ids(noPlaces, _owner), [
      'overview',
      'calendar',
      'directory',
      'money',
      'messages',
    ]);
    // Each destination appears only with what gives it.
    expect(
      _ids(noPlaces, {WorkspacePermission.useMessages}),
      ['overview', 'messages'],
    );
    expect(
      _ids({...noPlaces}..remove(WorkspaceFeature.workspaceOverview), _owner),
      ['calendar', 'directory', 'money', 'messages'],
    );
  });

  test('the two destinations of branch 0 are selected by their location', () {
    final navs = shellNavFor(_without(WorkspaceFeature.placeBooking), _owner);
    String? selected(int branch, String path) => navs
        .where((n) => n.selectedAt(branch: branch, path: path))
        .map((n) => n.id)
        .firstOrNull;
    expect(selected(ShellBranch.messages, '/workspace-overview'), 'overview');
    expect(selected(ShellBranch.messages, '/messages'), 'messages');
    expect(selected(ShellBranch.money, '/money'), 'money');
    expect(selected(ShellBranch.directory, '/directory'), 'directory');
  });

  test('with sessions on, Clients opens the studio\'s customers table for whoever may read it', () {
    final studio = {..._without(WorkspaceFeature.placeBooking), WorkspaceFeature.sessions};
    ShellNav clients(Set<WorkspacePermission> p) => shellNavFor(studio, p).singleWhere((n) => n.id == 'directory');
    final desk = clients({..._owner, WorkspacePermission.manageServices});
    expect(desk.location, '/sessions/customers');
    expect(desk.selectedAt(branch: ShellBranch.messages, path: '/sessions/customers'), isTrue);
    expect(clients(_owner).location, isNull, reason: 'no right to the customers table: the members\' directory');
    expect(
      shellNavFor({..._all, WorkspaceFeature.sessions}, {..._owner, WorkspacePermission.manageServices})
          .singleWhere((n) => n.id == 'directory')
          .location,
      isNull,
      reason: 'a business with places keeps its directory',
    );
  });

  test('the centre action: the booking, a new invoice, or none', () {
    expect(shellCenterActionFor(_all, _owner), ShellCenterAction.reserve);
    expect(
      shellCenterActionFor(_all, const {}, membershipKnown: false),
      ShellCenterAction.reserve,
      reason: 'unknown permissions hide nothing',
    );
    expect(shellCenterActionFor(_all, const {}), ShellCenterAction.none);
    final noPlaces = _without(WorkspaceFeature.placeBooking);
    expect(shellCenterActionFor(noPlaces, _owner), ShellCenterAction.newInvoice);
    expect(
      shellCenterActionFor(noPlaces, {WorkspacePermission.viewFinances}),
      ShellCenterAction.none,
      reason: 'a member who may not issue gets no centre action',
    );
    expect(
      shellCenterActionFor({...noPlaces}..remove(WorkspaceFeature.invoicing), _owner),
      ShellCenterAction.none,
    );
  });

  test('without places the capacity of the places is not shown; classes, sales, '
      'purchases, cash and people stay', () {
    List<BiModule> shown(Map<String, bool> flags) => visibleBiModules(
      effectiveFeatures(resolveEnabledFeatures(flags)),
      WorkspacePermission.values.toSet(),
    ).toList();
    Set<String> areas(Map<String, bool> flags) => {for (final m in shown(flags)) m.area.name};
    final everything = {for (final f in WorkspaceFeature.values) f.name: true};
    expect(areas(everything), contains('capacity'));
    // A business that gives classes without renting places out still fills the places of its classes: those of the coming
    // days, and how full the classes held were.
    expect(
      [for (final m in shown({...everything, 'placeBooking': false})) if (m.area.name == 'capacity') m.id],
      [
        classPlacesKpiId,
        fillRateKpiId,
        attendanceKpiId,
        noShowsKpiId,
        lateCancellationsKpiId,
        waitingLengthKpiId,
      ],
    );
    final noPlaces = areas({...everything, 'placeBooking': false, 'sessions': false});
    expect(noPlaces, isNot(contains('capacity')));
    expect(noPlaces, containsAll(areas(everything).difference({'capacity'})));
  });
}

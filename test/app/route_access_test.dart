// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Who may open which workspace screen: only someone holding one of its
// permissions, the screens that are not listed being every member's own; and
// #2493, a route's access declaration (RouteAccess) answering from a plain
// record with no router and no providers: features, permission, role bypass,
// the extra condition and where a refusal goes (formerly
// route_access_declaration_test.dart, now the group of that name).
import 'package:deskilo/app/route_access.dart';
import 'package:deskilo/app/route_classes.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:flutter_test/flutter_test.dart';

class _Person implements AccessContext {
  _Person({
    this.features = const {},
    this.permissions = const {},
    this.actsAsOwner = false,
    this.canAdminister = false,
    this.hasPairedTwin = false,
  });

  final Set<WorkspaceFeature> features;
  @override
  final Set<WorkspacePermission> permissions;
  @override
  final bool actsAsOwner;
  @override
  final bool canAdminister;
  @override
  final bool hasPairedTwin;

  @override
  Set<WorkspaceFeature> get enabledFeatures => features;
  @override
  bool featureEnabled(WorkspaceFeature feature) => features.contains(feature);
  @override
  bool get isAdmin => canAdminister;
  @override
  String get startPage => '/start';
}

void main() {
  const treasurer = {
    WorkspacePermission.viewFinances,
    WorkspacePermission.issueInvoices,
    WorkspacePermission.manageBilling,
    WorkspacePermission.approveExpenses,
    WorkspacePermission.exportData,
  };
  const secretary = {
    WorkspacePermission.manageMembers,
    WorkspacePermission.manageDocuments,
    WorkspacePermission.viewPersonalData,
    WorkspacePermission.viewAnalytics,
  };

  test('a treasurer opens the money screens and nothing else', () {
    for (final path in ['/billing', '/invoicing/wizard', '/vat']) {
      expect(mayOpen(path, treasurer), isTrue, reason: path);
    }
    for (final path in [
      '/roles',
      '/members',
      '/features',
      '/workspace-settings',
      '/editor',
      '/validation',
      '/services',
      '/settings/roles-of-this-space',
    ]) {
      expect(mayOpen(path, treasurer), isFalse, reason: path);
    }
  });

  test('#3070 — the approvals queue is for who may decide, the suppliers for '
      'who manages the money; the hub keeps its own rule', () {
    expect(mayOpen('/money/purchases/approvals', treasurer), isTrue);
    expect(mayOpen('/money/purchases/approvals', secretary), isFalse);
    expect(
      mayOpen('/money/purchases/approvals', {WorkspacePermission.viewMyMoney}),
      isFalse,
    );
    expect(mayOpen('/money/suppliers', treasurer), isTrue);
    expect(mayOpen('/money/suppliers', secretary), isFalse);
    expect(mayOpen('/suppliers', treasurer), isTrue);
    expect(mayOpen('/suppliers', secretary), isFalse);
    expect(mayOpen('/suppliers', {WorkspacePermission.approveExpenses}), isFalse);
    expect(
      mayOpen('/money/purchases', {WorkspacePermission.viewMyMoney}),
      isTrue,
    );
  });

  test('the designer opens for who may save a design, not for who only keeps '
      'the links of the document library', () {
    const design = WorkspacePermission.designDocuments;
    const links = WorkspacePermission.manageDocuments;
    expect(mayOpen('/report-editor', {design}), isTrue);
    expect(mayOpen('/report-editor', {design, links}), isTrue);
    expect(mayOpen('/report-editor', {links}), isFalse);
    expect(mayOpen('/report-editor', const {}), isFalse);
    for (final path in ['/documents', '/library']) {
      expect(mayOpen(path, {links}), isTrue, reason: path);
      expect(mayOpen(path, {design}), isFalse, reason: path);
    }
  });

  test('a secretary opens the members screens and not the money ones', () {
    expect(mayOpen('/members', secretary), isTrue);
    expect(mayOpen('/invoicing/wizard', secretary), isFalse);
    expect(mayOpen('/billing', secretary), isFalse);
    expect(mayOpen('/roles', secretary), isFalse);
  });

  test('a member holds nothing by default: the everyday screens are theirs '
      'only through a role, and their own account always is', () {
    for (final path in [
      '/messages',
      '/reserve',
      '/calendar',
      '/money',
      '/directory',
      '/documents',
      '/members',
      '/editor/level/xyz',
    ]) {
      expect(mayOpen(path, const {}), isFalse, reason: path);
    }
    expect(mayOpen('/settings', const {}), isTrue);
    // The device's own diagnostics ask no workspace permission (#2521).
    expect(mayOpen('/developer', const {}), isTrue);
    expect(mayOpen('/member/abc', const {}), isTrue);
    expect(mayOpen('/messages', {WorkspacePermission.useMessages}), isTrue);
    expect(mayOpen('/reserve', {WorkspacePermission.makeReservations}), isTrue);
    expect(landingFor(const {}, WorkspaceFeature.values.toSet()), '/settings');
    expect(landingFor({WorkspacePermission.viewCalendar}, WorkspaceFeature.values.toSet()), '/calendar');
  });

  test('who holds no everyday right starts where their work or at least the menu is', () {
    final all = WorkspaceFeature.values.toSet();
    for (final right in const [
      WorkspacePermission.issueInvoices,
      WorkspacePermission.viewFinances,
      WorkspacePermission.manageBilling,
    ]) {
      expect(landingFor({right}, all), '/money', reason: right.wireName);
      expect(landingFor({right}, all.difference({WorkspaceFeature.moneyTab})), Routes.workspaceOverview, reason: right.wireName);
    }
    expect(landingFor({WorkspacePermission.viewStock}, all), Routes.workspaceOverview);
    expect(landingFor({WorkspacePermission.viewStock}, all.difference({WorkspaceFeature.workspaceOverview})), '/settings');
    // A member's own right whose page is switched off is no work in the business.
    expect(landingFor({WorkspacePermission.viewMyMoney}, all.difference({WorkspaceFeature.moneyTab})), '/settings');
  });

  test('every listed route is a registered workspace route', () {
    final registered = {
      for (final r in routeRules)
        if (r.kind == RouteClass.workspace) r.pattern,
    };
    for (final pattern in routePermissions.keys) {
      expect(registered, contains(pattern));
    }
  });

  test('no route is shadowed by an earlier pattern', () {
    // The table is read in order and the first pattern that matches decides,
    // so a parameter pattern listed before a literal sibling would answer for
    // it (`/members/:id` taking `/members/privacy`). Each pattern is turned
    // into an address, its parameters filled in, and no earlier pattern may
    // match that address.
    final patterns = routePermissions.keys.toList();
    final shadowed = <String>[];
    for (final (i, later) in patterns.indexed) {
      final path = later.replaceAllMapped(RegExp(r':\w+'), (_) => 'x');
      for (final earlier in patterns.take(i)) {
        if (_patternMatches(earlier, path)) shadowed.add('$later under $earlier');
      }
    }
    expect(shadowed, isEmpty);
  });

  group('the privacy page opens to the privacy rights, not the members right', () {
    for (final path in const ['/members/privacy', '/members/privacy/x']) {
      test('$path: managePrivacy alone opens it', () {
        expect(mayOpen(path, {WorkspacePermission.managePrivacy}), isTrue);
      });
      test('$path: viewPersonalData alone opens it', () {
        expect(mayOpen(path, {WorkspacePermission.viewPersonalData}), isTrue);
      });
      test('$path: neither right is refused, even with the members right', () {
        expect(mayOpen(path, const {}), isFalse);
        expect(mayOpen(path, {WorkspacePermission.manageMembers}), isFalse);
      });
    }
  });

  test('the disposal of client records opens to their administrator alone, whatever else is held', () {
    const path = '/members/client-records/disposal';
    expect(mayOpen(path, {WorkspacePermission.administerClientRecords}), isTrue);
    expect(mayOpen(path, const {}), isFalse);
    expect(
      mayOpen(path, {...WorkspacePermission.values}..remove(WorkspacePermission.administerClientRecords)),
      isFalse,
    );
  });

  group('route_access_declaration_test', () {
    test('no declaration: anyone passes', () {
      expect(const RouteAccess().redirectFor(_Person()), isNull);
    });

    test('a feature that is off sends the person to the fallback', () {
      const access = RouteAccess(
        features: [WorkspaceFeature.invoicing],
        to: '/money',
      );
      expect(access.redirectFor(_Person()), '/money');
      expect(
        access.redirectFor(_Person(features: {WorkspaceFeature.invoicing})),
        isNull,
      );
    });

    test(
      'a permission opens it, nothing else does, the default is the start page',
      () {
        const access = RouteAccess(
          permission: WorkspacePermission.manageBilling,
        );
        expect(access.redirectFor(_Person()), '/start');
        expect(access.redirectFor(_Person(actsAsOwner: true)), '/start');
        expect(
          access.redirectFor(
            _Person(permissions: {WorkspacePermission.manageBilling}),
          ),
          isNull,
        );
      },
    );

    test('a role bypass opens it without the permission', () {
      const owner = RouteAccess(
        permission: WorkspacePermission.manageSites,
        bypass: RoleBypass.owner,
      );
      expect(owner.redirectFor(_Person(actsAsOwner: true)), isNull);
      expect(owner.redirectFor(_Person(canAdminister: true)), '/start');
      const admin = RouteAccess(bypass: RoleBypass.administrator);
      expect(admin.redirectFor(_Person(canAdminister: true)), isNull);
      expect(admin.redirectFor(_Person()), '/start');
    });

    test('feature, person and the extra condition must all hold', () {
      final access = RouteAccess(
        features: const [WorkspaceFeature.deployments],
        permission: WorkspacePermission.deployToDev,
        when: (c) => c.hasPairedTwin,
        to: '/settings',
      );
      final allowed = _Person(
        features: {WorkspaceFeature.deployments},
        permissions: {WorkspacePermission.deployToDev},
        hasPairedTwin: true,
      );
      expect(access.redirectFor(allowed), isNull);
      expect(
        access.redirectFor(
          _Person(
            features: {WorkspaceFeature.deployments},
            permissions: {WorkspacePermission.deployToDev},
          ),
        ),
        '/settings',
      );
    });

    test('a closed route names the function that is off: its first, and with '
        'two ways in that of the way that is asked', () {
      const access = RouteAccess(
        features: [
          WorkspaceFeature.moneyTab,
          WorkspaceFeature.vatManagement,
          WorkspaceFeature.vatDeclarations,
        ],
        permission: WorkspacePermission.manageBilling,
        or: RouteAccess(features: [WorkspaceFeature.accountingPeriods]),
      );
      final off = _Person(features: {WorkspaceFeature.moneyTab});
      expect(access.refusalFor(off), RouteRefusal.switchedOff);
      expect(access.switchedOffFor(off), WorkspaceFeature.vatManagement);
      expect(
        access.switchedOffFor(_Person(features: {WorkspaceFeature.accountingPeriods})),
        isNull,
        reason: 'the other way is open',
      );
      expect(
        access.switchedOffFor(_Person(features: {...access.features})),
        isNull,
        reason: 'closed for a right, not for a function',
      );
    });
  });
}

/// Whether the route pattern [pattern] matches the address [path], segment by
/// segment, a `:param` segment taking any non-empty one: how the access table
/// reads a pattern.
bool _patternMatches(String pattern, String path) {
  final want = pattern.split('/');
  final have = path.split('/');
  if (want.length != have.length) return false;
  for (var i = 0; i < want.length; i++) {
    if (want[i].startsWith(':')) {
      if (have[i].isEmpty) return false;
    } else if (want[i] != have[i]) {
      return false;
    }
  }
  return true;
}

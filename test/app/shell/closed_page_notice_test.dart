// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4866 — a page closed to the person lands on their OWN start page (the
// first of their main activities, as their menu leads with it) and says why
// there: the role does not open it, or the business switched it off. The
// landing page then owns the title and the highlighted entry (#4821). The
// notice belongs to that landing page: it stands there until the person closes
// it or goes on, and is on no other page. Through the whole app at the desk
// (1440), as the owner's manual test did, and on a phone.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/closed_page_notice.dart';
import 'package:deskilo/app/route_access.dart';
import 'package:deskilo/app/route_ownership.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/data/device_prefs.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_roles_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

const _notOpen = "This page isn't open to you.";
const _rolesOff = 'Role management is switched off in Test Space.';
const _askOwner = 'Ask the owner.';
const _switchOn = 'Switch it on';

Finder _k(String key) => find.byKey(ValueKey(key));

/// A member who books, looks at the calendar, writes and pays: Bruno.
const _member = {
  WorkspacePermission.makeReservations,
  WorkspacePermission.viewCalendar,
  WorkspacePermission.useMessages,
  WorkspacePermission.viewMyMoney,
  WorkspacePermission.viewDirectory,
};

Future<GoRouter> _pump(
  WidgetTester tester, {
  bool admin = false,
  Set<WorkspacePermission>? permissions,
  Set<WorkspaceFeature> off = const {},
  double width = 1440,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  // As the app resolves them: what stands beneath a function that is off is off too.
  final features = effectiveFeatures(WorkspaceFeature.values.toSet().difference(off));
  final workspace = FakeWorkspaceRepository.withWorkspace(
    featureFlags: {for (final f in WorkspaceFeature.values) f.name: !off.contains(f)},
  );
  if (admin) {
    workspace.myMember = workspace.myMember.copyWith(isAdmin: true, isOwner: false);
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(workspace: workspace),
        enabledFeaturesSyncProvider.overrideWithValue(features),
        if (permissions != null) myPermissionsProvider.overrideWithValue(permissions),
        localeStoreProvider.overrideWithValue(InMemoryLocaleStore()..languageCode = 'en'),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  // The person's rights read who holds which role; where they are given above,
  // nothing else does.
  await container.read(workspaceRoleAssignmentsProvider.future);
  return container.read(routerProvider);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
  }
  while (tester.takeException() != null) {}
}

Future<void> _open(WidgetTester tester, GoRouter router, String path) async {
  router.go(path);
  await _settle(tester);
}

String _windowTitle(WidgetTester tester) => tester.widget<Title>(_k('window-title')).title;

// test-inventory: structure is the invariant — the selected tiles of the desk's
// navigation are read from the widgets that draw them.
List<String> _selected(WidgetTester tester) => [
  for (final tile in tester.widgetList<ListTile>(
    find.descendant(of: _k('desk-navigation'), matching: find.byType(ListTile)),
  ))
    if (tile.selected)
      if (tile.title case Text(:final data?)) data,
];

void main() {
  testWidgets('an administrator opening /billing lands on their start page, '
      'told the page is not open to them', (tester) async {
    final router = await _pump(tester, admin: true);
    await _open(tester, router, '/billing');
    // The administrator works as the owner does: the overview leads.
    expect(currentRouteOf(router).path, '/workspace-overview');
    expect(find.text(_notOpen), findsOneWidget);
    expect(_selected(tester), ['Overview']);
  });

  testWidgets('a member opening /roles lands on Reserve, told why, with the '
      "title and the highlight of Reserve", (tester) async {
    final router = await _pump(tester, permissions: _member);
    await _open(tester, router, '/money/sales');
    await _open(tester, router, '/roles');
    expect(currentRouteOf(router).path, '/reserve');
    expect(find.text(_notOpen), findsOneWidget);
    final selected = _selected(tester);
    expect(selected, hasLength(1));
    final reserve = tester.widget<ListTile>(
      find
          .descendant(
            of: find.descendant(of: _k('desk-navigation'), matching: _k('drawer-reserve')),
            matching: find.byType(ListTile),
            matchRoot: true,
          )
          .first,
    );
    expect(reserve.selected, isTrue, reason: 'Reserve is the highlighted row');
    expect(_windowTitle(tester), startsWith(selected.single));
  });

  testWidgets('the owner reads which function is switched off, and the notice '
      'waits with the way to switch it on', (tester) async {
    final router = await _pump(tester, off: {WorkspaceFeature.roleManagement});
    await _open(tester, router, '/roles');
    // The owner's start page: the overview.
    expect(currentRouteOf(router).path, '/workspace-overview');
    expect(find.text(_rolesOff), findsOneWidget);
    expect(find.text(_notOpen), findsNothing);
    await tester.pump(const Duration(minutes: 1));
    expect(find.text(_rolesOff), findsOneWidget, reason: 'it stays until it is closed');
    expect(find.text(_switchOn), findsOneWidget);
  });

  // The person alone in their business is its owner, and an owner holds every
  // right whatever the stored matrix says: nobody is told to ask themselves.
  testWidgets('a person alone in their business is never told to ask somebody',
      (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace();
    expect(workspace.otherMembers, isEmpty);
    expect(
      effectivePermissions(
        workspace.myMember,
        workspace.workspaces.single.copyWith(rolePermissions: {'owner': const <String>[]}),
      ),
      contains(WorkspacePermission.manageConfiguration),
    );
    final router = await _pump(tester, off: {WorkspaceFeature.roleManagement});
    await _open(tester, router, '/roles');
    expect(find.textContaining(_askOwner), findsNothing);
    expect(find.text(_switchOn), findsOneWidget);
  });

  testWidgets('the button opens Features on that function, at the desk and on a phone',
      (tester) async {
    for (final (width, field) in [(1440.0, 'records-filter'), (390.0, 'features-search')]) {
      final router = await _pump(tester, off: {WorkspaceFeature.roleManagement}, width: width);
      await _open(tester, router, '/roles');
      await tester.tap(find.text(_switchOn));
      await _settle(tester);
      expect(currentRouteOf(router).path, '/features', reason: '$width');
      final search = tester.widget<EditableText>(
        find.descendant(of: _k(field), matching: find.byType(EditableText)),
      );
      expect(search.controller.text, 'Role management', reason: '$width');
      expect(find.text(_rolesOff), findsNothing, reason: 'followed, so closed');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  for (final width in const [390.0, 820.0, 1280.0]) {
    testWidgets('at ${width.round()} the notice stays on the page it appeared on and goes when the person leaves it', (
      tester,
    ) async {
      final router = await _pump(tester, off: {WorkspaceFeature.roleManagement}, width: width);
      await _open(tester, router, '/roles');
      expect(find.text(_rolesOff), findsOneWidget);
      // The same page at another query, and a sheet over it, are still that page.
      await _open(tester, router, '/workspace-overview?from=2026-12');
      expect(find.text(_rolesOff), findsOneWidget);
      final over = router.routerDelegate.navigatorKey.currentContext!;
      unawaited(showDialog<void>(context: over, builder: (_) => const AlertDialog(title: Text('over the page'))));
      await _settle(tester);
      expect(find.text(_rolesOff), findsOneWidget);
      router.routerDelegate.navigatorKey.currentState!.pop();
      await _settle(tester);
      expect(find.text(_rolesOff), findsOneWidget);

      await _open(tester, router, '/members');
      expect(find.text(_rolesOff), findsNothing, reason: 'it says nothing about this page');
      await _open(tester, router, '/workspace-overview');
      expect(find.text(_rolesOff), findsNothing, reason: 'nor does it come back');
    });
  }

  testWidgets('a page pushed over it takes it away as well, and another closed page says its own', (tester) async {
    final router = await _pump(tester, off: {WorkspaceFeature.roleManagement, WorkspaceFeature.multiSite}, width: 390);
    await _open(tester, router, '/roles');
    unawaited(router.push('/members'));
    await _settle(tester);
    expect(find.text(_rolesOff), findsNothing);
    await _open(tester, router, '/roles');
    expect(find.text(_rolesOff), findsOneWidget);
    await _open(tester, router, '/settings/sites');
    expect(find.text(_rolesOff), findsNothing);
    expect(find.textContaining('is switched off'), findsOneWidget);
    expect(find.text(_switchOn), findsOneWidget);
  });

  testWidgets('the sentence without a way out goes with its page too', (tester) async {
    final router = await _pump(tester, permissions: _member);
    await _open(tester, router, '/roles');
    expect(find.text(_notOpen), findsOneWidget);
    await _open(tester, router, '/calendar');
    expect(find.text(_notOpen), findsNothing);
  });

  testWidgets('with a screen reader the notice waits, and its way out and its close are named and work', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue = const FakeAccessibilityFeatures(accessibleNavigation: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final semantics = tester.ensureSemantics();
    final router = await _pump(tester, off: {WorkspaceFeature.roleManagement}, width: 390);
    await _open(tester, router, '/roles');
    await tester.pump(const Duration(minutes: 2));
    expect(find.text(_rolesOff), findsOneWidget);
    expect(find.descendant(of: find.byType(SnackBar), matching: find.byTooltip('Close')), findsOneWidget);
    final way = tester.getSemantics(find.text(_switchOn));
    expect(way, isSemantics(label: _switchOn, isButton: true, hasTapAction: true));
    way.owner!.performAction(way.id, SemanticsAction.tap);
    await _settle(tester);
    expect(currentRouteOf(router).path, '/features');
    expect(find.text(_rolesOff), findsNothing);
    semantics.dispose();
  });

  for (final width in [390.0, 1440.0]) {
    testWidgets('at twice the text size and ${width.round()} the page keeps its name, and the notice its sentence, way out and close', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final semantics = tester.ensureSemantics();
      final router = await _pump(tester, off: {WorkspaceFeature.roleManagement}, width: width);
      await _open(tester, router, '/roles');
      final title = _windowTitle(tester).split(' — ').first;
      final window = Offset.zero & tester.view.physicalSize;
      for (final (what, part) in [
        ('the name of the page', find.text(title).hitTestable().first),
        ('the sentence', find.text(_rolesOff)),
        ('the way out', find.text(_switchOn)),
        ('the close', find.descendant(of: find.byType(SnackBar), matching: find.byTooltip('Close'))),
      ]) {
        expect(part, findsOneWidget, reason: what);
        final at = tester.getRect(part);
        expect(window.contains(at.topLeft) && at.right <= window.right && at.bottom <= window.bottom, isTrue, reason: '$what stands at $at');
        expect(tester.getSemantics(part).label.isNotEmpty || tester.getSemantics(part).tooltip.isNotEmpty, isTrue, reason: '$what is read out');
      }
      await tester.tap(find.text(_switchOn));
      await _settle(tester);
      expect(currentRouteOf(router).path, '/features');
      semantics.dispose();
    });
  }

  testWidgets('a member reads who can switch it on, without a button',
      (tester) async {
    final router = await _pump(
      tester,
      permissions: _member,
      off: {WorkspaceFeature.membersDirectory, WorkspaceFeature.roleManagement},
    );
    await _open(tester, router, '/directory');
    expect(find.text('Members directory is switched off in Test Space. $_askOwner'), findsOneWidget);
    expect(find.text(_switchOn), findsNothing);
    await tester.pump(const Duration(seconds: 11));
    await _settle(tester);
    expect(find.textContaining(_askOwner), findsNothing, reason: 'nothing to do, so it closes by itself');
    // A page their role would not open either: switching it on helps nobody.
    await _open(tester, router, '/roles');
    expect(find.text(_notOpen), findsOneWidget);
  });

  testWidgets('Features itself, closed to a member, offers no way to itself',
      (tester) async {
    final router = await _pump(tester, permissions: _member);
    await _open(tester, router, '/features');
    expect(find.text(_notOpen), findsOneWidget);
    expect(find.text(_switchOn), findsNothing);
  });

  testWidgets('a function stored on beneath one that is off: the one that is off '
      'is named', (tester) async {
    expect(
      featureManifest[WorkspaceFeature.roleAssignment]!.requires,
      WorkspaceFeature.roleManagement,
    );
    await _pump(tester, off: {WorkspaceFeature.roleManagement});
    ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)))
        .read(closedPageNoticesProvider)
        .hold(RouteRefusal.switchedOff, feature: WorkspaceFeature.roleAssignment);
    await _settle(tester);
    expect(find.text(_rolesOff), findsOneWidget);
  });

  // at the desk the notice is no wider than a dialog, so that it leaves the buttons of an open form free
  for (final (width, under) in [(390.0, true), (768.0, false), (1440.0, true)]) {
    testWidgets('at ${width.round()} the button stands ${under ? 'under' : 'beside'} the sentence', (tester) async {
      final router = await _pump(tester, off: {WorkspaceFeature.roleManagement}, width: width);
      router.go('/roles');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final said = tester.getRect(find.text(_rolesOff));
      final button = tester.getRect(find.text(_switchOn));
      if (under) {
        expect(button.top, greaterThanOrEqualTo(said.bottom));
      } else {
        expect(button.left, greaterThanOrEqualTo(said.right));
        expect(button.center.dy, moreOrLessEquals(said.center.dy, epsilon: 4));
      }
      expect(button.right, lessThanOrEqualTo(width));
    });
  }

  test('five languages say that the menu of a wide window has what the page holds', () {
    for (final (code, said) in [
      ('en', 'In a wide window Cash has no page of its own: the menu lists what it holds.'),
      ('de', 'In einem breiten Fenster hat „Geld“ keine eigene Seite: Das Menü führt auf, was dazugehört.'),
      ('fr', 'Dans une fenêtre large, « Trésorerie » n’a pas de page à part : le menu liste ce qui en fait partie.'),
      ('es', 'En una ventana ancha, «Tesorería» no tiene una página propia: el menú muestra lo que contiene.'),
      ('it', 'In una finestra larga «Cassa» non ha una pagina propria: il menu elenca ciò che contiene.'),
    ]) {
      const elsewhere = (reason: RouteRefusal.cashInMenu, feature: null);
      final l10n = lookupAppLocalizations(Locale(code));
      expect(closedPageText(l10n, elsewhere, business: 'Atelier', askOwner: false).replaceAll('\u00a0', ' '), said);
    }
  });

  test('five languages name the function and the business, and say who can', () {
    const closed = (reason: RouteRefusal.switchedOff, feature: WorkspaceFeature.vatManagement);
    for (final (code, named, alone, ask) in [
      ('en', 'VAT management is switched off in Atelier.', 'VAT management is switched off.', 'Ask the owner.'),
      ('de', 'Die Funktion „USt-Verwaltung“ ist in Atelier ausgeschaltet.',
          'Die Funktion „USt-Verwaltung“ ist ausgeschaltet.', 'Fragen Sie den Inhaber.'),
      ('fr', 'La fonction « Gestion de la TVA » est désactivée dans Atelier.',
          'La fonction « Gestion de la TVA » est désactivée.', 'Demandez au propriétaire.'),
      ('es', 'La función «Gestión del IVA» está desactivada en Atelier.',
          'La función «Gestión del IVA» está desactivada.', 'Pregunte al propietario.'),
      ('it', 'La funzione «Gestione IVA» è disattivata in Atelier.',
          'La funzione «Gestione IVA» è disattivata.', 'Chieda al proprietario.'),
    ]) {
      final l10n = lookupAppLocalizations(Locale(code));
      expect(closedPageText(l10n, closed, business: 'Atelier', askOwner: false), named);
      expect(closedPageText(l10n, closed, business: 'Atelier', askOwner: true), '$named $ask');
      expect(closedPageText(l10n, closed, business: null, askOwner: false), alone, reason: 'its name not read yet');
      expect(closedPageText(l10n, closed, business: null, askOwner: true), '$alone $ask');
    }
  });
}

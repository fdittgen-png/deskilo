// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A studio that also books places (its primary kind a studio, coworking a further kind, placeBooking and sessions on)
// offers both of its main activities first: Classes and Reserve. A kind only proposes features: an effective
// placeBooking shows Reserve whatever the primary kind. A studio without places still shows Classes.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/shell/shell_center_button.dart';
import 'package:deskilo/app/shell/shell_destinations.dart';
import 'package:deskilo/app/shell/shell_drawer.dart';
import 'package:deskilo/features/workspace/domain/business_kind.dart';
import 'package:deskilo/features/workspace/domain/business_profile.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/business_kind_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';

/// The kinds as the server proposes them: a studio keeps places off, coworking keeps them on.
final _kinds = [
  BusinessKind.fromJson(const {
    'code': 'studio',
    'sort_order': 1,
    'profile_version': 1,
    'profile_digest': 'studio',
    'feature_profile': {'placeBooking': false, 'sessions': true},
  }),
  BusinessKind.fromJson(const {
    'code': 'coworking',
    'sort_order': 2,
    'profile_version': 1,
    'profile_digest': 'coworking',
    'feature_profile': {'placeBooking': true},
  }),
];

const _studioWithPlaces = BusinessProfile(kind: 'studio', moreKinds: ['coworking', 'freelancer', 'salon', 'service', 'shop']);

Future<void> _pump(WidgetTester tester, {required bool places, bool web = false}) async {
  if (web) {
    tester.view.physicalSize = const Size(800, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          workspace: FakeWorkspaceRepository.withWorkspace(
            featureFlags: {
              'standaloneInvoicing': true,
              'invoiceCreditNotes': true,
              'placeBooking': places,
              'sessions': true,
              'sessionPasses': true,
              'calendarTab': true,
              'calendarHub': true,
              'eventsTab': true,
              'workspaceOverview': true,
              'invoicing': true,
              'moneyTab': true,
              'decisionSurface': true,
            },
          ),
        ),
        businessKindsProvider.overrideWith((ref) async => _kinds),
        businessProfileProvider.overrideWith((ref) async => _studioWithPlaces),
        if (web) webShellProvider.overrideWithValue(true),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  const owner = {WorkspacePermission.makeReservations, WorkspacePermission.useMessages};

  test('the table: Classes come first wherever sessions are on and the person may book', () {
    final both = {WorkspaceFeature.placeBooking, WorkspaceFeature.sessions};
    expect(shellNavFor(both, owner).first.id, 'classes');
    expect(shellCenterActionFor(both, owner), ShellCenterAction.reserve);
    expect(shellNavFor({WorkspaceFeature.sessions}, owner).first.id, 'classes');
    expect(shellNavFor(both, {WorkspacePermission.useMessages}).map((n) => n.id), isNot(contains('classes')));
    expect(shellNavFor({WorkspaceFeature.placeBooking}, owner).map((n) => n.id), isNot(contains('classes')));
  });

  testWidgets('primary kind studio, coworking further, places and sessions on: Reserve and Classes', (tester) async {
    await _pump(tester, places: true);
    final center = find.byType(ShellCenterButton);
    expect(center, findsOneWidget);
    expect(tester.widget<ShellCenterButton>(center).icon, Icons.event_seat_outlined,
        reason: 'an effective placeBooking shows Reserve, whatever the primary kind');
    expect(find.text('Book a class'), findsOneWidget);
    await tester.tap(find.text('Book a class'));
    await tester.pumpAndSettle();
    expect(GoRouter.of(tester.element(find.byType(Scaffold).first)).routeInformationProvider.value.uri.path, '/sessions/book');
    expect(find.byType(ShellCenterButton), findsOneWidget, reason: 'the bar stays on the classes');
  });

  testWidgets('on the web the menu leads with Reserve, then Classes', (tester) async {
    await _pump(tester, places: true, web: true);
    await tester.tap(find.byTooltip('Open navigation menu'));
    await tester.pumpAndSettle();
    final reserve = find.byKey(const ValueKey('drawer-reserve'));
    final classes = find.byKey(const ValueKey('drawer-nav-classes'));
    final attention = find.byKey(const ValueKey('drawer-attention'));
    expect(reserve, findsOneWidget);
    expect(classes, findsOneWidget);
    expect(attention, findsOneWidget, reason: 'what needs the person is in the menu while the decision surface is on');
    expect(tester.getTopLeft(reserve).dy, lessThan(tester.getTopLeft(classes).dy));
    expect(tester.getTopLeft(classes).dy, lessThan(tester.getTopLeft(attention).dy));
    await tester.tap(attention);
    await tester.pumpAndSettle();
    expect(GoRouter.of(tester.element(find.byType(Scaffold).first)).routeInformationProvider.value.uri.path, '/attention');
  });

  testWidgets('a studio without places still shows Classes', (tester) async {
    await _pump(tester, places: false);
    expect(find.text('Book a class'), findsOneWidget);
    for (final b in tester.widgetList<ShellCenterButton>(find.byType(ShellCenterButton))) {
      expect(b.icon, isNot(Icons.event_seat_outlined));
    }
  });
}

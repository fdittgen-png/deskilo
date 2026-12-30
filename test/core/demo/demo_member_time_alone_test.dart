// SPDX-License-Identifier: AGPL-3.0-or-later
//
// In the Demo the owner, once they are off the team of the open project, puts themselves on it on the page Time and records
// their hours; a project somebody closed meanwhile is refused there as the server refuses it.
import 'package:deskilo/app/app.dart';
import 'package:deskilo/app/router.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/demo_journey.dart';

/// The key [name] of the page.
Finder _k(String name) => find.byKey(ValueKey(name));

/// Lets what runs come to rest.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 500));
  }
}

/// Presses [name] and lets the page answer.
Future<void> _press(WidgetTester tester, String name) async {
  await tester.ensureVisible(_k(name));
  await tester.tap(_k(name));
  await _settle(tester);
}

/// Opens the page Time as the owner of the Demo, whom no team names any more; the projects door of the visit.
Future<ProjectCommand> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1000, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final journey = DemoJourney.start();
  addTearDown(journey.dispose);
  await tester.pumpWidget(UncontrolledProviderScope(container: journey.root, child: const DeskiloRoot()));
  await tester.pumpAndSettle();
  final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
  final door = container.read(projectCommandProvider), project = await _openProject(door);
  for (final e in await _entries(door, project)) {
    if (e['kind'] == 'Partner' && e['worker'] == DemoPersona.owner.memberId) {
      await door('ws-1', 'remove', {'project': project, 'id': e['id']});
    }
  }
  container.read(routerProvider).go(Routes.memberTime);
  await _settle(tester);
  return door;
}

/// The first open project of the Demo.
Future<Object?> _openProject(ProjectCommand door) async =>
    ((await door('ws-1', 'projects', const {}))['projects']! as List).cast<Map<String, Object?>>().firstWhere(
      (p) => p['closed_on'] == null,
    )['id'];

/// The entries of [project].
Future<List<Map<String, Object?>>> _entries(ProjectCommand door, Object? project) async => [
  ...((await door('ws-1', 'entries', {'project': project}))['entries']! as List).cast<Map<String, Object?>>(),
];

void main() {
  final en = AppLocalizationsEn();

  testWidgets('the owner adds themselves at 95.00 and records an hour', (tester) async {
    final door = await _open(tester);
    await _press(tester, 'member-time-add-me-${await _openProject(door)}');
    await tester.enterText(_k('project-team-rate-field'), '95.00');
    await _press(tester, 'project-team-rate-save');
    await _press(tester, 'member-time-add');
    await tester.enterText(find.descendant(of: _k('member-time-minutes'), matching: find.byType(EditableText)), '1:00');
    await tester.enterText(
      find.descendant(of: _k('member-time-label'), matching: find.byType(EditableText)),
      'Hung the lamps',
    );
    await _press(tester, 'member-time-save');
    expect(_k('member-time-save'), findsNothing);
    expect(find.text('Hung the lamps'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('a project closed meanwhile is refused in words, and the rate stays', (tester) async {
    final door = await _open(tester);
    final container = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    // one without any work, which nothing keeps open
    await door('ws-1', 'create', const {
      'id': 'shop-window',
      'title': 'Shop window',
      'category': 'Consulting',
      'customer': 'demo-customer-lumi',
      'starts': '2026-05-01',
      'ends': null,
      'hours': null,
      'budget': null,
    });
    container.invalidate(projectListProvider);
    await _settle(tester);
    await _press(tester, 'member-time-add-me-shop-window');
    await door('ws-1', 'close_project', const {'project': 'shop-window'});
    await tester.enterText(_k('project-team-rate-field'), '95.00');
    await _press(tester, 'project-team-rate-save');
    expect(find.text(en.projectsClosedNow), findsOneWidget);
    expect(find.text('95.00'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}

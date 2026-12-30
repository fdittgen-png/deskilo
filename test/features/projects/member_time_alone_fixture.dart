// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page Time for a person who works alone, over a door that keeps what it is told: projects, the places on their teams
// with the rate of each, and the time recorded there. It refuses what the server refuses, in the order the server does.
import 'package:deskilo/core/demo/data/demo_project_team.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/providers/billing_customer_providers.dart';
import 'package:deskilo/features/money/providers/supplier_providers.dart';
import 'package:deskilo/features/projects/presentation/member_time_screen.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart';
import 'package:deskilo/features/workspace/domain/member.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import 'projects_fixture.dart';

/// Who looks at the page.
const me = Member(
  id: 'member-1',
  workspaceId: ws,
  userId: 'user-1',
  isAdmin: true,
  isOwner: true,
  status: MemberStatus.active,
);

/// The key [name] of the page.
Finder k(String name) => find.byKey(ValueKey(name));

/// The place of the person on the team of [project], invoiced at [sell] an hour.
ProjectRow place(num? sell, {String id = 't-1', String project = 'p-1'}) => {
  ...entry(id, 'Partner', label: 'Member', sell: sell, minutes: 1),
  'project': project,
  'worker': me.id,
};

/// A door that keeps what it is told.
class KeepingDoor extends FakeProjectDoor {
  KeepingDoor({super.projects, super.entries, this.before = false});

  /// Whether it is a server of before: it says of no project whether the person has a rate, and refuses time without one.
  final bool before;

  /// Closes the project [id], as somebody else does it meanwhile.
  void close(String id) => projects.firstWhere((p) => p['id'] == id)['closed_on'] = '2026-12-01';

  /// The places of the person on the team of [project].
  Iterable<ProjectRow> _places(Object? project) =>
      entries.where((e) => e['project'] == project && e['kind'] == 'Partner' && e['worker'] == me.id);

  /// Whether the person has a rate on [project].
  bool _rated(Object? project) => _places(project).any((e) => e['sell'] != null);

  @override
  Future<ProjectRow> call(String w, String op, ProjectRow data) async {
    if (!const {'mine', 'add', 'rate', 'create'}.contains(op)) return super.call(w, op, data);
    calls.add((op, data));
    if (failures[op] case final error?) throw error;
    switch (op) {
      case 'mine':
        return {
          'projects': [
            for (final p in projects)
              if (_places(p['id']).isNotEmpty) {...p, if (!before) 'rated': _rated(p['id'])},
          ],
          'entries': [
            for (final e in entries)
              if (e['kind'] == 'Time') {...e, 'state': 'posted', 'reason': null},
          ],
          'events': const <ProjectRow>[],
        };
      case 'create':
        projects.add({...data, 'closed_on': null});
        return {};
    }
    final project = projects.firstWhere((p) => p['id'] == data['project']);
    final ownTime = op == 'add' && data['kind'] == 'Time';
    final unrated = ownTime && !_rated(project['id']);
    if (before && unrated) throw demoProjectRefused('team', 'no_rate');
    if (project['closed_on'] != null) throw demoProjectRefused('project', 'closed');
    if (op == 'rate') {
      entries.firstWhere((e) => e['id'] == data['id'])['sell'] = num.parse('${data['sell']}');
    } else if (entries.every((e) => e['id'] != data['id'])) {
      entries.add({
        ...data,
        if (data['sell'] case final sell?) 'sell': num.parse('$sell'),
        if (unrated) 'billable': false,
      });
    }
    return {};
  }
}

/// Pumps the page over [door] for a person with [permissions], in a window of [size] at the text scale [text].
Future<void> pumpTime(
  WidgetTester tester,
  KeepingDoor door, {
  Set<WorkspacePermission> permissions = const {WorkspacePermission.issueInvoices, WorkspacePermission.recordProjectTime},
  Set<WorkspaceFeature> features = const {WorkspaceFeature.standaloneInvoicing, WorkspaceFeature.projectTime},
  Size size = const Size(900, 1600),
  double text = 1,
  Brightness brightness = Brightness.light,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      // a failed read stays failed until the person asks again
      retry: (_, _) => null,
      overrides: [
        // a day on which the project of the fixture has begun
        ...standardTestOverrides(serviceCategories: categories(), clock: FixedClock(DateTime.utc(2026, 12, 28, 9))),
        projectCommandProvider.overrideWithValue(door.call),
        billingCustomersProvider.overrideWith((ref, w) async => [customer]),
        suppliersProvider.overrideWith((ref, w) async => [supplier]),
        myPermissionsProvider.overrideWithValue(permissions),
        myMemberProvider.overrideWith((ref) async => me),
        enabledFeaturesSyncProvider.overrideWithValue(features),
      ],
      child: MaterialApp(
        theme: ThemeData(brightness: brightness),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: const MemberTimeScreen(),
      ),
    ),
  );
  await settle(tester);
}

/// Presses [name] and lets the page answer.
Future<void> press(WidgetTester tester, String name) async {
  await tester.ensureVisible(k(name));
  await tester.tap(k(name));
  await settle(tester);
}

/// Fills the open form of a time: [minutes] and what was done.
Future<void> fillTime(WidgetTester tester, {String minutes = '1:30', String work = 'Drew the plan'}) async {
  await tester.enterText(find.descendant(of: k('member-time-minutes'), matching: find.byType(EditableText)), minutes);
  await tester.enterText(find.descendant(of: k('member-time-label'), matching: find.byType(EditableText)), work);
}

/// Types [rate] into the open form of a rate and saves it.
Future<void> saveRate(WidgetTester tester, String rate) async {
  await tester.enterText(k('project-team-rate-field'), rate);
  await press(tester, 'project-team-rate-save');
}

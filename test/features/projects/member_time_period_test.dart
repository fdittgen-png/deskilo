// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The period on the page Time: this week leaves the time of this week and the hours of it that count, the address holds it,
// an address that names days opens narrowed, and all dates bring everything back; on a phone and on a desk.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/projects/data/project_command.dart';
import 'package:deskilo/features/projects/presentation/member_time_screen.dart';
import 'package:deskilo/features/projects/providers/project_providers.dart' show projectCommandProvider;
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/mock_providers.dart';
import 'projects_fixture.dart' show settle;

/// A Tuesday; the week begins on Monday 21 December.
final _clock = FixedClock(DateTime.utc(2026, 12, 22, 9));

/// Two times of this week, one of which still waits, and one of before.
Future<ProjectRow> _door(String workspace, String op, ProjectRow data) async => {
  'projects': [
    {'id': 'p-1', 'title': 'Website', 'starts': '2026-01-01', 'ends': null, 'closed_on': null},
  ],
  'entries': [
    for (final (id, day, minutes, state) in [
      ('before', '2026-12-12', 90, 'posted'),
      ('counted', '2026-12-21', 60, 'posted'),
      ('waiting', '2026-12-22', 30, 'awaiting'),
    ])
      {
        'id': id,
        'project': 'p-1',
        'day': day,
        'at_time': null,
        'minutes': minutes,
        'label': 'Design',
        'state': state,
        'reason': null,
      },
  ],
  'events': const <ProjectRow>[],
};

Finder _key(String key) => find.byKey(ValueKey(key));

/// Opens the page at [at] in a window [width] wide.
Future<void> _open(WidgetTester tester, double width, {String at = Routes.memberTime}) async {
  tester.view.physicalSize = Size(width, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final router = GoRouter(
    initialLocation: at,
    routes: [GoRoute(path: Routes.memberTime, builder: (_, _) => const MemberTimeScreen())],
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(clock: _clock, pinFormats: false),
        projectCommandProvider.overrideWithValue(_door),
        appFormatProvider.overrideWithValue(
          const AppFormat(locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24, weekStart: WeekStartPref.monday),
        ),
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await settle(tester);
}

/// The query of the address the page shows.
Map<String, String> _query(WidgetTester tester) =>
    GoRouter.of(tester.element(find.byType(MemberTimeScreen))).state.uri.queryParameters;

/// The ids of the times shown.
Set<String> _times() => {
  for (final id in ['before', 'counted', 'waiting'])
    if (_key('member-time-$id').evaluate().isNotEmpty) id,
};

/// The hours the page says that count.
String? _total(WidgetTester tester) => tester.widget<Text>(_key('member-time-total')).data;

void main() {
  for (final width in [390.0, 1440.0]) {
    testWidgets('at ${width.round()} this week narrows the time and the hours that count, and all dates bring it back', (
      tester,
    ) async {
      await _open(tester, width);
      expect(_times(), {'before', 'counted', 'waiting'});
      final whole = _total(tester);

      await tester.tap(_key('project-period-week'));
      await settle(tester);
      expect(_query(tester), {'from': '2026-12-21', 'to': '2026-12-27'});
      expect(_times(), {'counted', 'waiting'});
      // the half hour that waits is shown and counts for nothing yet
      expect(_total(tester), '1 h counted, by work day');
      expect(_total(tester), isNot(whole));

      await tester.tap(find.byTooltip('All dates'));
      await settle(tester);
      expect(_query(tester), isEmpty);
      expect(_times(), {'before', 'counted', 'waiting'});
      expect(_total(tester), whole);
      expect(tester.takeException(), isNull);
    });

    testWidgets('at ${width.round()} an address with days nobody worked says so and is left again', (tester) async {
      await _open(tester, width, at: '${Routes.memberTime}?from=2026-11-01&to=2026-11-30');
      expect(_times(), isEmpty);
      expect(_key('member-time-none-found'), findsOneWidget);
      expect(_key('member-time-none'), findsNothing);
      expect(_key('member-time-total'), findsNothing);

      await tester.tap(_key('project-period-week'));
      await settle(tester);
      expect(_times(), {'counted', 'waiting'});
    });
  }
}

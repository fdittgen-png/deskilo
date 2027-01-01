// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The calendar of a business in an app of its own, on `/calendar`: the page with its address and nothing around it. A tap
// that leads elsewhere shows where to.
import 'package:deskilo/app/calendar/business_calendar_page.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../demo_money.dart';
import '../fake_calendar_repository.dart';
import '../mock_providers.dart';

/// Shows `/calendar[query]` at [size] in a business with [flags], or in [workspace] as the test made it, as somebody who
/// administers it or a plain member; what its classes are made of, another [format] of dates and another [clock], only where a
/// test brings them.
Future<({FakeCalendarRepository calendar, FakeWorkspaceRepository workspace})> pumpBusinessCalendar(
  WidgetTester tester, {
  FakeCalendarRepository? calendar,
  Map<String, Object?> flags = const {},
  bool admin = true,
  FakeWorkspaceRepository? workspace,
  Size size = const Size(1280, 900),
  String query = '',
  DemoMoney? money,
  SessionResourceRepository? sessionResources,
  SessionTimetableRepository? sessionTimetable,
  SessionRoomReservationPort? sessionRoomReservations,
  AppFormat? format,
  Clock? clock,
  List<Override> overrides = const [],
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final rows = calendar ?? FakeCalendarRepository();
  final business =
      workspace ??
      (FakeWorkspaceRepository.withWorkspace(featureFlags: flags)
        ..memberNames = {'member-1': 'Flo', 'member-2': 'Ana'});
  if (!admin) business.myMember = business.myMember.copyWith(isAdmin: false, isOwner: false);
  final router = GoRouter(
    initialLocation: '/calendar$query',
    routes: [
      GoRoute(
        path: '/calendar',
        builder: (_, state) => BusinessCalendarPage(query: state.uri.queryParameters),
      ),
    ],
    errorBuilder: (_, state) => Material(child: Text('went to ${state.uri}')),
  );
  addTearDown(router.dispose);
  await tester.pumpWidget(
    ProviderScope(
      retry: (_, _) => null,
      overrides: [
        ...standardTestOverrides(
          calendar: rows,
          workspace: business,
          money: money,
          sessionResources: sessionResources,
          sessionTimetable: sessionTimetable,
          sessionRoomReservations: sessionRoomReservations,
          pinFormats: format == null,
          clock: clock,
        ),
        if (format != null) ...[
          appFormatProvider.overrideWithValue(format),
          personalFormatProvider.overrideWithValue(format),
        ],
        ...overrides,
      ],
      child: MaterialApp.router(
        locale: const Locale('en'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        routerConfig: router,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (calendar: rows, workspace: business);
}

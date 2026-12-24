// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes to book, in the whole app and on a fixed set of them: opened, stepped to a day, and what stands on it.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_sessions.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../class_book.dart';
import '../mock_providers.dart';

/// A clock a test moves.
class MovingClock implements Clock {
  MovingClock(this.at);

  DateTime at;

  @override
  DateTime now() => at;
}

class _Chosen extends LocaleController {
  _Chosen(this.locale);

  final Locale locale;

  @override
  Future<Locale?> build() async => locale;
}

/// Opens the page at [size] with the words [query] in its address, on [book] or the fixed classes at the tests' time.
Future<DemoSessionBooking> pumpClassesToBook(
  WidgetTester tester, {
  Size size = const Size(390, 844),
  String query = '',
  DemoSessionBooking? book,
  MovingClock? clock,
  Locale? locale,
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final at = clock ?? MovingClock(kTestNow), shown = book ?? classBook(at.now);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionBooking: shown, clock: at),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
        ),
        if (locale != null) localeControllerProvider.overrideWith(() => _Chosen(locale)),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('${Routes.sessionBooking}$query'));
  await tester.pumpAndSettle();
  return shown;
}

/// The line of the class [id] in the list.
Finder classLine(String id) => find.byKey(ValueKey('demo-session-$id'));

/// The button that does [act] (book, take, cancel, ask, withdraw) with the class [id].
Finder classAct(String act, String id) => find.byKey(ValueKey('session-$act-demo-session-$id'));

/// Taps [what] once it is in sight.
Future<void> tapSeen(WidgetTester tester, Finder what) async {
  await tester.ensureVisible(what);
  await tester.pumpAndSettle();
  await tester.tap(what);
  await tester.pumpAndSettle();
}

/// The places the person of the page holds or waits for in [book], by class.
Future<Map<String, SessionBookingState>> placesHeld(WidgetTester tester, DemoSessionBooking book) async {
  final me = ProviderScope.containerOf(tester.element(find.byType(Scaffold).last)).read(myMemberProvider).value!.id;
  return {
    for (final place in await book.bookingsOf('ws-1', me))
      if (place.state != SessionBookingState.cancelled) place.sessionId.replaceFirst('demo-session-', ''): place.state,
  };
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Today of a person without a place, while what decides about the first visit is still being read: the page loads, so no
// button of the usual sections stands there to vanish under the hand. A source that failed gives the usual sections with
// their Try again, and a person with a place waits for nothing.
import 'dart:async';

import 'package:deskilo/core/ui/loading_view.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/features/reservations/domain/my_reservations.dart';
import 'package:deskilo/features/reservations/providers/reservation_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/no_my_sessions.dart';
import 'me_app.dart';

/// A host whose bookings come when the test says so.
class _SlowBookings implements MyReservationsRepository {
  /// Completed with true for an empty answer, with false for a failure.
  final Completer<bool> answer = Completer();

  @override
  Future<MyReservationsLimits> limits() async =>
      const MyReservationsLimits(windowDays: 7, maxDays: 60, concurrency: 4, timeout: Duration(minutes: 5));

  @override
  Future<MyReservationsPage> page(MyReservationsSource source, MyReservationsQuery query) async {
    if (!await answer.future) throw StateError('down');
    return MyReservationsPage(source: source.installationId, items: const [], next: null, hasMore: false);
  }
}

/// Today with the bookings of [slow], for a person without a place unless [workspace] has some.
Future<void> _today(WidgetTester tester, _SlowBookings slow, {FakeWorkspaceRepository? workspace}) async {
  final router = await pumpMeApp(
    tester,
    workspace: workspace ?? FakeWorkspaceRepository(workspaces: []),
    size: const Size(420, 2400),
    settles: false,
    extraOverrides: [
      personalShellEnabledProvider.overrideWithValue(true),
      noMySessions,
      myReservationsRepositoryProvider.overrideWithValue(slow),
      myReservationsSourcesProvider.overrideWith(
        (ref) async => const [
          MyReservationsSource(installationId: 'inst-a', workspaceIds: ['ws-1'], hostedHere: true, labels: ['Pézenas']),
        ],
      ),
    ],
  );
  router.go('/me');
  await _frames(tester);
}

/// Some frames, without waiting for the end of what moves: a page that loads never settles.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

void main() {
  testWidgets('a slow answer: the page loads, then the welcome stands there', (tester) async {
    final slow = _SlowBookings();
    await _today(tester, slow);
    expect(find.byType(LoadingView), findsOneWidget);
    expect(find.text('Create a business'), findsNothing);
    expect(_key('me-overview-next'), findsNothing);
    expect(_key('me-first-visit'), findsNothing);
    slow.answer.complete(true);
    await tester.pumpAndSettle();
    expect(_key('me-first-visit'), findsOneWidget);
    expect(find.byType(LoadingView), findsNothing);
  });

  testWidgets('a failed answer: the usual sections, not a page that loads for ever', (tester) async {
    final slow = _SlowBookings();
    await _today(tester, slow);
    slow.answer.complete(false);
    await tester.pumpAndSettle();
    expect(find.byType(LoadingView), findsNothing);
    expect(_key('me-first-visit'), findsNothing);
    expect(_key('me-overview-next'), findsOneWidget);
  });

  testWidgets('a person with a place waits for nothing', (tester) async {
    final slow = _SlowBookings();
    await _today(tester, slow, workspace: twoSpaces());
    expect(_key('me-overview-next'), findsOneWidget);
    expect(find.descendant(of: _key('me-overview'), matching: find.byType(LoadingView)), findsNothing);
    slow.answer.complete(true);
    await tester.pumpAndSettle();
  });
}

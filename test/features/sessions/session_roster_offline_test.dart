// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5254 -- the roster offline: a check-in whose answer is lost is kept on the device, its place says "not sent yet" and
// offers nothing else, and sending it once the connection is back checks the person in; a check-in delivered after the
// close says "needs review" until someone has seen it.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/pg_code.dart';
import 'package:deskilo/core/demo/seed/demo_session_seed.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/ui/async_read_body.dart' show ReadFailureBanner;
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/roster_outbox.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_roster.dart';
import 'package:deskilo/features/sessions/providers/session_roster_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/in_memory_roster_outbox_store.dart';
import '../../helpers/mock_providers.dart';
import '../../helpers/recording_switch.dart';

const _yoga = 'demo-roster-session-yoga';
const _jade = 'demo-roster-booking-jade';
const _hugo = 'demo-roster-booking-hugo';

/// The roster's server, whose commands can lose their answer.
class _Flaky implements SessionRosterPort {
  _Flaky(this._inner);

  final InMemorySessionRoster _inner;
  bool offline = false;

  /// What reading the people of a class fails with; null, it answers.
  Object? failure;

  Future<RosterAnswer> _send(Future<RosterAnswer> Function() act) =>
      offline ? Future.error(Exception('ClientException: connection closed')) : act();

  @override
  Future<List<RosterDaySession>> day(String workspaceId, {required DateTime from, required DateTime to, bool mine = true}) =>
      _inner.day(workspaceId, from: from, to: to, mine: mine);

  @override
  Future<SessionRoster> roster(String workspaceId, String sessionId) =>
      switch (failure) {
        null => _inner.roster(workspaceId, sessionId),
        final error => Future.error(error),
      };

  @override
  Future<RosterAnswer> checkIn(String workspaceId, {required String requestId, required String bookingId}) =>
      _send(() => _inner.checkIn(workspaceId, requestId: requestId, bookingId: bookingId));

  @override
  Future<RosterAnswer> markAttendance(
    String workspaceId, {
    required String requestId,
    required String bookingId,
    required bool came,
  }) => _send(() => _inner.markAttendance(workspaceId, requestId: requestId, bookingId: bookingId, came: came));

  @override
  Future<RosterAnswer> reportLateCheckIn(String workspaceId, {required String requestId, required String bookingId}) =>
      _send(() => _inner.reportLateCheckIn(workspaceId, requestId: requestId, bookingId: bookingId));

  @override
  Future<RosterAnswer> walkIn(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required ClientChoice client,
  }) => _inner.walkIn(workspaceId, requestId: requestId, sessionId: sessionId, client: client);
}

/// Opens the roster of the yoga class; [filming] says whether the app is being filmed, else the features decide it.
Future<_Flaky> _pump(WidgetTester tester, InMemoryRosterOutboxStore store, {RecordingOverride? filming}) async {
  tester.view.physicalSize = const Size(1024, 1366);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final seed = demoSessionRosters(kTestNow);
  final port = _Flaky(InMemorySessionRoster(sessions: seed.sessions, mine: seed.mine, now: () => kTestNow));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionRoster: port),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        rosterOutboxStoreProvider.overrideWithValue(store),
        ?filming?.override,
        rosterOutboxOwnerProvider.overrideWithValue(
          (ws) => RosterOutboxOwner(installation: 'host.test', account: 'user-1', workspaceId: ws),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionRosterOf(_yoga)));
  await tester.pumpAndSettle();
  return port;
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// Reads the people of the yoga class again, as coming back to the page does.
Future<void> _readAgain(WidgetTester tester) async {
  ProviderScope.containerOf(
    tester.element(find.byType(Scaffold).first),
    listen: false,
  ).invalidate(sessionRosterProvider((workspaceId: 'ws-1', sessionId: _yoga)));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a lost check-in waits as "not sent yet" and is sent once the connection is back', (tester) async {
    final store = InMemoryRosterOutboxStore();
    final port = await _pump(tester, store)
      ..offline = true;
    await tester.tap(_key('roster-checkin-$_jade'));
    await tester.pumpAndSettle();
    expect(_key('roster-not-sent-$_jade'), findsOneWidget);
    expect(_key('roster-checkin-$_jade'), findsNothing, reason: 'nothing else is offered while it waits');
    expect(find.text('1 change not sent yet'), findsOneWidget);
    expect(store.value, contains(_jade));

    port.offline = false;
    await tester.tap(_key('roster-send-queued'));
    await tester.pumpAndSettle();
    expect(_key('roster-not-sent-$_jade'), findsNothing);
    expect(_key('roster-unsent'), findsNothing);
    expect(tester.widget<Text>(_key('roster-state-$_jade')).data, matches(RegExp(r'Came at \d\d:\d\d')));
    expect(store.value, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a check-in delivered after the close says "needs review" until it is seen', (tester) async {
    final store = InMemoryRosterOutboxStore();
    const owner = RosterOutboxOwner(installation: 'host.test', account: 'user-1', workspaceId: 'ws-1');
    final entry = RosterOutboxEntry(
      requestId: 'r-1',
      correctionId: 'r-2',
      act: RosterOutboxAct.checkIn,
      bookingId: _hugo,
      sessionId: _yoga,
      installation: owner.installation,
      account: owner.account,
      workspaceId: 'ws-1',
      mark: RosterOutboxMark.needsReview,
    );
    store.value = '[${_json(entry)}]';
    await _pump(tester, store); // the test business is ws-1
    expect(_key('roster-needs-review-$_hugo'), findsOneWidget);
    await tester.tap(_key('roster-review-seen-$_hugo'));
    await tester.pumpAndSettle();
    expect(_key('roster-needs-review-$_hugo'), findsNothing);
  });

  testWidgets('people read before the connection went stay on the roster and can be checked in', (tester) async {
    final port = await _pump(tester, InMemoryRosterOutboxStore(), filming: recordingSwitch());
    expect(find.textContaining('Jade'), findsWidgets);

    port
      ..failure = http.ClientException('connection closed')
      ..offline = true;
    await _readAgain(tester);
    expect(find.byType(ReadFailureBanner), findsWidgets);
    expect(find.textContaining('Jade'), findsWidgets);
    await tester.tap(_key('roster-checkin-$_jade'));
    await tester.pumpAndSettle();
    expect(_key('roster-not-sent-$_jade'), findsOneWidget);
  });

  testWidgets('a roster the server refuses to read again shows nobody', (tester) async {
    final port = await _pump(tester, InMemoryRosterOutboxStore(), filming: recordingSwitch());
    expect(find.textContaining('Jade'), findsWidgets);

    port.failure = const PostgrestException(message: 'permission denied', code: PgCode.insufficientPrivilege);
    await _readAgain(tester);
    expect(find.byType(ReadFailureBanner), findsWidgets);
    expect(find.textContaining('Jade'), findsNothing);
  });

  testWidgets('while the app is filmed a roster that cannot be read again shows nobody', (tester) async {
    final port = await _pump(tester, InMemoryRosterOutboxStore(), filming: recordingSwitch(start: true));
    expect(_key('roster-checkin-$_jade'), findsOneWidget);

    port.failure = http.ClientException('connection closed');
    await _readAgain(tester);
    expect(find.byType(ReadFailureBanner), findsOneWidget);
    expect(_key('roster-checkin-$_jade'), findsNothing);
  });
}

String _json(RosterOutboxEntry e) =>
    '{${e.toJson().entries.map((x) => '"${x.key}":"${x.value}"').join(',')}}';

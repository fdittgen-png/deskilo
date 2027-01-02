// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The page of the chosen date and the banner over every page: what is said before a date is set, the days on the way, a day that stops,
// a refusal and the way back.
import 'package:deskilo/app/demo_workspace_clock.dart';
import 'package:deskilo/app/shell/chosen_date_banner.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/clock_doubt.dart';
import 'package:deskilo/features/workspace/domain/workspace_clock.dart';
import 'package:deskilo/features/workspace/presentation/screens/system_date_screen.dart';
import 'package:deskilo/features/workspace/providers/workspace_clock_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// The server of a test business: it stops at [stopsAt] days left until repaired, and refuses with [refusal].
class _Server extends DemoWorkspaceClockRepository {
  _Server() : super(now: () => kTestNow, timezone: 'UTC');

  PostgrestException? refusal;
  Object? readFailure;

  /// Who reads may change the date.
  bool may = true;
  int? stopsAt;
  int runs = 0;

  @override
  Future<WorkspaceClock> read(String workspaceId) async {
    if (readFailure case final failure?) Error.throwWithStackTrace(failure, StackTrace.current);
    final c = await super.read(workspaceId);
    if (!may) return WorkspaceClock(workspaceId: c.workspaceId, revision: c.revision, timezone: c.timezone, now: c.now, realNow: c.realNow, chosenAt: c.chosenAt);
    return _stands && c.daysLeft == stopsAt ? _stopped(c) : c;
  }

  /// A day was tried and stopped; every later read says so until it is repaired.
  bool _stands = false;

  /// [c] with the day that stopped.
  WorkspaceClock _stopped(WorkspaceClock c) => WorkspaceClock(
    workspaceId: c.workspaceId, revision: c.revision, timezone: c.timezone, now: c.now, realNow: c.realNow, chosenAt: c.chosenAt,
    daysLeft: c.daysLeft, mayChange: true, stopped: (day: '2026-08-03', job: 'deskilo-session-attendance', code: DkCode.dkt06, reason: DkCode.dkg07),
  );

  @override
  Future<WorkspaceClock> choose(String workspaceId, DateTime local, {required int revision, bool runs = false, ClockHour? hour}) {
    if (refusal case final refusal? when hour == null) throw refusal;
    return super.choose(workspaceId, local, revision: revision, runs: runs, hour: hour);
  }

  @override
  Future<WorkspaceClock> runDay(String workspaceId) async {
    runs++;
    final c = await read(workspaceId);
    if (c.daysLeft != stopsAt) return super.runDay(workspaceId);
    _stands = true;
    return _stopped(c);
  }
}

/// A clock a test moves on.
class _MovingClock implements Clock {
  DateTime at = kTestNow;

  @override
  DateTime now() => at;
}

/// Shows [child] for a business whose date [server] holds, on a narrow screen with double text in German where [narrow].
Future<void> _pump(WidgetTester tester, _Server server, Widget child, {bool narrow = false, Clock? clock}) async {
  if (narrow) {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  await pumpApp(
    tester,
    child,
    locale: Locale(narrow ? 'de' : 'en'),
    overrides: [
      ...standardTestOverrides(workspaceClocks: server, clock: clock),
      workspaceClockProvider.overrideWith((ref, id) async => (clock: await server.read(id), heard: kTestNow)),
    ],
  );
  await tester.pumpAndSettle();
}

/// Presses what [finder] finds, wherever it stands on the page.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Presses what carries [key].
Future<void> _press(WidgetTester tester, String key) => _tap(tester, find.byKey(ValueKey(key)));

String _text(WidgetTester tester, String key) => tester.widget<Text>(find.byKey(ValueKey(key))).data!;

void main() {
  testWidgets('on real time its clock goes on with the minutes, and the switch says what its position does', (tester) async {
    final clock = _MovingClock();
    await _pump(tester, _Server(), const SystemDateScreen(), clock: clock);
    final before = _text(tester, 'system-date-now');
    clock.at = clock.at.add(const Duration(minutes: 7));
    await tester.pump(const Duration(minutes: 1));
    expect(_text(tester, 'system-date-now'), isNot(before));
    expect(find.text('Off: the time stands still until you change it.'), findsOneWidget);
    await _press(tester, 'system-date-runs');
    expect(find.text('Off: the time stands still until you change it.'), findsNothing);
    expect(find.text('On: the time runs on at normal speed from the date you set.'), findsOneWidget);
  });

  testWidgets('it says what will happen, runs the days, and goes back to real time', (tester) async {
    final server = _Server();
    await _pump(tester, server, const SystemDateScreen());
    expect(_text(tester, 'system-date-will'), 'No day is run, and nothing is made.');
    await _press(tester, 'system-date-next-day');
    await _press(tester, 'system-date-next-day');
    expect(_text(tester, 'system-date-will'), startsWith('2 days are run, each with its jobs: Send payment reminders'));
    expect(server.runs, 0);
    await _press(tester, 'system-date-apply');
    expect(server.runs, 2);
    expect(find.byKey(const ValueKey('system-date-go-on')), findsNothing);
    await _press(tester, 'system-date-reset');
    expect(find.text('This business has real time.'), findsOneWidget);
  });

  testWidgets('a day that stops says which job, and the same day is tried again', (tester) async {
    final server = _Server()..stopsAt = 1;
    await _pump(tester, server, const SystemDateScreen());
    await _press(tester, 'system-date-next-day');
    await _press(tester, 'system-date-next-day');
    await _press(tester, 'system-date-apply');
    expect(_text(tester, 'system-date-stopped'), contains('This job stopped: Close the attendance of past classes.'));
    expect(_text(tester, 'system-date-why'), startsWith('A rule of the app refused what the job wanted to write.'));
    expect(find.text('Code for support: DKT06 · DKG07'), findsOneWidget);
    expect((await server.read('w')).dated, isFalse); // another business is untouched
    server.stopsAt = null;
    await _press(tester, 'system-date-go-on');
    expect(find.byKey(const ValueKey('system-date-go-on')), findsNothing);
    expect(find.byKey(const ValueKey('system-date-apply')), findsOneWidget);
  });

  testWidgets('for an earlier day it says what the pages show of the time before the business existed', (tester) async {
    await _pump(tester, _Server(), const SystemDateScreen());
    await _press(tester, 'system-date-next-day');
    expect(find.byKey(const ValueKey('system-date-before')), findsNothing);
    for (final part in [find.byTooltip('Select date'), find.byTooltip('Previous month'), find.text('15'), find.text('OK')]) {
      await _tap(tester, part);
    }
    expect(_text(tester, 'system-date-before'), 'For the days before the business was created, lists stay empty and figures show nothing or zero.');
    expect(_text(tester, 'system-date-will'), 'No day is run, and nothing is made.');
  });

  testWidgets('a time that comes twice is asked about, and the picked date stays', (tester) async {
    final server = _Server()..refusal = const PostgrestException(message: 'twice', code: DkCode.dkt04, details: '{"reason": "twice"}');
    await _pump(tester, server, const SystemDateScreen());
    expect(find.byKey(const ValueKey('system-date-day')), findsOneWidget);
    await _press(tester, 'system-date-next-day');
    final picked = _text(tester, 'system-date-will');
    await _press(tester, 'system-date-apply');
    expect(_text(tester, 'system-date-will'), picked);
    await tester.ensureVisible(find.text('The second time'));
    await tester.tap(find.text('The second time'));
    await tester.pumpAndSettle();
    await _press(tester, 'system-date-apply');
    expect(server.runs, 1);
  });

  testWidgets('page and banner fit 360 px with double text in German', (tester) async {
    final server = _Server();
    await _pump(tester, server, const SystemDateScreen(), narrow: true);
    await _press(tester, 'system-date-next-month');
    await _press(tester, 'system-date-time');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('who may not change the date reads it in the banner and on the page why, and finds nothing to press', (tester) async {
    final server = _Server();
    await server.choose('w', DateTime(2026, 1, 31, 16, 30), revision: 0);
    server.may = false;
    await _pump(tester, server, const Column(children: [ChosenDateBanner('w')]), narrow: true);
    expect(find.textContaining('2026').hitTestable(), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    await _pump(tester, server, const SystemDateScreen(business: 'w'));
    expect(find.byKey(const ValueKey('system-date-not-owner')), findsOneWidget);
    for (final control in ['system-date-apply', 'system-date-reset', 'system-date-day', 'system-date-changes', 'system-date-days']) {
      expect(find.byKey(ValueKey(control)), findsNothing, reason: control);
    }
  });

  testWidgets('the banner goes back to real time after one question, on a narrow screen with large German text', (tester) async {
    final server = _Server();
    await server.choose('w', DateTime(2026, 1, 31, 16, 30), revision: 0);
    await _pump(tester, server, const Column(children: [ChosenDateBanner('w')]), narrow: true);
    await _press(tester, 'chosen-date-banner-reset');
    expect((await server.read('w')).dated, isTrue, reason: 'it asks first');
    await _press(tester, 'chosen-date-reset-no');
    expect(find.byKey(const ValueKey('chosen-date-banner')), findsOneWidget);
    await _press(tester, 'chosen-date-banner-reset');
    await _press(tester, 'chosen-date-reset-yes');
    expect((await server.read('w')).dated, isFalse);
    expect(find.byType(TextButton), findsNothing, reason: 'nothing stands here in real time');
    expect(tester.takeException(), isNull);
  });

  testWidgets('the record names who changed the date, and each day with its jobs and what they did', (tester) async {
    final server = _Server()..by = (name: 'Ada Lovelace');
    await _pump(tester, server, const SystemDateScreen());
    await _press(tester, 'system-date-next-day');
    await _press(tester, 'system-date-apply');
    server.by = (name: null);
    await _press(tester, 'system-date-reset');
    await _press(tester, 'system-date-changes');
    expect(find.textContaining(RegExp(r'^Changed on .*2026.*, real time, by Ada Lovelace$')), findsOneWidget);
    expect(find.textContaining(RegExp(r'^Changed on .*2026.*, real time, by somebody who is not in this business now$')), findsOneWidget);
    await _press(tester, 'system-date-days');
    expect(find.textContaining(RegExp(r'2026 · Send payment reminders$')), findsOneWidget);
    expect(find.text('Done, nothing was due'), findsWidgets);
  });

  test('the server says the name, that the person is gone, or nothing of it', () {
    final read = ClockHistory.fromJson({
      'days': const <Object?>[],
      'changes': [
        for (final who in [{'changed_by_name': 'Ada'}, {'changed_by_name': null}, {'changed_by_name': ''}, const <String, Object?>{}])
          {'changed_at': '2026-12-30T13:03:00Z', 'chosen_before': null, 'chosen_after': null, ...who},
      ],
    });
    expect([for (final change in read.changes) change.by], [(name: 'Ada'), (name: null), null, null]);
  });

  testWidgets('the banner says the date, and after a refused call the new one with a second look', (tester) async {
    final server = _Server();
    await server.choose('w', DateTime(2026, 1, 31, 16, 30), revision: 0);
    await _pump(tester, server, const Column(children: [ChosenDateBanner('w')]), narrow: true);
    expect(find.byKey(const ValueKey('chosen-date-banner')), findsOneWidget);
    expect(find.textContaining('2026').hitTestable(), findsOneWidget);
    expect(find.textContaining('31'), findsOneWidget);
    expect(find.byKey(const ValueKey('chosen-date-changed')), findsNothing);
    await server.choose('w', DateTime(2026, 1, 30, 9), revision: 1); // another device
    clockDoubts.value++; // a call of this one is refused
    await tester.pumpAndSettle();
    expect(find.textContaining('30'), findsWidgets);
    await tester.tap(find.byKey(const ValueKey('chosen-date-changed-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chosen-date-changed')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no banner with real time; a date that cannot be read says so and is read again', (tester) async {
    final server = _Server()..readFailure = StateError('no line');
    await _pump(tester, server, const Column(children: [ChosenDateBanner('w')]));
    expect(find.textContaining('Nothing is saved until it is'), findsOneWidget);
    server.readFailure = null;
    await tester.tap(find.byKey(const ValueKey('chosen-date-unread-action')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('chosen-date-unread')), findsNothing);
    expect(find.byKey(const ValueKey('chosen-date-banner')), findsNothing);
  });
}

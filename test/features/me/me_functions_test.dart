// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4758 -- every Me function is always available, and each person hides what they do not use, for themself.
//   * Nothing is hidden until the person says so; a function inside the calendar is hidden with it.
//   * The settings card switches a function and waits while the calendar is hidden.
//   * A hidden Discover or Messages leaves the tabs; Home, Spaces, My data and Me always stay.
//   * The calendar hides its meetings and its export when the person hid them.
//   * The Demo person hides the calendar's export.
// No Demo overrides: each test states the person's choice through a fake of the store.
import 'dart:async';

import 'package:deskilo/core/demo/data/demo_me_functions.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/session/session_source.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/domain/me_functions.dart';
import 'package:deskilo/features/me/presentation/me_calendar_screen.dart';
import 'package:deskilo/features/me/presentation/me_functions_card.dart';
import 'package:deskilo/features/me/presentation/me_shell.dart';
import 'package:deskilo/features/me/providers/me_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../helpers/board_finders.dart';
import '../../helpers/pump_app.dart';

final _now = DateTime(2026, 5, 13, 8);

class _Choice implements MeFunctionsRepository {
  _Choice([Set<MeFunction>? hidden]) : _hidden = {...?hidden};

  final Set<MeFunction> _hidden;
  final changes = <String>[];

  /// #4810 -- when set, the read never answers (still loading).
  Completer<Set<MeFunction>>? waiting;

  @override
  Future<Set<MeFunction>> hidden() async =>
      waiting != null ? waiting!.future : {..._hidden};

  @override
  Future<Set<MeFunction>> set(
    MeFunction function, {
    required bool shown,
  }) async {
    changes.add('${function.wire}=$shown');
    shown ? _hidden.remove(function) : _hidden.add(function);
    return {..._hidden};
  }
}

class _Calendar implements MeCalendarRepository {
  @override
  Future<MeCalendarPage> page(
    DateTime from,
    DateTime to, {
    MeCalendarCursor? after,
    int limit = 200,
  }) async => MeCalendarPage([
    MeCalendarItem(
      kind: MeCalendarKind.meeting,
      id: 'm-1',
      businessId: '',
      business: '',
      member: true,
      at: DateTime(2026, 5, 13, 10),
      until: DateTime(2026, 5, 13, 11),
      title: 'Coffee and planning',
      state: 'organiser',
      key: 'meeting:m-1',
    ),
  ]);
}

List<Override> _signedIn(_Choice choice) => [
  meFunctionsRepositoryProvider.overrideWithValue(choice),
  sessionStateProvider.overrideWith((ref) => Stream.value('me')),
];

Future<ProviderContainer> _read(_Choice choice) async {
  final container = ProviderContainer(overrides: _signedIn(choice));
  addTearDown(container.dispose);
  container.listen(meHiddenFunctionsProvider, (_, _) {});
  await container.read(meHiddenFunctionsProvider.future);
  return container;
}

/// The sheet's read, a write, and the read again reach the screen.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

void main() {
  test('nothing is hidden until the person says so', () async {
    final c = await _read(_Choice());
    for (final f in MeFunction.values) {
      expect(c.read(meFunctionShownProvider(f)), isTrue, reason: f.name);
    }
    expect(c.read(meCalendarEnabledProvider), isTrue);
  });

  test('meetings and the export are hidden with the calendar', () async {
    final c = await _read(_Choice({MeFunction.calendar}));
    expect(c.read(meCalendarEnabledProvider), isFalse);
    expect(c.read(meFunctionShownProvider(MeFunction.meetings)), isFalse);
    expect(c.read(meFunctionShownProvider(MeFunction.calendarFeed)), isFalse);
    expect(c.read(meFunctionShownProvider(MeFunction.discover)), isTrue);
  });

  test('a hidden Discover or Messages leaves the tabs; Today, Calendar, Spaces, My data and Me stay', () {
    final hidden = {MeFunction.discover, MeFunction.messages};
    expect(visibleMeTabs(MeTab.legacy, hidden), [MeTab.home, MeTab.me]);
    expect(visibleMeTabs(MeTab.destinations, hidden), [
      MeTab.home,
      MeTab.calendar,
      MeTab.spaces,
      MeTab.data,
    ]);
    expect(visibleMeTabs(MeTab.destinations, const {}), MeTab.destinations);
  });

  testWidgets('#4810 no switch acts before the person\'s saved choice is read', (tester) async {
    final choice = _Choice()..waiting = Completer();
    await pumpApp(
      tester,
      const Material(child: MeFunctionsCard()),
      overrides: _signedIn(choice),
    );
    await tester.pump();
    final calendar = find.byKey(const ValueKey('me-function-calendar'));
    expect(tester.widget<SwitchListTile>(calendar).onChanged, isNull);
    choice.waiting!.complete(<MeFunction>{});
    await _settle(tester);
    expect(tester.widget<SwitchListTile>(calendar).onChanged, isNotNull);
  });

  testWidgets(
    'the settings card hides a function, and its parts wait while the calendar is hidden',
    (tester) async {
      final choice = _Choice();
      await pumpApp(
        tester,
        const Material(child: MeFunctionsCard()),
        overrides: _signedIn(choice),
      );
      await _settle(tester);
      final calendar = find.byKey(const ValueKey('me-function-calendar'));
      expect(tester.widget<SwitchListTile>(calendar).value, isTrue);
      await tester.tap(calendar);
      await _settle(tester);
      expect(choice.changes, ['calendar=false']);
      expect(
        tester.widget<SwitchListTile>(calendar).value,
        isFalse,
        reason: 'read again after the change',
      );
      final meetings = tester.widget<SwitchListTile>(
        find.byKey(const ValueKey('me-function-meetings')),
      );
      expect(
        meetings.onChanged,
        isNull,
        reason: 'meetings live in the calendar',
      );
      await tester.tap(calendar);
      await _settle(tester);
      expect(choice.changes, ['calendar=false', 'calendar=true']);
      expect(
        tester.widget<SwitchListTile>(calendar).value,
        isTrue,
        reason: 'shown again, nothing lost',
      );
    },
  );

  testWidgets(
    'the calendar hides its meetings and its export when the person hid them',
    (tester) async {
      final router = GoRouter(
        initialLocation: '/me/calendar',
        routes: [
          GoRoute(
            path: '/me/calendar',
            builder: (_, _) =>
                MeCalendarScreen(openBusiness: (_, _, _) async {}),
          ),
        ],
      );
      Future<void> show(Set<MeFunction> hidden) async {
        await tester.pumpWidget(const SizedBox.shrink());
        await pumpApp(
          tester,
          null,
          router: router,
          size: const Size(420, 1400),
          overrides: [
            ..._signedIn(_Choice(hidden)),
            clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
            meCalendarRepositoryProvider.overrideWithValue(_Calendar()),
          ],
        );
        await _settle(tester);
      }

      // nothing hidden: a new meeting in sight, the export behind the three dots
      await show(const {});
      expect(
        find.byKey(const ValueKey('me-calendar-new-meeting')),
        findsOneWidget,
      );
      expect(boardEntry('Coffee and planning'), findsOneWidget);
      await press(tester, find.byKey(const ValueKey('me-calendar-more')));
      expect(find.byKey(const ValueKey('me-calendar-download')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('me-calendar-subscribe')),
        findsOneWidget,
      );

      await show(const {MeFunction.meetings, MeFunction.calendarFeed});
      expect(
        find.byKey(const ValueKey('me-calendar-new-meeting')),
        findsNothing,
      );
      expect(find.byKey(const ValueKey('me-calendar-download')), findsNothing);
      expect(find.byKey(const ValueKey('me-calendar-subscribe')), findsNothing);
      expect(
        find.byKey(const ValueKey('me-calendar-more')),
        findsNothing,
        reason: 'nothing is left to stand behind the three dots',
      );
      expect(
        boardEntry('Coffee and planning'),
        findsNothing,
      );
    },
  );

  test(
    'the Demo person hides the calendar export, and can show it again',
    () async {
      final demo = DemoMeFunctions.of(DemoFixture.build());
      expect(await demo.hidden(), {MeFunction.calendarFeed});
      expect(await demo.set(MeFunction.calendarFeed, shown: true), isEmpty);
    },
  );
}

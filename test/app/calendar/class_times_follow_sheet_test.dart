// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The sheet after a class got other usual places or another kind of room: how many planned times keep the old ones, who
// stays because more people booked than fit, what the button does, and what is said when the planner refuses or when no
// answer comes. On a phone and at the desk, also with double text.
import 'dart:io' show SocketException;

import 'package:deskilo/app/calendar/class_times_follow_sheet.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/business_calendar.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/domain/class_left_alone.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_permission.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import '../../features/sessions/class_left_alone_kit.dart';
import '../../helpers/pump_app.dart';

const _fewer = ClassChange(serviceId: 'yoga', placesBefore: 12, placesNow: 8);
const _more = ClassChange(serviceId: 'yoga', placesBefore: 12, placesNow: 14);

/// A timetable whose sessions cannot be read.
class _Unread implements SessionPlanReader {
  const _Unread();

  @override
  Future<List<PlannedSession>> sessions(String workspaceId, {required DateTime from, required DateTime to}) async =>
      throw const SocketException('no connection');
}

/// The class with [places] places, in a room of [kind].
ServiceItem _yoga({int places = 12, String kind = 'Studio'}) => ServiceItem(
  id: 'yoga',
  workspaceId: leftAloneWs,
  name: 'Yoga',
  priceCents: 1500,
  active: true,
  session: ServiceSessionFacts(offeredAs: ServiceOffer.klass, usualCapacity: places, roomKind: kind),
);

Finder _key(String key) => find.byKey(ValueKey(key));

/// The page of the services after the class of [studio] was saved as [after], with the sheet it opens, if any.
Future<void> _saved(
  WidgetTester tester,
  ClassStudio studio,
  ServiceItem after, {
  bool plans = true,
  Size size = const Size(360, 800),
  double textScale = 1,
  bool unread = false,
}) async {
  await pumpApp(
    tester,
    null,
    locale: const Locale('en'),
    size: size,
    textScale: textScale,
    router: GoRouter(routes: [
      GoRoute(
        path: '/',
        builder: (_, _) => Scaffold(
          body: Consumer(
            builder: (context, ref, _) => TextButton(
              onPressed: () => offerTimesLeftAlone(context, ref, workspaceId: leftAloneWs, before: _yoga(), after: after),
              child: const Text('saved'),
            ),
          ),
        ),
      ),
      GoRoute(path: Routes.calendar, builder: (_, state) => Scaffold(body: Text('planner ${state.uri.query}'))),
    ]),
    overrides: [
      businessCalendarProvider.overrideWithValue(studio.calendar),
      clockProvider.overrideWithValue(FixedClock(leftAloneNow)),
      myPermissionsProvider.overrideWithValue({if (plans) WorkspacePermission.manageServices}),
      sessionPlanReaderProvider.overrideWithValue(unread ? const _Unread() : studio.sessions),
      sessionTimetableRepositoryProvider.overrideWithValue(studio.timetable),
      sessionResourceRepositoryProvider.overrideWithValue(studio.resources),
      sessionChangeSetPortProvider.overrideWithValue(studio.drafts),
    ],
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('saved'));
  await tester.pumpAndSettle();
}

/// Presses the button that brings the times along.
Future<void> _press(WidgetTester tester) async {
  await tester.tap(_key('class-follow-act'));
  await tester.pumpAndSettle();
}

/// Chooses the hall as the new room.
Future<void> _hall(WidgetTester tester) async {
  await tester.ensureVisible(_key('class-follow-room'));
  await tester.tap(_key('class-follow-room'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Hall, 30 places').last);
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(tzdata.initializeTimeZones);

  for (final (size, scale) in [(const Size(360, 800), 1.0), (const Size(360, 800), 2.0), (const Size(1440, 900), 1.0)]) {
    testWidgets('fewer places at ${size.width} px, text $scale: the number, who stays, and the others follow', (tester) async {
      final studio = ClassStudio();
      await _saved(tester, studio, _yoga(places: 8), size: size, textScale: scale);
      expect(find.text('Planned times of Yoga'), findsOneWidget);
      expect(find.text('4 planned times still to come keep what they were planned with.'), findsOneWidget);
      expect(find.text('Places: 12 before, 8 now.'), findsOneWidget);
      expect(find.textContaining('1 of them stays as it is'), findsOneWidget);
      expect(tester.widget<Text>(_key('class-follow-staying-0')).data, allOf(contains('Sep 10'), endsWith('11 places taken')));
      expect(find.text('Day, time and room stay the same, so nobody is told.'), findsOneWidget);
      expect(await studio.places(), [12, 12, 12, 12], reason: 'the sheet alone changes nothing');
      expect(find.text('Change 3 times').hitTestable(), findsOneWidget);

      await _press(tester);
      expect(find.text('3 planned times follow the change.'), findsOneWidget);
      expect(_key('class-follow-act'), findsNothing);
      expect((await studio.commands.read(leftAloneWs, _fewer, studio.calendar)).left.times, hasLength(1));
      expect(tester.takeException(), isNull);
    });
  }

  for (final (size, scale) in [(const Size(360, 800), 2.0), (const Size(1440, 900), 1.0)]) {
    testWidgets('another kind of room at ${size.width} px, text $scale: people move along and are told', (tester) async {
      final studio = ClassStudio(moreHalls: true);
      await _saved(tester, studio, _yoga(kind: 'Hall'), size: size, textScale: scale);
      expect(find.text('Kind of room now: Hall.'), findsOneWidget);
      expect(find.text('The people booked move into the new room and are told.'), findsOneWidget);

      await _press(tester);
      expect(find.text('Choose the room these times go to.'), findsOneWidget);
      expect(studio.drafts.publications, 0);

      await _hall(tester);
      await _press(tester);
      expect(find.text('4 planned times follow the change.'), findsOneWidget);
      expect((await studio.timetable.entries(leftAloneWs)).single.roomId, 'hall');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('one room of the kind is chosen already', (tester) async {
    final studio = ClassStudio();
    await _saved(tester, studio, _yoga(kind: 'Hall'));
    await _press(tester);
    expect((await studio.timetable.entries(leftAloneWs)).single.roomId, 'hall');
  });

  testWidgets('no room of the kind: that is said, and there is nothing to press', (tester) async {
    await _saved(tester, ClassStudio(), _yoga(kind: 'Pool'));
    expect(find.text('There is no room of this kind yet. Until there is one, the times keep their room.'), findsOneWidget);
    expect(_key('class-follow-act'), findsNothing);
  });

  testWidgets('without the right to plan classes: the number, and no offer', (tester) async {
    await _saved(tester, ClassStudio(), _yoga(places: 8), plans: false);
    expect(_key('class-follow-count'), findsOneWidget);
    expect(_key('class-follow-staying-0'), findsNothing);
    expect(_key('class-follow-act'), findsNothing);
  });

  testWidgets('nothing left alone: no sheet', (tester) async {
    final studio = ClassStudio();
    await _saved(tester, studio, _yoga());
    expect(_key('class-follow-count'), findsNothing);
    // and none once the times have followed
    await studio.commands.follow(leftAloneWs, _more, studio.calendar);
    await _saved(tester, studio, _yoga(places: 14));
    expect(_key('class-follow-count'), findsNothing);
  });

  testWidgets('refused: the reason in words, nothing changed, and the press after it goes through', (tester) async {
    final studio = ClassStudio()..refusesOnce();
    await _saved(tester, studio, _yoga(places: 8));
    await _press(tester);
    expect(find.textContaining('No planned time was changed.'), findsOneWidget);
    expect(find.text('Open the classes calendar'), findsNothing);
    expect(await studio.places(), [12, 12, 12, 12]);
    expect(await studio.drafts.draft(leftAloneWs), isNull);

    await _press(tester);
    expect(find.text('3 planned times follow the change.'), findsOneWidget);
  });

  testWidgets('refused, and the changes wait in the planner: that is said, with the way there', (tester) async {
    final studio = ClassStudio()..refusesOnce();
    studio.drafts.keepsDrafts = true;
    await _saved(tester, studio, _yoga(places: 8));
    await _press(tester);
    expect(find.textContaining('The changes wait as a draft in the classes calendar.'), findsOneWidget);
    expect(await studio.places(), [12, 12, 12, 12]);

    await tester.tap(find.text('Open the classes calendar'));
    await tester.pumpAndSettle();
    expect(find.text('planner board=sessions'), findsOneWidget);
    expect(_key('class-follow-count'), findsNothing);
  });

  testWidgets('an answer lost on the way: the same button asks again, and nothing is changed twice', (tester) async {
    final studio = ClassStudio()..drafts.losesAnswer = true;
    await _saved(tester, studio, _yoga(places: 8));
    await _press(tester);
    expect(find.text('No answer came back. Press again: nothing is changed twice.'), findsOneWidget);
    final revision = (await studio.timetable.entries(leftAloneWs)).single.revision;

    await _press(tester);
    expect(find.text('3 planned times follow the change.'), findsOneWidget);
    expect((await studio.timetable.entries(leftAloneWs)).single.revision, revision);
  });

  testWidgets('pressed twice at once: published once', (tester) async {
    final studio = ClassStudio();
    await _saved(tester, studio, _yoga(places: 8));
    await tester.tap(_key('class-follow-act'));
    await tester.tap(_key('class-follow-act'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(studio.drafts.publications, 1);
  });

  testWidgets('the planned times cannot be read: that is said to who plans them', (tester) async {
    await _saved(tester, ClassStudio(), _yoga(places: 8), unread: true);
    expect(find.textContaining('could not be read'), findsOneWidget);
    expect(_key('class-follow-act'), findsNothing);
  });
}

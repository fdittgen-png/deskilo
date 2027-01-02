// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes of a business on its calendar: a class carried elsewhere asks whether for this date or every week from it, and
// goes into the draft; the hand, the form and the keys make the same change; every step can be taken back; only Publish
// tells the members, and says what became of who booked. Rooms held and booked stand beside the classes and are in the way.
import 'dart:async';
import 'dart:convert' show utf8;
import 'dart:ui' show Tristate;

import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/time/workspace_calendar.dart' show workspaceLocationOf;
import 'package:deskilo/core/ui/app_snack.dart';
import 'package:deskilo/core/ui/async_read_body.dart' show ReadFailureBanner;
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/domain/room_booked_span.dart';
import 'package:deskilo/features/sessions/domain/session_change_set.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart' show RoomPlace;
import 'package:deskilo/features/sessions/domain/session_room_reservations.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:schedule_board/schedule_board.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/board_finders.dart';
import '../../helpers/demo_money.dart';
import '../../helpers/screens/business_calendar.dart';
import '../../helpers/screens/desk_calendar.dart' show routerOf;

const _ws = 'ws-1';

/// The week of Monday 18 May 2026; "now" is Wednesday 13 May. Yoga on Tuesday at 10:00, Pilates at 12:00.
const _week = '?board=sessions&view=week&day=2026-05-18';
const _yoga19 = 'yoga@2026-05-19', _pilates19 = 'pilates@2026-05-19';

Finder _key(String key) => find.byKey(ValueKey(key));

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await press(tester, target);
}

typedef _Studio = ({InMemorySessionTimetable timetable, InMemorySessionChangeSets drafts, String yoga, String pilates});

Future<List<PlanChange>> _draft(_Studio studio) async => (await studio.drafts.draft(_ws))?.changes ?? const [];

TimetableEntry _entry(
  String id,
  String service, {
  int weekday = DateTime.tuesday,
  int start = 600,
  String teacher = 'ana',
  String? room = 'studio',
  int minutes = 60,
}) => TimetableEntry(
  id: id,
  serviceId: service,
  practitionerId: teacher,
  roomId: room,
  weekday: weekday,
  startMinute: start,
  durationMinutes: minutes,
  capacity: 12,
  validFrom: DateTime(2026, 5, 5),
);

/// The rooms held in the hall, which cannot be read while [fails].
class _Holds implements SessionRoomReservationPort {
  _Holds(this.holdsRead, {this.fails = false});

  final List<RoomHold> holdsRead;
  bool fails;

  @override
  Future<List<RoomHold>> holds(String workspaceId, {required DateTime from, required DateTime to}) async =>
      fails ? throw TimeoutException('no answer') : holdsRead;

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError('${invocation.memberName}');
}

/// The calendar of a studio with two rooms and a cabin, where one person gives a class. Ana gives both, Ben only Yoga, Cleo
/// only Pilates.
Future<_Studio> _pump(
  WidgetTester tester, {
  String query = _week,
  Size size = const Size(1280, 1100),
  Map<String, Set<DateTime>> booked = const {},
  _Holds? holds,
  List<RoomBookedSpan> taken = const [],
  String? pilatesRoom = 'studio',
  RoomPlace? studioPlace,
  void Function(String text)? saved,
  bool leadersKnown = true,
}) async {
  final money = DemoMoney(), paris = workspaceLocationOf('Europe/Paris');
  Future<String> offered(String name, int minutes) async {
    final made = await money.commercialTerms.createService(
      _ws,
      name: name,
      priceCents: 1500,
      details: ServiceDetails(durationMinutes: minutes),
    );
    await money.commercialTerms.updateService(
      made,
      const ServiceChange(session: ServiceSessionFacts(offeredAs: ServiceOffer.klass, usualCapacity: 12)),
    );
    return made.id;
  }

  final yoga = await offered('Yoga', 60), pilates = await offered('Pilates', 45);
  final timetable = InMemorySessionTimetable(
    today: () => DateTime(2026, 5, 13),
    location: () => paris,
    entries: {
      _ws: [_entry('yoga', yoga), _entry('pilates', pilates, start: 720, minutes: 45, room: pilatesRoom)],
    },
    booked: booked,
  )..maxLeaders = (_) => 1;
  final drafts = InMemorySessionChangeSets(timetable);
  await pumpBusinessCalendar(
    tester,
    size: size,
    query: query,
    flags: const {'sessions': true},
    money: money,
    sessionTimetable: timetable,
    sessionResources: InMemorySessionResources(
      offered: (_, _) async => true,
      rooms: {
        _ws: [
          SessionRoom(id: 'studio', name: 'Studio', capacity: 14, place: studioPlace),
          const SessionRoom(id: 'hall', name: 'Hall', capacity: 40),
          const SessionRoom(id: 'cabin', name: 'Cabin'),
        ],
      },
      practitioners: {
        _ws: [
          SessionPractitioner(id: 'ana', displayName: 'Ana', serviceIds: {yoga, pilates}),
          SessionPractitioner(id: 'ben', displayName: 'Ben', serviceIds: {yoga}),
          SessionPractitioner(id: 'cleo', displayName: 'Cleo', serviceIds: {pilates}),
        ],
      },
    ),
    sessionRoomReservations: holds,
    overrides: [
      sessionPlanReaderProvider.overrideWithValue(
        TimetableSessionPlan(
          timetable: timetable,
          location: () => paris,
          dateChanges: timetable.dateChangesOf,
          bookedDates: (id) => {...?timetable.booked[id]},
          serviceName: (_, id) async => id == yoga ? 'Yoga' : 'Pilates',
        ),
      ),
      sessionChangeSetPortProvider.overrideWithValue(drafts),
      roomBookedSpansProvider.overrideWith((ref, _) async => taken),
      // a server of before knows the teacher of a class, and nothing of the others or of one date's places
      if (!leadersKnown) sessionEntryLeadersProvider.overrideWith((ref, _) async => null),
      if (saved != null) ...[
        typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
          saved(utf8.decode(bytes));
          return SavedFile(fileName);
        }),
        fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
      ],
    ],
  );
  return (timetable: timetable, drafts: drafts, yoga: yoga, pilates: pilates);
}

/// From one room or teacher to another, and from one hour to the next, however the board lies.
Offset _between(WidgetTester tester, String from, String to) =>
    tester.getCenter(find.text(to).first) - tester.getCenter(find.text(from).first);

/// From one day of the week to the next, and from one hour to the next.
double _day(WidgetTester tester) => tester.getCenter(find.text('20')).dx - tester.getCenter(find.text('19')).dx;
double _hour(WidgetTester tester) =>
    tester.getCenter(find.text('11:00').first).dy - tester.getCenter(find.text('10:00').first).dy;

/// Where each class of the week stands, the earliest first: its day, hour and state.
List<String> _drawn(WidgetTester tester) => [
  for (final item in [
    ...tester.widget<ScheduleBoard<Object?>>(find.byWidgetPredicate((w) => w is ScheduleBoard)).items,
  ]..sort((a, b) => a.start.compareTo(b.start)))
    if (item.title == 'Yoga' || item.title == 'Pilates')
      '${item.title} ${tz.TZDateTime.from(item.start, tz.getLocation('Europe/Paris')).toString().substring(8, 16)}'
          '${item.status == ItemStatus.confirmed ? '' : ' ${item.status.name}'}',
];

Future<void> _press(WidgetTester tester, LogicalKeyboardKey key, {bool control = false}) async {
  if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.control);
  await tester.sendKeyEvent(key);
  if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.control);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a class carried to another day asks how far, waits in the draft, and moves once published', (
    tester,
  ) async {
    final studio = await _pump(tester);
    expect(_drawn(tester), ['Yoga 19 10:00', 'Pilates 19 12:00']);
    await carry(tester, boardItem(_yoga19), Offset(_day(tester), _hour(tester)));
    expect(find.text('Only Tue, May 19'), findsOneWidget);
    await _tap(tester, _key('class-once'));

    final change = (await _draft(studio)).single as DatePlanned;
    expect(change.recurrenceDate, DateTime(2026, 5, 19));
    final DateMoved(:date, :startMinute) = change.change! as DateMoved;
    expect((date, startMinute), (DateTime(2026, 5, 20), 660));
    expect(_drawn(tester), ['Pilates 19 12:00', 'Yoga 20 11:00 waiting']);
    expect(studio.timetable.dateChangesOf('yoga'), isEmpty, reason: 'members see nothing of a draft');
    expect(_key('planner-draft-count'), findsOneWidget);

    await _tap(tester, _key('planner-publish'));
    expect(await studio.drafts.draft(_ws), isNull);
    expect(studio.timetable.dateChangesOf('yoga').keys, [DateTime(2026, 5, 19)]);
    expect(_drawn(tester), ['Pilates 19 12:00', 'Yoga 20 11:00']);
    expect(_key('planner-published-count'), findsOneWidget);
    expect(find.text('Undo'), findsNothing, reason: 'members were told: from here it is a new change');
  });

  testWidgets('every week from a date: the ones before stay, the later ones follow', (tester) async {
    final studio = await _pump(tester), hour = _hour(tester);
    await _tap(tester, find.byTooltip('Next'));
    await carry(tester, boardItem('yoga@2026-05-26'), Offset(0, hour));
    await _tap(tester, _key('class-weekly'));
    final change = (await _draft(studio)).single as EntryPlanned;
    expect((change.from, change.entry.startMinute), (DateTime(2026, 5, 26), 660));
    await _tap(tester, _key('planner-publish'));
    expect(_drawn(tester), ['Yoga 26 11:00', 'Pilates 26 12:00']);
    await _tap(tester, find.byTooltip('Next'));
    expect(_drawn(tester), ['Yoga 02 11:00', 'Pilates 02 12:00']);
    await _tap(tester, find.byTooltip('Previous'));
    await _tap(tester, find.byTooltip('Previous'));
    expect(_drawn(tester), ['Yoga 19 10:00', 'Pilates 19 12:00']);
  });

  testWidgets('a question that is closed changes nothing', (tester) async {
    final studio = await _pump(tester);
    await carry(tester, boardItem(_yoga19), Offset(_day(tester), 0));
    await _tap(tester, _key('class-how-far-cancel'));
    expect(await _draft(studio), isEmpty);
    expect(_drawn(tester), ['Yoga 19 10:00', 'Pilates 19 12:00']);
  });

  testWidgets('each step is taken back and made again by the keys', (tester) async {
    final studio = await _pump(tester);
    await carry(tester, boardItem(_yoga19), Offset(_day(tester), 0));
    await _tap(tester, _key('class-once'));
    await carry(tester, boardItem(_pilates19), Offset(0, _hour(tester)));
    await _tap(tester, _key('class-once'));
    expect(await _draft(studio), hasLength(2));
    await _press(tester, LogicalKeyboardKey.keyZ, control: true);
    expect(_drawn(tester), ['Pilates 19 12:00', 'Yoga 20 10:00 waiting']);
    await _press(tester, LogicalKeyboardKey.keyZ, control: true);
    expect(await _draft(studio), isEmpty);
    await _press(tester, LogicalKeyboardKey.keyY, control: true);
    expect(_drawn(tester), ['Pilates 19 12:00', 'Yoga 20 10:00 waiting']);
  });

  testWidgets('a step is not taken back over what somebody else planned meanwhile', (tester) async {
    final studio = await _pump(tester);
    await carry(tester, boardItem(_yoga19), Offset(_day(tester), 0));
    await _tap(tester, _key('class-once'));
    final held = (await studio.drafts.draft(_ws))!;
    await studio.drafts.save(
      _ws,
      [
        ...held.changes,
        DatePlanned(
          entryId: 'pilates',
          expectedRevision: 1,
          recurrenceDate: DateTime(2026, 5, 19),
          change: const DateCancelled(),
        ),
      ],
      id: held.id,
      revision: held.revision,
    );
    await press(tester, find.text('Undo'));
    expect(find.textContaining('changed'), findsWidgets);
    expect((await studio.drafts.draft(_ws))!.changes, hasLength(2));
  });

  testWidgets('the form of a date makes the change a hand makes, and Undo takes it back', (tester) async {
    final studio = await _pump(tester);
    await carry(tester, boardItem(_yoga19), Offset(_day(tester), 0));
    await _tap(tester, _key('class-once'));
    final byHand = (await _draft(studio)).single.toItem();
    await _press(tester, LogicalKeyboardKey.keyZ, control: true);

    await press(tester, boardItem(_yoga19));
    await tester.enterText(
      find.descendant(of: _key('planner-session-day'), matching: find.byType(EditableText)),
      '5/20/2026',
    );
    await tester.pumpAndSettle();
    await _tap(tester, _key('planner-session-add'));
    expect((await _draft(studio)).single.toItem(), byHand);
    await _press(tester, LogicalKeyboardKey.keyZ, control: true);
    expect(await _draft(studio), isEmpty);
  });

  testWidgets('who stands in is offered only when they give the class', (tester) async {
    final studio = await _pump(tester);
    await press(tester, boardItem(_yoga19));
    expect(_key('planner-session-practitioner-ben'), findsOneWidget);
    expect(_key('planner-session-practitioner-cleo'), findsNothing);
    await _tap(tester, _key('planner-session-practitioner-ben'));
    await _tap(tester, _key('planner-session-room-hall'));
    await _tap(tester, _key('planner-session-add'));
    final DateRestaffed(:practitionerId, :roomId) =
        ((await _draft(studio)).single as DatePlanned).change! as DateRestaffed;
    expect((practitionerId, roomId), ('ben', 'hall'));
  });

  testWidgets('from a server that knows no leaders the form offers the teacher alone, and no places', (tester) async {
    final studio = await _pump(tester, leadersKnown: false);
    await press(tester, boardItem(_yoga19));
    expect(_key('planner-session-places'), findsNothing);
    await _tap(tester, _key('planner-session-practitioner-ben'));
    await _tap(tester, _key('planner-session-add'));
    final change = ((await _draft(studio)).single as DatePlanned).change!;
    expect(change.toPayload(), {'kind': 'restaffed', 'practitioner_id': 'ben', 'room_id': null});
  });

  testWidgets('another hour is chosen on the clock', (tester) async {
    final studio = await _pump(tester);
    await press(tester, boardItem(_yoga19));
    await _tap(tester, _key('planner-session-starts'));
    Navigator.of(tester.element(find.byType(TimePickerDialog))).pop(const TimeOfDay(hour: 18, minute: 30));
    await tester.pumpAndSettle();
    await _tap(tester, _key('planner-session-add'));
    final DateMoved(:startMinute) = ((await _draft(studio)).single as DatePlanned).change! as DateMoved;
    expect(startMinute, 18 * 60 + 30);
  });

  testWidgets('by teacher and by room a class goes to another row where it may', (tester) async {
    final studio = await _pump(tester, query: '?board=sessions&view=day&day=2026-05-19&mode=resources');
    await carry(tester, boardItem(_yoga19), _between(tester, 'Studio', 'Hall'));
    await _tap(tester, _key('class-once'));
    expect(((await _draft(studio)).single as DatePlanned).change, isA<DateRestaffed>());

    await press(tester, find.byTooltip('By practitioner'));
    await carry(tester, boardItem(_yoga19), _between(tester, 'Ana', 'Cleo'));
    expect(find.text('Cleo does not give Yoga'), findsOneWidget);
    await carry(tester, boardItem(_yoga19), _between(tester, 'Ana', 'Ben'));
    await _tap(tester, _key('class-once'));
    final DateRestaffed(:practitionerId, :roomId) =
        ((await _draft(studio)).single as DatePlanned).change! as DateRestaffed;
    expect((practitionerId, roomId), ('ben', 'hall'), reason: 'both changes of the date are one');
  });

  testWidgets('the form of a date calls it off, and the draft asks what becomes of who booked', (tester) async {
    final studio = await _pump(
      tester,
      booked: {
        'pilates': {DateTime(2026, 5, 19)},
      },
    );
    await tester.tap(boardItem(_yoga19), kind: PointerDeviceKind.mouse);
    await tester.pumpAndSettle();
    await _tap(tester, _key('planner-session-cancel'));
    await _tap(tester, _key('planner-session-add'));
    expect(_drawn(tester), ['Yoga 19 10:00 cancelled', 'Pilates 19 12:00']);

    await press(tester, boardItem(_pilates19));
    await _tap(tester, _key('planner-session-cancel'));
    expect(_key('planner-session-booked'), findsOneWidget, reason: 'what becomes of who booked');
    await _tap(tester, _key('planner-session-add'));
    expect((await _draft(studio)).last.booked, BookedAnswer.cancel);
    await _tap(tester, _key('planner-review'));
    expect(_key('planner-booked-1-keep'), findsOneWidget);
    expect(_key('planner-booked-1-move'), findsNothing, reason: 'nobody moves along with a class that is called off');

    await _tap(tester, _key('planner-review-publish'));
    expect(_key('planner-called-off-0'), findsOneWidget);
    await _tap(tester, _key('planner-kept-close'));
    expect(studio.timetable.booked['pilates'], isEmpty);
  });

  testWidgets('Delete calls the date off; when somebody booked it, only after a question', (tester) async {
    final studio = await _pump(
      tester,
      booked: {
        'pilates': {DateTime(2026, 5, 19)},
      },
    );
    for (var i = 0; i < 40 && FocusManager.instance.primaryFocus?.debugLabel != 'board'; i++) {
      await _press(tester, LogicalKeyboardKey.tab);
    }
    await _press(tester, LogicalKeyboardKey.delete);
    expect(_drawn(tester), ['Yoga 19 10:00 cancelled', 'Pilates 19 12:00'], reason: 'nobody booked it');

    bool onPilates() => tester.getSemantics(boardItem(_pilates19)).flagsCollection.isFocused == Tristate.isTrue;
    for (var i = 0; i < 6 && !onPilates(); i++) {
      await _press(tester, LogicalKeyboardKey.arrowDown);
    }
    await _press(tester, LogicalKeyboardKey.delete);
    await _tap(tester, _key('class-cancel-back'));
    expect(await _draft(studio), hasLength(1));
    expect(onPilates(), isTrue, reason: 'the keyboard is back where it was');
    await _press(tester, LogicalKeyboardKey.delete);
    await _tap(tester, _key('class-cancel-go'));
    expect((await _draft(studio)).last.booked, BookedAnswer.cancel);
  });

  testWidgets('the review names each change, takes one out, and asks about a booked class', (tester) async {
    final studio = await _pump(
      tester,
      booked: {
        'pilates': {DateTime(2026, 5, 19)},
      },
    );
    await carry(tester, boardItem(_yoga19), Offset(_day(tester), 0));
    await _tap(tester, _key('class-once'));
    await carry(tester, boardItem(_pilates19), Offset(0, _hour(tester)));
    await _tap(tester, _key('class-once'));
    expect((await _draft(studio)).last.booked, BookedAnswer.move, reason: 'they move with the class');

    await _tap(tester, _key('planner-review'));
    expect(_key('planner-change-1'), findsOneWidget);
    expect(_key('planner-booked-0'), findsNothing);
    await _tap(tester, _key('planner-booked-1-keep'));
    expect((await _draft(studio)).last.booked, BookedAnswer.keep);
    await _tap(tester, _key('planner-change-remove-0'));
    expect((await _draft(studio)).single.entryId, 'pilates');
    await _tap(tester, _key('planner-review-publish'));
    expect(_key('planner-kept-0'), findsOneWidget, reason: 'the class they booked stays as it was');
    expect(find.textContaining('12:00'), findsWidgets);
  });

  testWidgets('the calendar file holds the classes as members know them, and none that is only planned', (
    tester,
  ) async {
    var file = '';
    final studio = await _pump(tester, saved: (text) => file = text);
    await carry(tester, boardItem(_yoga19), Offset(_day(tester), 0));
    await _tap(tester, _key('class-once'));
    await pressBoardTool(tester, 'new');
    await _tap(tester, _key('session-timetable-service-${studio.pilates}'));
    await _tap(tester, _key('session-timetable-practitioner-cleo'));
    await _tap(tester, _key('session-timetable-room-hall'));
    await _tap(tester, _key('planner-entry-add'));
    expect(await _draft(studio), hasLength(2));
    await pressBoardTool(tester, 'calendar-file');
    final events = file.split('BEGIN:VEVENT').skip(1);
    expect(events, hasLength(2), reason: 'the new class is not published');
    expect(events.singleWhere((event) => event.contains('SUMMARY:Yoga')), contains('DTSTART:20260519T080000Z'));
  });

  testWidgets('a draft thrown away can be fetched back', (tester) async {
    final studio = await _pump(tester);
    await carry(tester, boardItem(_yoga19), Offset(_day(tester), 0));
    await _tap(tester, _key('class-once'));
    await _tap(tester, _key('planner-review'));
    await _tap(tester, _key('planner-discard'));
    expect(await _draft(studio), isEmpty);
    expect(_drawn(tester), ['Yoga 19 10:00', 'Pilates 19 12:00']);
    await press(tester, find.widgetWithText(UndoAction, 'Undo'));
    expect(_drawn(tester), ['Pilates 19 12:00', 'Yoga 20 10:00 waiting']);
  });

  testWidgets('a change planned on a class changed since is refused by name, and taken out', (tester) async {
    final studio = await _pump(tester);
    await carry(tester, boardItem(_yoga19), Offset(_day(tester), 0));
    await _tap(tester, _key('class-once'));
    final entry = (await studio.timetable.entries(_ws)).firstWhere((entry) => entry.id == 'yoga');
    await studio.timetable.saveEntry(_ws, entry.draft, id: entry.id, expectedRevision: entry.revision);
    await _tap(tester, _key('planner-publish'));
    expect(_key('planner-conflict'), findsOneWidget);
    expect(find.textContaining('Change 1:'), findsOneWidget);
    await _tap(tester, _key('planner-conflict-remove'));
    expect(await _draft(studio), isEmpty);
    expect(studio.timetable.dateChangesOf('yoga'), isEmpty);
  });

  testWidgets('hours drawn on a free day open the form of a class then; it waits in the draft', (tester) async {
    final studio = await _pump(tester);
    final from = Offset(tester.getCenter(find.text('22')).dx, tester.getCenter(find.text('10:00').first).dy);
    final hand = await tester.startGesture(from, kind: PointerDeviceKind.mouse);
    for (var i = 0; i < 6; i++) {
      await hand.moveBy(Offset(0, _hour(tester) / 4));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await hand.up();
    await tester.pumpAndSettle();
    await _tap(tester, _key('session-timetable-service-${studio.pilates}'));
    await _tap(tester, _key('session-timetable-practitioner-cleo'));
    await _tap(tester, _key('session-timetable-room-hall'));
    await _tap(tester, _key('planner-entry-add'));
    final EntryPlanned(:entry, :entryId) = (await _draft(studio)).single as EntryPlanned;
    expect((entryId, entry.weekday, entry.practitionerId, entry.roomId), (null, 5, 'cleo', 'hall'));
    expect(entry.startMinute, closeTo(600, 15));
    expect(entry.durationMinutes, closeTo(90, 15));
    await _press(tester, LogicalKeyboardKey.keyZ, control: true);
    expect(await _draft(studio), isEmpty, reason: 'a new class is taken back like every step');
  });

  testWidgets('the form of a date leads to who booked its room as a place that day', (tester) async {
    await _pump(tester, studioPlace: (kind: 'office', id: 'o9'));
    final router = routerOf(tester);
    await press(tester, boardItem(_yoga19));
    await _tap(tester, _key('planner-session-reservations'));
    expect('${router.routerDelegate.currentConfiguration.uri}', '/reserve?day=2026-05-19&resource=o9');
    expect(_key('planner-session-add'), findsNothing, reason: 'the form is closed');
  });

  testWidgets('a room held or booked stands beside the classes and is in the way', (tester) async {
    DateTime at(int hour) => tz.TZDateTime(tz.getLocation('Europe/Paris'), 2026, 5, 19, hour);
    final studio = await _pump(
      tester,
      query: '?board=sessions&view=day&day=2026-05-19&mode=resources',
      holds: _Holds([
        RoomHold(
          roomId: 'hall',
          room: 'Hall',
          heldFrom: at(9),
          heldUntil: at(12),
          details: RoomHoldDetails(
            reservationId: 'r1',
            state: RoomReservationState.reserved,
            purpose: RoomPurpose.ownWork,
            startsAt: at(9),
            endsAt: at(12),
            practitionerId: 'ben',
            practitioner: 'Ben',
          ),
        ),
      ]),
      taken: [RoomBookedSpan(roomId: 'studio', startsAt: at(15), endsAt: at(16))],
    );
    expect(boardEntryWords(tester, 'Room booked'), startsWith('Room booked, '));
    await carry(tester, boardItem(_yoga19), _between(tester, 'Studio', 'Hall'));
    expect(find.textContaining('Taken: '), findsOneWidget);
    await carry(tester, boardItem(_yoga19), _between(tester, '10:00', '11:00') * 5);
    expect(find.text('Taken: Room booked'), findsOneWidget);
    expect(await _draft(studio), isEmpty);
    await press(tester, find.byTooltip('By practitioner'));
    expect(boardEntry('Room booked'), findsNothing, reason: 'no teacher has it');
    expect(boardEntry('Hall'), findsOneWidget, reason: 'held for Ben, in his row');
  });

  testWidgets('rooms held that cannot be read are said above the board, with a way to try again', (tester) async {
    final holds = _Holds(const [], fails: true);
    await _pump(tester, holds: holds);
    expect(find.byType(ReadFailureBanner), findsOneWidget);
    expect(boardItem(_yoga19), findsOneWidget, reason: 'the week stands below it');
    holds.fails = false;
    await press(tester, find.descendant(of: find.byType(ReadFailureBanner), matching: find.byType(TextButton)));
    expect(find.byType(ReadFailureBanner), findsNothing);
  });

  testWidgets('a class without a room has a row of its own by room, and no single date goes there', (tester) async {
    final studio = await _pump(
      tester,
      query: '?board=sessions&view=day&day=2026-05-19&mode=resources',
      pilatesRoom: null,
    );
    await carry(tester, boardItem(_yoga19), _between(tester, 'Studio', 'No room yet'));
    expect(find.text('Choose a room.'), findsOneWidget);
    expect(await _draft(studio), isEmpty);
  });

  testWidgets('a filter leaves one class and says so in a chip that takes it away', (tester) async {
    await _pump(tester);
    await pressBoardTool(tester, 'filters');
    await _tap(tester, _key('board-choice-class'));
    await press(tester, find.text('Pilates').last);
    await _tap(tester, _key('board-filters-close'));
    expect(_drawn(tester), ['Pilates 19 12:00']);
    expect(_key('board-filter-class'), findsOneWidget);
    await press(tester, find.descendant(of: _key('board-filter-class'), matching: find.byIcon(Icons.clear)));
    expect(_drawn(tester), ['Yoga 19 10:00', 'Pilates 19 12:00']);
  });

  testWidgets('a short way asks for a reason: back changes nothing, a reason goes on and stays with the change', (
    tester,
  ) async {
    final studio = await _pump(tester);
    await carry(tester, boardItem(_yoga19), Offset(_day(tester), 0));
    await _tap(tester, _key('class-once'));
    final asked = <DatePlanned>[];
    studio.drafts.shortWay = (change) {
      asked.add(change);
      return true;
    };
    await _tap(tester, _key('planner-publish'));
    expect(_key('planner-travel-short'), findsOneWidget);
    expect(_key('planner-conflict'), findsNothing);
    await _tap(tester, _key('planner-travel-back'));
    expect(await _draft(studio), hasLength(1), reason: 'the draft waits as it was');

    await _tap(tester, _key('planner-publish'));
    await tester.enterText(_key('planner-travel-reason'), 'She comes by bicycle');
    await tester.pumpAndSettle();
    await _tap(tester, _key('planner-travel-go-on'));
    expect(await _draft(studio), isEmpty, reason: 'published');
    expect(asked, hasLength(2), reason: 'with its reason the change is asked nothing');
    expect(_drawn(tester), ['Pilates 19 12:00', 'Yoga 20 10:00']);
  });

  testWidgets('N opens the form of a new class, also on a phone', (tester) async {
    await _pump(tester, size: const Size(390, 844), query: '?board=sessions&view=day&day=2026-05-19');
    expect(boardItem(_yoga19), findsOneWidget);
    await pressBoardTool(tester, 'new');
    expect(_key('planner-entry-add'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a phone a class of the month is opened, called off and published', (tester) async {
    final studio = await _pump(tester, size: const Size(390, 844), query: '?board=sessions&view=month&day=2026-05-19');
    await _tap(tester, boardEntry('Yoga').first);
    await _tap(tester, _key('planner-session-cancel'));
    await _tap(tester, _key('planner-session-add'));
    await _tap(tester, _key('planner-publish'));
    expect(studio.timetable.dateChangesOf('yoga').values.single, isA<DateCancelled>());
    expect(tester.takeException(), isNull);
  });

  for (final (language, width) in const [('de', 390.0), ('fr', 1280.0), ('es', 768.0)]) {
    testWidgets('in $language at ${width.toInt()} with large text nothing runs over', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await _pump(tester, size: Size(width, 1000), query: '$_week&mode=resources');
      expect(tester.takeException(), isNull);
    });
  }
}

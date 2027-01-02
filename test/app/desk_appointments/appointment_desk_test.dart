// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The appointments at the desk (1440 wide): one column per practitioner the caller may book with, an appointment opened
// beside the board, a practitioner's free time tapped opening "book for a client" in the panel on that practitioner and
// the first free time from the tap; a refused time offering the next free times; an answer lost sent again with the same
// request id and booked once; lunch, a day off and a closed day never free; nothing to book, and nothing booked yet. On
// a phone (390 wide) the page as it was.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/ui/board/app_board.dart';
import 'package:deskilo/features/sessions/data/in_memory_client_booking.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_resources.dart';
import 'package:deskilo/features/sessions/data/in_memory_session_roster.dart';
import 'package:deskilo/features/sessions/domain/appointments.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/domain/session_clients.dart';
import 'package:deskilo/features/sessions/domain/session_resources.dart';
import 'package:deskilo/features/sessions/providers/client_booking_providers.dart';
import 'package:deskilo/features/sessions/providers/session_booking_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/board_finders.dart';
import '../../helpers/class_book.dart';
import '../../helpers/mock_providers.dart';

const _camille = SessionClient(memberId: 'm-camille', name: 'Camille Roux');
const _desk = Size(1440, 900);

/// Tomorrow's appointment of Emil, at 10:00 UTC in Studio A.
final _tomorrow = kTestNow.toUtc().add(const Duration(days: 1));
final _appointment = BookableSession(
  id: 'appt-1',
  serviceName: 'Massage',
  startsAt: DateTime.utc(_tomorrow.year, _tomorrow.month, _tomorrow.day, 10),
  endsAt: DateTime.utc(_tomorrow.year, _tomorrow.month, _tomorrow.day, 11),
  capacity: 1,
  taken: 1,
  roomName: 'Studio A',
  practitionerId: 'p-emil',
  serviceId: 'svc-massage',
  appointment: true,
);

/// The clients port: Massage given by Emil and Dalia; each booking recorded with its request id. [refuseFirst] refuses
/// the first booking as taken, naming [_next]; [loseFirst] loses the first answer.
class _Clients implements SessionClientsPort {
  _Clients({this.services = _massage, this.refuseFirst = false, this.loseFirst = false});

  static const _massage = [
    AppointmentService(
      id: 'svc-massage',
      name: 'Massage',
      durationMinutes: 60,
      practitioners: [
        AppointmentPractitioner(id: 'p-emil', name: 'Emil Brandt'),
        AppointmentPractitioner(id: 'p-dalia', name: 'Dalia Rossi'),
      ],
    ),
  ];

  final List<AppointmentService> services;
  final bool refuseFirst;
  final bool loseFirst;
  final List<({String requestId, String practitionerId, DateTime startsAt})> asked = [];

  /// The appointments booked, once per request id (a request sent again answers the same one).
  final Map<String, DateTime> booked = {};

  @override
  Future<List<SessionClient>> find(String workspaceId, String query) async =>
      'camille roux'.contains(query.toLowerCase()) ? const [_camille] : const [];

  @override
  Future<List<AppointmentService>> options(String workspaceId) async => services;

  @override
  Future<ClientAppointmentAnswer> bookForClient(String workspaceId, {required String requestId, required String serviceId,
      required String practitionerId, required DateTime startsAt, required ClientChoice client}) async {
    asked.add((requestId: requestId, practitionerId: practitionerId, startsAt: startsAt));
    if (asked.length == 1 && refuseFirst) {
      throw PostgrestException(
        message: 'refused',
        code: DkCode.dko08,
        details: '{"reason": "taken", "next": [{"practitioner_id": "$practitionerId", '
            '"starts_at": "${_next(startsAt).toIso8601String()}", '
            '"ends_at": "${_next(startsAt).add(const Duration(hours: 1)).toIso8601String()}"}]}',
      );
    }
    booked.putIfAbsent(requestId, () => startsAt);
    if (asked.length == 1 && loseFirst) throw Exception('SocketException: connection reset');
    return ClientAppointmentAnswer(
      appointment: AppointmentAnswer(
        booking: SessionBookingAnswer(bookingId: 'b-$requestId', state: SessionBookingState.booked),
        sessionId: 's-$requestId',
        practitionerId: practitionerId,
        startsAt: startsAt,
        endsAt: startsAt.add(const Duration(hours: 1)),
      ),
      memberId: 'm-camille',
      client: client.display,
    );
  }
}

/// The next free time a refusal of [at] names: two hours later.
DateTime _next(DateTime at) => at.add(const Duration(hours: 2));

/// Every whole hour from 06:00 to 20:00 UTC of the day asked, with the practitioner asked.
class _Times implements AppointmentPort {
  @override
  Future<List<FreeTime>> freeTimes(String workspaceId, {required String serviceId, String? practitionerId,
      required DateTime day}) async => [
    for (var h = 6; h <= 20; h++)
      FreeTime(
        practitionerId: practitionerId ?? 'p-emil',
        startsAt: DateTime.utc(day.year, day.month, day.day, h),
        endsAt: DateTime.utc(day.year, day.month, day.day, h + 1),
      ),
  ];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The hours of the practitioners, not read as long as the server is [away].
class _HoursLost extends InMemorySessionResources {
  _HoursLost() : super(offered: (_, _) async => true, practitioners: {'ws-1': _always});

  bool away = true;

  @override
  Future<List<PractitionerTimes>> practitionerTimes(String workspaceId) {
    if (away) throw const PostgrestException(message: 'statement timeout', code: '57014');
    return super.practitionerTimes(workspaceId);
  }
}

/// Hours from [from] to [to] on each of [weekdays].
List<WeeklyHours> _on(Iterable<int> weekdays, int from, int to) => [
  for (final weekday in weekdays) (weekday: weekday, startMinute: from * 60, endMinute: to * 60),
];

/// Emil and Dalia at work at every hour of every day.
final _always = [
  for (final id in const ['p-emil', 'p-dalia'])
    SessionPractitioner(id: id, displayName: id, hours: _on(const [1, 2, 3, 4, 5, 6, 7], 0, 24)),
];

/// The page on [size], with the hours of [practitioners], in a business open on [openWeekdays].
Future<void> _pump(
  WidgetTester tester,
  _Clients clients, {
  Size size = _desk,
  bool appointments = true,
  List<SessionPractitioner>? practitioners,
  Set<int>? openWeekdays,
  InMemorySessionResources? resources,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final book = classBook(() => kTestNow);
  if (appointments) book.put(_appointment);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          sessionBooking: book,
          sessionResources:
              resources ??
              InMemorySessionResources(
                offered: (_, _) async => true,
                practitioners: {'ws-1': practitioners ?? _always},
              ),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy)),
        sessionClientsPortProvider.overrideWithValue(clients),
        // no classes: the page is the appointments' grid
        clientBookingPortProvider.overrideWithValue(
          InMemoryClientBooking(
            InMemorySessionRoster(sessions: const [], mine: const {}, now: () => kTestNow),
            appointments: clients.options,
          ),
        ),
        appointmentPortProvider.overrideWithValue(_Times()),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  if (openWeekdays != null) {
    final app = ProviderScope.containerOf(tester.element(find.byType(DeskiloApp)));
    await app.read(workspaceRepositoryProvider).setOpenWeekdays('ws-1', [...openWeekdays]);
    app.invalidate(workspaceContextProvider);
    await tester.pumpAndSettle();
  }
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push(Routes.sessionAppointmentForClient));
  await tester.pumpAndSettle();
}

Finder _key(String k) => find.byKey(ValueKey(k));

Finder _keyStarting(String prefix) =>
    find.byWidgetPredicate((w) => w.key is ValueKey<String> && (w.key! as ValueKey<String>).value.startsWith(prefix));

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

/// Tomorrow by practitioner, where Emil's appointment stands.
Future<void> _tomorrowsDay(WidgetTester tester) async {
  await tester.sendKeyEvent(LogicalKeyboardKey.keyD);
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Next'));
  await tester.pumpAndSettle();
}

/// Taps Emil's column just under its name: a free time early in the day.
Future<void> _tapEmilsFreeTime(WidgetTester tester) async {
  final header = tester.getCenter(find.text('Emil Brandt'));
  await tester.tapAt(header + const Offset(0, 40));
  await tester.pumpAndSettle();
}

/// Names Camille as the client in the panel.
Future<void> _pickCamille(WidgetTester tester) async {
  await tester.enterText(find.widgetWithText(TextField, 'Client\'s name'), 'cam');
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pumpAndSettle();
  await _tap(tester, _key('client-m-camille'));
}

bool _chosen(WidgetTester tester, String key) => tester.widget<ChoiceChip>(_key(key)).selected;

void main() {
  testWidgets('on a phone, booking for a client is the page it was: no board, no panel', (tester) async {
    await _pump(tester, _Clients(), size: const Size(390, 844));
    expect(find.widgetWithText(TextField, 'Client\'s name'), findsOneWidget);
    expect(_key('appointment-desk-board'), findsNothing);
    expect(_key('appointment-desk-panel'), findsNothing);
  });

  testWidgets('at the desk, a column per practitioner; an appointment opens beside the board', (tester) async {
    await _pump(tester, _Clients());
    expect(tester.takeException(), isNull);
    await _tomorrowsDay(tester);
    expect(find.text('Emil Brandt'), findsOneWidget);
    expect(find.text('Dalia Rossi'), findsOneWidget);
    expect(_key('appointment-desk-empty'), findsNothing);
    await _tap(tester, boardItem('appt-1'));
    expect(_key('appointment-desk-detail-appt-1'), findsOneWidget);
    expect(find.text('With Emil Brandt'), findsOneWidget);
    expect(find.text('Room: Studio A'), findsOneWidget);
    await _tap(tester, _key('appointment-desk-close'));
    expect(_key('appointment-desk-panel'), findsNothing);
  });

  testWidgets('a free time tapped books for a client in the panel, on that practitioner and the first time from it',
      (tester) async {
    final clients = _Clients();
    await _pump(tester, clients);
    await _tomorrowsDay(tester);
    await _tapEmilsFreeTime(tester);
    expect(_key('appointment-desk-panel'), findsOneWidget);
    expect(_chosen(tester, 'appointment-practitioner-p-emil'), isTrue);
    expect(_chosen(tester, 'appointment-practitioner-p-dalia'), isFalse);
    await _pickCamille(tester);
    expect(tester.widget<FilledButton>(_key('appointment-confirm')).onPressed, isNotNull,
        reason: 'the first free time from the tap is offered as picked');
    await _tap(tester, _key('appointment-confirm'));
    expect(clients.asked.single.practitionerId, 'p-emil');
    expect(clients.asked.single.startsAt.day, _tomorrow.day);
    expect(find.text('The appointment of Camille Roux is booked.'), findsOneWidget);
    expect(_key('appointment-desk-panel'), findsNothing, reason: 'booked: the panel closes, the board stays');
  });

  testWidgets('booked for another day than the one shown, the board goes to the day of the appointment', (tester) async {
    await _pump(tester, _Clients());
    await _tomorrowsDay(tester);
    await _tapEmilsFreeTime(tester);
    await _pickCamille(tester);
    await _tap(tester, _key('appointment-day-3'));
    await _tap(tester, _keyStarting('appointment-time-').first);
    await _tap(tester, _key('appointment-confirm'));
    expect(_key('appointment-desk-panel'), findsNothing);
    final board = tester.widget<AppBoard<BookableSession>>(_key('appointment-desk-board'));
    expect(board.controller.anchor, Day.fromDate(kTestNow) + 3);
  });

  testWidgets('a refused time offers the next free times; the one picked is booked', (tester) async {
    final clients = _Clients(refuseFirst: true);
    await _pump(tester, clients);
    await _tomorrowsDay(tester);
    await _tapEmilsFreeTime(tester);
    await _pickCamille(tester);
    await _tap(tester, _key('appointment-confirm'));
    expect(clients.booked, isEmpty);
    final next = _keyStarting('appointment-next-');
    expect(next, findsOneWidget);
    await _tap(tester, next);
    // the refusal's message stands over the panel's foot while it is shown: gone, as a person waits it out
    tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first).hideCurrentSnackBar();
    await tester.pumpAndSettle();
    await _tap(tester, _key('appointment-confirm'));
    expect(clients.asked, hasLength(2));
    expect(clients.booked.values.single, _next(clients.asked.first.startsAt));
  });

  testWidgets('an answer lost is sent again with the same request id: one appointment', (tester) async {
    final clients = _Clients(loseFirst: true);
    await _pump(tester, clients);
    await _tomorrowsDay(tester);
    await _tapEmilsFreeTime(tester);
    await _pickCamille(tester);
    await _tap(tester, _key('appointment-confirm'));
    expect(_key('appointment-desk-panel'), findsOneWidget, reason: 'no answer: nothing is said booked');
    await _tap(tester, _key('appointment-send-again'));
    expect(clients.asked, hasLength(2));
    expect(clients.asked.last.requestId, clients.asked.first.requestId);
    expect(clients.booked, hasLength(1));
    expect(find.text('The appointment of Camille Roux is booked.'), findsOneWidget);
  });

  testWidgets('lunch, a day off and a day the business is closed are never free, in the rows of people and of days', (
    tester,
  ) async {
    // Emil works Tuesday to Saturday with a lunch break and is off this Wednesday; Dalia works on Monday too, when the
    // business is closed, and on Wednesday until noon; the business is open Tuesday to Saturday.
    const tuesday = 2, wednesday = 3;
    final monday = Day.fromDate(kTestNow).startOfWeek(DateTime.monday) + 7;
    await _pump(
      tester,
      _Clients(),
      practitioners: [
        SessionPractitioner(
          id: 'p-emil',
          displayName: 'Emil Brandt',
          hours: [..._on(const [2, 3, 4, 5, 6], 9, 12), ..._on(const [2, 3, 4, 5, 6], 13, 18)],
          exceptions: [
            (day: DateTime((monday + 2).year, (monday + 2).month, (monday + 2).dayOfMonth), startMinute: 0, endMinute: 1440, available: false),
          ],
        ),
        SessionPractitioner(
          id: 'p-dalia',
          displayName: 'Dalia Rossi',
          hours: [..._on(const [DateTime.monday], 9, 17), ..._on(const [tuesday, wednesday], 9, 12)],
        ),
      ],
      openWeekdays: const {2, 3, 4, 5, 6},
    );
    final board = tester.widget<AppBoard<BookableSession>>(_key('appointment-desk-board'));
    final emil = board.resourceHours['p-emil']!, dalia = board.resourceHours['p-dalia']!;
    expect(emil.on(monday + 1), [(from: 540, to: 720), (from: 780, to: 1080)], reason: 'lunch is not free');
    expect(emil.isOpenOn(monday + 2), isFalse, reason: 'a day off is not free');
    expect(emil.isOpenOn(monday + 3), isTrue);
    expect(dalia.isOpenOn(monday), isFalse, reason: 'the business is closed, whatever her hours say');
    expect(dalia.isOpenOn(monday + 4), isFalse);
    // where the rows are days an hour is free when somebody works
    expect(board.hours!.isOpenOn(monday), isFalse);
    expect(board.hours!.on(monday + 1), [(from: 540, to: 720), (from: 780, to: 1080)]);
    expect(board.hours!.on(monday + 2), [(from: 540, to: 720)], reason: 'only Dalia works, until noon');
  });

  testWidgets('hours that could not be read are said, and read again', (tester) async {
    final resources = _HoursLost();
    await _pump(tester, _Clients(), resources: resources);
    expect(_key('appointment-desk-board'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    resources.away = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Try again'), findsNothing);
  });

  testWidgets('nothing booked in the period says how to book one', (tester) async {
    await _pump(tester, _Clients(), appointments: false);
    expect(_key('appointment-desk-empty'), findsOneWidget);
    await pressBoardTool(tester, 'new');
    expect(find.widgetWithText(TextField, 'Client\'s name'), findsOneWidget);
  });

  testWidgets('no service to book for a client says so', (tester) async {
    await _pump(tester, _Clients(services: const []));
    expect(_key('appointment-no-services'), findsOneWidget);
    expect(_key('appointment-desk-board'), findsNothing);
  });
}

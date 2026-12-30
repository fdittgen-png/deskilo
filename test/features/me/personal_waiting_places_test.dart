// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3634 PR 3b -- a waiting place is its own row under Next up, never a commitment: it names its class, business and
// day; giving it up asks first, naming all three, and goes to the place's own host; an offered place can be taken for
// the person's membership there; the rows stay readable at 320 and 390 wide. #4951 -- each act names its class to a
// screen reader (two places of one class told apart by their day), keyed by its host and booking.
import 'package:deskilo/core/data/host_composition.dart';
import 'package:deskilo/core/data/host_read.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/me/application/personal_commitments.dart';
import 'package:deskilo/features/me/domain/personal_commitment.dart';
import 'package:deskilo/features/me/presentation/personal_waiting_places.dart';
import 'package:deskilo/features/sessions/domain/my_sessions.dart';
import 'package:deskilo/features/sessions/domain/session_booking.dart';
import 'package:deskilo/features/sessions/providers/my_sessions_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.utc(2026, 12, 10, 9);
const _studio = PersonalSource(installationId: 'inst-studio', workspaceIds: ['ws-studio'], labels: ['Studio Brighton']);
const _format = AppFormat(locale: 'en', currencyCode: 'GBP');

MySessionItem _row(String id, SessionBookingState state, {int? position, DateTime? offeredUntil, int inHours = 30}) =>
    MySessionItem(
      id: id,
      workspaceId: 'ws-studio',
      workspaceName: 'Studio Brighton',
      sessionId: 'session-$id',
      serviceId: 'service-yoga',
      serviceName: 'Yoga Flow',
      practitionerName: 'Dalia Okafor',
      roomName: 'Studio A',
      startsAt: _now.add(Duration(hours: inHours)),
      endsAt: _now.add(Duration(hours: inHours + 1)),
      state: state,
      stateWire: state.wire,
      canCheckIn: false,
      memberId: 'member-bruno',
      waitingPosition: position,
      offeredUntil: offeredUntil,
    );

MySessionsComposition _composed(List<MySessionItem> items) => MySessionsComposition([
  HostSlot.firstPage(_studio, MySessionsPage(items: items, next: null, hasMore: false, zones: const {'ws-studio': 'Europe/London'})),
]);

class _Port implements SessionBookingPort {
  final calls = <String>[];

  @override
  Future<SessionBookingAnswer> cancel(String workspaceId, {required String requestId, required String bookingId}) async {
    calls.add('cancel $workspaceId $bookingId');
    return SessionBookingAnswer(bookingId: bookingId, state: SessionBookingState.cancelled);
  }

  @override
  Future<SessionBookingAnswer> book(
    String workspaceId, {
    required String requestId,
    required String sessionId,
    required String memberId,
  }) async {
    calls.add('book $workspaceId $sessionId $memberId');
    return const SessionBookingAnswer(bookingId: 'b', state: SessionBookingState.booked);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<(_Port, List<String>)> _pump(WidgetTester tester, List<PersonalWaitingPlace> places, {double width = 390, Map<String, BusinessMoment> dated = const {}}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final port = _Port();
  final hosts = <String>[];
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
        datedBusinessesProvider.overrideWithValue(dated),
        mySessionBookingPortProvider.overrideWith((ref, source) {
          hosts.add(source.installationId);
          return port;
        }),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: PersonalWaitingPlaces(places: places, format: _format, afterChange: () {}),
          ),
        ),
      ),
    ),
  );
  return (port, hosts);
}

void main() {
  group('the waiting places of the composition', () {
    test('a waiting place and a holding offer are rows; a booked class, a lapsed offer and a past class are not', () {
      final places = waitingPlacesOf(
        _composed([
          _row('booked', SessionBookingState.booked),
          _row('waits', SessionBookingState.waiting, position: 2, inHours: 40),
          _row('offer', SessionBookingState.offered, offeredUntil: _now.add(const Duration(hours: 2))),
          _row('lapsed', SessionBookingState.offered, offeredUntil: _now.subtract(const Duration(minutes: 1))),
          _row('past', SessionBookingState.waiting, position: 1, inHours: -2),
        ]),
        _now,
      );
      expect([for (final p in places) p.id], ['offer', 'waits']);
      expect(places.first.offered, isTrue);
      expect(places.last.position, 2);
      expect(places.last.host, _studio);
      expect(places.last.zone, 'Europe/London');
    });

    test('the time of its business decides whether a place is still waited for', () {
      final sessions = _composed([_row('waits', SessionBookingState.waiting, position: 1, inHours: 40)]);
      expect(waitingPlacesOf(sessions, _now, nowOf: (_) => _now.add(const Duration(days: 3))), isEmpty);
    });

    test('no sessions read: no waiting places', () {
      expect(waitingPlacesOf(null, _now), isEmpty);
    });
  });

  testWidgets('a line of a test business says the date chosen there, and one in real time says none', (tester) async {
    final places = waitingPlacesOf(_composed([_row('w1', SessionBookingState.waiting, position: 3)]), _now);
    await _pump(tester, places);
    expect(find.textContaining('Date there'), findsNothing);
    await _pump(tester, places, dated: {'ws-studio': BusinessMoment(stood: DateTime.utc(2027, 3, 2, 9), heard: _now)});
    await tester.pumpAndSettle();
    expect(find.textContaining('Date there'), findsOneWidget);
    expect(find.textContaining('2027'), findsOneWidget);
  });

  for (final width in [320.0, 390.0]) {
    testWidgets('at $width wide a waiting place names its class, business and rank, and offers to give it up only', (
      tester,
    ) async {
      await _pump(tester, waitingPlacesOf(_composed([_row('w1', SessionBookingState.waiting, position: 3)]), _now),
          width: width);
      expect(find.text('Waiting for a place'), findsOneWidget);
      expect(find.text('Yoga Flow'), findsOneWidget);
      expect(find.textContaining('Studio Brighton'), findsOneWidget);
      expect(find.text('No. 3 on the waiting list'), findsOneWidget);
      // its day stands before it, the weekday and the hour beside the business
      for (final text in ['11', 'Dec', 'Fri, ${_format.wallTime(DateTime(2026, 12, 11, 15))} · Studio Brighton']) {
        expect(
          find.descendant(of: find.byKey(const ValueKey('me-waiting-inst-studio-w1')), matching: find.text(text)),
          findsOneWidget,
          reason: text,
        );
      }
      expect(find.byKey(const ValueKey('me-waiting-give-up-inst-studio-w1')), findsOneWidget);
      expect(find.byKey(const ValueKey('me-waiting-take-inst-studio-w1')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('giving up asks first, naming the class, the business and the day, then gives it back on its own host', (
    tester,
  ) async {
    final (port, hosts) =
        await _pump(tester, waitingPlacesOf(_composed([_row('w1', SessionBookingState.waiting, position: 1)]), _now));
    await tester.tap(find.byKey(const ValueKey('me-waiting-give-up-inst-studio-w1')));
    await tester.pumpAndSettle();
    final question = tester.widget<Text>(find.byKey(const ValueKey('me-waiting-give-up-question'))).data!;
    expect(question, contains('Yoga Flow'));
    expect(question, contains('Studio Brighton'));
    expect(question, contains('Fri, Dec 11 ${_format.wallTime(DateTime(2026, 12, 11, 15))}'));
    expect(port.calls, isEmpty, reason: 'nothing is given back before the person says so');
    await tester.tap(find.byKey(const ValueKey('me-waiting-give-up-confirm')));
    await tester.pumpAndSettle();
    expect(port.calls, ['cancel ws-studio w1']);
    expect(hosts.toSet(), {'inst-studio'});
    expect(find.text('You gave up your place for Yoga Flow'), findsOneWidget);
  });

  testWidgets('an offered place is taken for the person\'s membership of that business', (tester) async {
    final (port, _) = await _pump(
      tester,
      waitingPlacesOf(
        _composed([_row('o1', SessionBookingState.offered, offeredUntil: _now.add(const Duration(hours: 1)))]),
        _now,
      ),
    );
    expect(
      find.text('A place is held for you until ${_format.wallTime(DateTime(2026, 12, 10, 10))}'),
      findsOneWidget,
      reason: 'today, the hour is enough',
    );
    await tester.tap(find.byKey(const ValueKey('me-waiting-take-inst-studio-o1')));
    await tester.pumpAndSettle();
    expect(port.calls, ['book ws-studio session-o1 member-bruno']);
    expect(find.text('Booked: Yoga Flow at Studio Brighton'), findsOneWidget);
  });

  testWidgets('a place held until another day says that day too', (tester) async {
    await _pump(
      tester,
      waitingPlacesOf(
        _composed([
          _row('o1', SessionBookingState.offered, offeredUntil: _now.add(const Duration(hours: 24)), inHours: 54),
        ]),
        _now,
      ),
    );
    expect(
      find.text('A place is held for you until Fri, Dec 11 ${_format.wallTime(DateTime(2026, 12, 11, 9))}'),
      findsOneWidget,
    );
  });

  testWidgets('each act names its class, day and business to a screen reader; two places of one class are apart', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await _pump(
      tester,
      waitingPlacesOf(
        _composed([
          _row('w1', SessionBookingState.waiting, position: 1),
          _row('o1', SessionBookingState.offered, offeredUntil: _now.add(const Duration(hours: 1)), inHours: 54),
        ]),
        _now,
      ),
    );
    final labels = [
      for (final key in const [
        'me-waiting-give-up-inst-studio-w1',
        'me-waiting-give-up-inst-studio-o1',
        'me-waiting-take-inst-studio-o1',
      ])
        tester.getSemantics(find.byKey(ValueKey(key))).label,
    ];
    expect(labels.toSet(), hasLength(3), reason: 'every act is told apart');
    expect(labels.first, startsWith('Give up: Yoga Flow, '));
    expect(labels.first, endsWith('Studio Brighton'));
    expect(labels.last, startsWith('Take the place: Yoga Flow, '));
    semantics.dispose();
  });
}

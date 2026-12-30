// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The classes a person may book from Me: a read that failed says so with Try again, never an empty directory; one tap books,
// and what the server then answers is confirmed with the business, its time there and the free cancellation; a full class
// and a turn on a waiting list have no button; a session of a course leads to its course on Classes; the classes further
// ahead are read as the person goes there; and a booking opened from Me's calendar shows its class, also when no directory
// lists it.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/routing/demo_withdrawals.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/core/ui/me_kit/me_peek.dart';
import 'package:deskilo/features/money/providers/withdrawal_providers.dart';
import 'package:deskilo/features/sessions/presentation/class_directory_panel.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

final _now = DateTime.utc(2026, 12, 10, 9);

/// A directory over [classes], a page of fifty at a time as the server answers it. Booking and cancelling change the class.
class _Directory extends Fake implements ClassDirectory {
  _Directory(this.classes, {this.hidden = const []});

  List<ClassListing> classes;

  /// Classes no directory shows: only the person's booking of them is answered.
  final List<ClassListing> hidden;
  final calls = <String>[];
  final offsets = <int>[];

  /// Thrown by the next read.
  Exception? fails;

  /// Thrown by every booking.
  Exception? refuses;

  @override
  Future<ClassFeed> read(int offset, {String? booking}) async {
    if (fails case final error?) {
      fails = null;
      throw error;
    }
    if (booking != null) {
      return ClassFeed(items: [...classes, ...hidden].where((row) => row.booking == booking).toList());
    }
    offsets.add(offset);
    return ClassFeed(items: classes.skip(offset).take(51).toList());
  }

  @override
  Future<void> reserve(String workspace, String id, String? cancel) async {
    calls.add('reserve $workspace $id $cancel');
    if (refuses case final error?) throw error;
    classes = [
      for (final row in classes)
        if (row.id == id) _yoga(booked: cancel == null) else row,
    ];
  }
}

ClassListing _yoga({bool booked = false, DateTime? start, String zone = 'America/New_York'}) => ClassListing(
  id: 'c1',
  workspace: 'ws-1',
  service: 'Yoga',
  name: 'Studio Lumière',
  teacher: 'Ana',
  start: start ?? DateTime.utc(2026, 12, 14, 9),
  end: DateTime.utc(2026, 12, 14, 10),
  capacity: 12,
  left: 2,
  state: booked ? SessionBookingState.booked : SessionBookingState.unknown,
  booking: booked ? 'b1' : null,
  deadline: booked ? DateTime.utc(2026, 12, 13, 9) : null,
  serviceId: 's-yoga',
  level: 'Beginner',
  practitioner: 'p-ana',
  timeZone: zone,
);

/// A class of its own on [day] of December 2026; [state] is how the person stands in it.
ClassListing _class(String id, String name, int day, {int left = 1, SessionBookingState? state}) => ClassListing(
  id: id,
  workspace: 'ws-1',
  service: name,
  name: 'Studio Lumière',
  start: DateTime.utc(2026, 12, day, 18),
  end: DateTime.utc(2026, 12, day, 19),
  capacity: 6,
  left: left,
  serviceId: 's-$name',
  state: state ?? SessionBookingState.unknown,
  booking: state == null ? null : 'b-$id',
);

/// The files handed out, by name.
final _saved = <String, String>{};

Future<void> _open(
  WidgetTester tester,
  _Directory directory, {
  String? booking,
  Size size = const Size(1200, 900),
  Map<String, BusinessMoment> dated = const {},
}) async {
  _saved.clear();
  await pumpApp(
    tester,
    ClassDirectoryPanel(booking: booking),
    overrides: [
      ...formatPinOverrides(),
      withdrawalPortProvider.overrideWith((ref, workspace) => const DemoWithdrawals()),
      classDirectoryProvider.overrideWith((ref, _) => directory),
      clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
      datedBusinessesProvider.overrideWithValue(dated),
      typedFileSaverProvider.overrideWithValue(({required Uint8List bytes, required String fileName}) async {
        _saved[fileName] = utf8.decode(bytes);
        return SavedFile('/downloads/$fileName');
      }),
      fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
    ],
    size: size,
  );
  await _frames(tester);
}

/// Lets a read answer and a dialog open, without waiting for a progress line to end.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('a failed read shows the failure with Try again, and Try again reads the classes', (tester) async {
    await _open(tester, _Directory([_yoga()])..fails = Exception('offline'));
    expect(_key('read-failure'), findsOneWidget);
    expect(_key('c1'), findsNothing);
    await tester.tap(find.text('Try again'));
    await _frames(tester);
    expect(_key('read-failure'), findsNothing);
    expect(_key('c1'), findsOneWidget);
  });

  for (final size in const [Size(320, 640), Size(390, 844), Size(1200, 900)]) {
    testWidgets(
      'at ${size.width.toInt()} one tap books; the confirmation names the business, its time there and the free '
      'cancellation, and gives the class to a calendar',
      (tester) async {
        final directory = _Directory([_yoga()]);
        await _open(tester, directory, size: size);
        await tester.tap(_key('session-book-c1'));
        await _frames(tester);
        expect(directory.calls, ['reserve ws-1 c1 null']);
        expect(find.descendant(of: _key('class-booked'), matching: find.text('Studio Lumière')), findsOneWidget);
        // 09:00 UTC is 04:00 in New York, said on the business's clock with its zone
        expect(tester.widget<Text>(_key('class-booked-when')).data, contains('04:00 – 05:00'));
        expect(tester.widget<Text>(_key('class-booked-zone')).data, contains('America/New_York'));
        expect(tester.widget<Text>(_key('class-booked-cancel-by')).data, 'Free cancellation until Sun 13 Dec 04:00');

        await tester.tap(_key('class-booked-calendar'));
        await _frames(tester);
        expect(_saved.keys.single, 'calendar-2026-12-14.ics');
        expect(_saved.values.single, contains('DTSTART:20261214T090000Z'));
        expect(_saved.values.single, contains('LOCATION:Studio Lumière'));
        expect(_key('class-booked'), findsNothing);
        expect(
          find.descendant(of: find.byType(ClassDirectoryPanel), matching: find.byType(SnackBar)),
          findsOneWidget,
          reason: 'what became of the file is said on the panel, not behind it',
        );
        expect(_key('session-cancel-c1'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('the confirmation is closed without a file', (tester) async {
    await _open(tester, _Directory([_yoga()]));
    await tester.tap(_key('session-book-c1'));
    await _frames(tester);
    await tester.tap(_key('class-booked-done'));
    await _frames(tester);
    expect(_key('class-booked'), findsNothing);
    expect(_saved, isEmpty);
    expect(_key('session-cancel-c1'), findsOneWidget);
  });

  testWidgets('whether a cancellation is late goes by the date of the business of the class', (tester) async {
    final past = BusinessMoment(stood: DateTime.utc(2026, 12, 14, 8), heard: _now);
    for (final dated in [const <String, BusinessMoment>{}, {'ws-1': past}]) {
      await _open(tester, _Directory([_yoga(booked: true)]), dated: dated);
      await tester.tap(_key('session-cancel-c1'));
      await _frames(tester);
      expect(find.text('Cancel this late?'), dated.isEmpty ? findsNothing : findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('a cancellation says the class and its business first, and gives the place back', (tester) async {
    final directory = _Directory([_yoga(booked: true)]);
    await _open(tester, directory);
    await tester.tap(_key('session-cancel-c1'));
    await _frames(tester);
    expect(tester.widget<Text>(_key('class-cancel-what')).data, contains('Yoga, Studio Lumière'));
    await tester.tap(_key('class-cancel-confirm'));
    await _frames(tester);
    expect(directory.calls, ['reserve ws-1 c1 b1']);
    expect(_key('session-book-c1'), findsOneWidget);
  });

  for (final size in const [Size(390, 844), Size(1200, 900)]) {
    testWidgets('at ${size.width.toInt()} a session of a course names the course, and leads to it on Classes', (
      tester,
    ) async {
      final directory = _Directory([_yoga()])
        ..refuses = const PostgrestException(
          message: 'booked with the course',
          code: DkCode.dko08,
          details: '{"reason": "course_only", "course": "Six evenings", "course_series_id": "series-1"}',
        );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, _) => Scaffold(
              body: TextButton(
                key: const ValueKey('discover'),
                onPressed: () => MePeek.show<void>(context, builder: (_) => const ClassDirectoryPanel()),
                child: const Text('Discover'),
              ),
            ),
          ),
          GoRoute(
            path: Routes.sessionBooking,
            builder: (_, state) => Scaffold(body: Text('on Classes ${state.uri.query}')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await pumpApp(
        tester,
        null,
        router: router,
        overrides: [
          ...standardTestOverrides(clock: FixedClock(_now)),
          withdrawalPortProvider.overrideWith((ref, workspace) => const DemoWithdrawals()),
          classDirectoryProvider.overrideWith((ref, _) => directory),
        ],
        size: size,
      );
      // the action is for the business the person is in now, which the app's frame has read long before
      final container = ProviderScope.containerOf(tester.element(_key('discover')));
      final current = container.listen(currentWorkspaceProvider, (_, _) {});
      await _frames(tester);
      expect(current.read().value?.id, 'ws-1');
      await tester.tap(_key('discover'));
      await _frames(tester);
      await tester.tap(_key('session-book-c1'));
      await _frames(tester);
      expect(find.text('This session is booked with the course: Six evenings.'), findsOneWidget);
      await tester.tap(_key('class-ask-c1'));
      await _frames(tester);
      expect(find.byType(ClassDirectoryPanel), findsNothing, reason: 'the window is closed');
      expect(find.text('on Classes session=c1'), findsOneWidget);
    });
  }

  testWidgets('a full class and a turn on a waiting list have no button', (tester) async {
    await _open(
      tester,
      _Directory([
        _class('c2', 'Pilates', 14, left: 0),
        _class('c3', 'Barre', 14, left: 0, state: SessionBookingState.waiting),
        _yoga(),
      ]),
    );
    expect(_key('session-book-c1'), findsOneWidget);
    for (final id in const ['c2', 'c3']) {
      expect(
        find.descendant(of: _key(id), matching: find.byWidgetPredicate((w) => w is ButtonStyleButton)),
        findsNothing,
      );
    }
  });

  testWidgets('each act names its class, its business and its teacher to a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    await _open(tester, _Directory([_yoga(booked: true), _class('c2', 'Pilates', 14)]));
    final cancel = tester.getSemantics(_key('session-cancel-c1')).label;
    expect(cancel, allOf(startsWith('Cancel booking: Yoga, '), contains('Studio Lumière'), endsWith('Ana')));
    expect(tester.getSemantics(_key('session-book-c2')).label, startsWith('Book: Pilates, '));
    semantics.dispose();
  });

  testWidgets('the details also say the time on the clock of a business elsewhere', (tester) async {
    await _open(tester, _Directory([_yoga()]));
    await tester.tap(_key('c1'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: _key('class-offer-there'), matching: find.textContaining('04:00 – 05:00')),
      findsOneWidget,
    );
  });

  testWidgets('the list says beside the business what time it is there, as the calendar does, only on another clock', (
    tester,
  ) async {
    // UTC+14, a clock no device that runs this keeps
    await _open(tester, _Directory([_yoga(zone: 'Pacific/Kiritimati')]));
    expect(find.textContaining(RegExp(r'Studio Lumière, .+ – .+ in Kiritimati')), findsWidgets);
  });

  testWidgets('the list says no other time where the business keeps the clock of the device', (tester) async {
    final off = DateTime.utc(2026, 12, 14, 9).toLocal().timeZoneOffset.inHours;
    await _open(tester, _Directory([_yoga(zone: off == 0 ? 'Etc/UTC' : 'Etc/GMT${off > 0 ? '-' : '+'}${off.abs()}')]));
    expect(find.textContaining('Studio Lumière'), findsWidgets);
    expect(find.textContaining(' in '), findsNothing);
  });

  testWidgets('and say it once where both clocks read the same, whatever carried the moment', (tester) async {
    WorkspaceTime.install('Europe/Paris');
    addTearDown(WorkspaceTime.reset);
    for (final start in [DateTime.utc(2026, 12, 14, 9), tz.TZDateTime.utc(2026, 12, 14, 9)]) {
      await _open(tester, _Directory([_yoga(start: start, zone: 'Europe/Paris')]));
      await tester.tap(_key('c1'));
      await tester.pumpAndSettle();
      expect(find.textContaining('10:00'), findsWidgets, reason: 'the details are open');
      expect(_key('class-offer-there'), findsNothing, reason: '$start');
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('the classes further ahead are read as the person goes there', (tester) async {
    final directory = _Directory([
      for (var i = 0; i < 60; i++) _class('a$i', 'Pilates', 14 + i ~/ 4),
      _class('last', 'Barre', 30),
    ]);
    await _open(tester, directory);
    expect(directory.offsets, [0], reason: 'the first page holds the whole first week');
    for (var week = 0; week < 2; week++) {
      await tester.tap(find.byTooltip('Next'));
      await _frames(tester);
    }
    expect(directory.offsets, contains(50));
    await tester.scrollUntilVisible(_key('last'), 200, scrollable: find.byType(Scrollable).last);
    expect(_key('last'), findsOneWidget);
  });

  testWidgets('a booking opened from Me\'s calendar shows its class, also when no directory lists it', (tester) async {
    await _open(
      tester,
      _Directory([_yoga()], hidden: [_class('c9', 'Reformer', 15, state: SessionBookingState.booked)]),
      booking: 'b-c9',
    );
    expect(find.descendant(of: _key('class-offer'), matching: find.text('Studio Lumière')), findsOneWidget);
    expect(find.text('Reformer'), findsOneWidget);
    expect(_key('session-cancel-c9'), findsOneWidget);
    expect(_key('class-offer-calendar'), findsOneWidget);
  });
}

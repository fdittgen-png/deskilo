// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4993 -- the class directory reads one typed page: a read that failed shows the failure with Try again (never an
// empty directory) and Try again reads the page; a person books a class with places left and the page then offers its
// cancellation; a manager publishes a class to its members, while "all accounts" stays closed until the business and
// its teacher allow public classes. #5000 -- the three publication choices are the kit's committing controls: a refused
// publication shows its refusal under the switch, which shows the saved value again. #4951 -- each act names its class
// to a screen reader: two classes of one day are told apart. Classes of several days are shown one day at a time from
// the chips of their days.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/demo/routing/demo_withdrawals.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/navigation/routes.dart';
import 'package:deskilo/core/ui/form_commit_controls.dart';
import 'package:deskilo/features/money/providers/withdrawal_providers.dart';
import 'package:deskilo/features/profile/domain/personal_info.dart';
import 'package:deskilo/features/sessions/presentation/class_directory_panel.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

/// A directory that answers each read with the next of [answers] (an error is thrown) and records what it was asked.
class _Directory implements ClassDirectory {
  _Directory(this.answers);

  /// Each a [ClassFeed] answered or an [Exception] thrown.
  final List<Object> answers;
  final calls = <String>[];

  /// Thrown by every publication when set.
  Exception? refuse;

  @override
  Future<ClassFeed> read(int offset, {String? booking}) async {
    final next = answers.length > 1 ? answers.removeAt(0) : answers.single;
    if (next is ClassFeed) return next;
    throw next as Exception;
  }

  @override
  Future<void> publish(String workspace, String kind, String? id, String value) async {
    calls.add('publish $workspace $kind $id $value');
    if (refuse case final error?) throw error;
  }

  /// Thrown by every booking when set.
  Exception? refuseBooking;

  @override
  Future<void> reserve(String workspace, String id, String? cancel) async {
    calls.add('reserve $workspace $id $cancel');
    if (refuseBooking case final error?) throw error;
  }

  @override
  Future<ClassBuyOffer> offer(String workspace, String session) => throw UnimplementedError('buying is read in class_directory_buy_test.dart');

  @override
  Future<ClassBuyOutcome> buy(String workspace, String session, String? product, {required String requestId, PersonalInfo? buyer}) =>
      throw UnimplementedError('buying is read in class_directory_buy_test.dart');

  @override
  Future<ClassPurchase> release(String workspace, String purchase) => throw UnimplementedError('buying is read in class_directory_buy_test.dart');
}

ClassListing _yoga({
  SessionBookingState state = SessionBookingState.unknown,
  bool public = false,
  ClassAudience audience = ClassAudience.off,
  DateTime? deadline,
}) => ClassListing(
  id: 'c1',
  workspace: 'ws-1',
  service: 'Yoga',
  name: 'Studio Lumière',
  teacher: 'Ana',
  start: DateTime.utc(2026, 12, 14, 9),
  end: DateTime.utc(2026, 12, 14, 10),
  capacity: 12,
  left: 2,
  state: state,
  public: public,
  audience: audience,
  booking: state == SessionBookingState.booked ? 'b1' : null,
  deadline: deadline,
  serviceId: 's-yoga',
  level: 'Beginner',
  practitioner: 'p-ana',
  timeZone: 'America/New_York',
);

ClassListing _pilates() => ClassListing(
  id: 'c2',
  workspace: 'ws-1',
  service: 'Pilates',
  name: 'Studio Lumière',
  teacher: 'Tom',
  start: DateTime.utc(2026, 12, 14, 18),
  end: DateTime.utc(2026, 12, 14, 19),
  capacity: 6,
  left: 1,
  serviceId: 's-pilates',
  level: 'Intermediate',
  practitioner: 'p-tom',
);

/// The files handed out, by name.
final _saved = <String, String>{};

Future<SaveOutcome> _save({required Uint8List bytes, required String fileName}) async {
  _saved[fileName] = utf8.decode(bytes);
  return SavedFile('/downloads/$fileName');
}

Future<void> _open(WidgetTester tester, _Directory directory, {String? workspace, Size size = const Size(1200, 900)}) async {
  _saved.clear();
  await pumpApp(
    tester,
    Scaffold(body: ClassDirectoryButton(workspace: workspace)),
    overrides: [
      ...formatPinOverrides(),
      withdrawalPortProvider.overrideWith((ref, workspace) => const DemoWithdrawals()),
      classDirectoryProvider.overrideWith((ref, _) => directory),
      typedFileSaverProvider.overrideWithValue(_save),
      fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
    ],
    size: size,
  );
  await tester.tap(_key(workspace == null ? 'discover-classes' : 'publish-classes'));
  await _frames(tester);
}

/// Lets the task open and the read answer, without waiting for every animation to end.
Future<void> _frames(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  testWidgets('a failed read shows the failure with Try again, and Try again reads the page', (tester) async {
    final directory = _Directory([Exception('offline'), ClassFeed(items: [_yoga()])]);
    await _open(tester, directory);

    expect(_key('read-failure'), findsOneWidget);
    expect(_key('published-class-c1'), findsNothing);

    await tester.tap(_key('class-directory-retry'));
    await _frames(tester);

    expect(_key('read-failure'), findsNothing);
    expect(_key('published-class-c1'), findsOneWidget);
  });

  testWidgets('a person books a class with places left, and is then offered its cancellation', (tester) async {
    final directory = _Directory([
      ClassFeed(items: [_yoga()]),
      ClassFeed(items: [_yoga(state: SessionBookingState.booked)]),
    ]);
    await _open(tester, directory);

    await tester.tap(_key('class-book-c1'));
    await _frames(tester);
    await tester.tap(_key('class-booked-done'));
    await _frames(tester);

    expect(directory.calls, ['reserve ws-1 c1 null']);
    expect(_key('class-cancel-c1'), findsOneWidget);
    expect(_key('class-book-c1'), findsNothing);
  });

  for (final size in const [Size(390, 844), Size(1200, 900)]) {
  testWidgets('at ${size.width.toInt()}: a session of a course names the course and leads to it on Classes', (tester) async {
    final directory = _Directory([ClassFeed(items: [_yoga()])])
      ..refuseBooking = const PostgrestException(
        message: 'booked with the course',
        code: DkCode.dko08,
        details: '{"reason": "course_only", "course": "Six evenings", "course_series_id": "series-1"}',
      );
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const Scaffold(body: ClassDirectoryButton())),
      GoRoute(path: Routes.sessionBooking, builder: (_, state) => Scaffold(body: Text('on Classes ${state.uri.query}'))),
    ]);
    addTearDown(router.dispose);
    await pumpApp(tester, null, router: router, overrides: [
      ...standardTestOverrides(),
      withdrawalPortProvider.overrideWith((ref, workspace) => const DemoWithdrawals()),
      classDirectoryProvider.overrideWith((ref, _) => directory),
    ], size: size);
    // the action is for the business the person is in now: it is read first, on the test's clock
    final container = ProviderScope.containerOf(tester.element(find.byType(ClassDirectoryButton)));
    final current = container.listen(currentWorkspaceProvider, (_, _) {});
    await _frames(tester);
    expect(current.read().value?.id, 'ws-1');
    await tester.tap(_key('discover-classes'));
    await _frames(tester);
    await tester.tap(_key('class-book-c1'));
    await _frames(tester);
    expect(find.text('This session is booked with the course: Six evenings.'), findsOneWidget);
    expect(find.text('See the course'), findsOneWidget);
    await tester.tap(_key('class-ask-c1'));
    await _frames(tester);
    expect(_key('class-book-c1'), findsNothing, reason: 'the window is closed');
    expect(find.text('on Classes session=c1'), findsOneWidget);
  });
  }

  // #3634 -- the confirmation is the server's answer read back: the business, the time in its zone (named) and the free
  // cancellation; "Add to my calendar" hands out the booked class's file
  for (final size in const [Size(320, 640), Size(390, 844), Size(1200, 900)]) {
    testWidgets('at ${size.width.toInt()}: the booking confirmation names the business, its time zone and the free '
        'cancellation, and adds the class to the calendar', (tester) async {
      final directory = _Directory([
        ClassFeed(items: [_yoga()]),
        ClassFeed(items: [_yoga(state: SessionBookingState.booked, deadline: DateTime.utc(2026, 12, 13, 9))]),
      ]);
      await _open(tester, directory, size: size);

      await tester.tap(_key('class-book-c1'));
      await _frames(tester);

      expect(_key('class-booked'), findsOneWidget);
      expect(find.descendant(of: _key('class-booked'), matching: find.text('Studio Lumière')), findsOneWidget);
      // 09:00 UTC is 04:00 in New York, said in the business's clock and zone
      expect(tester.widget<Text>(_key('class-booked-when')).data, contains('04:00 – 05:00'));
      expect(tester.widget<Text>(_key('class-booked-zone')).data, contains('America/New_York'));
      expect(tester.widget<Text>(_key('class-booked-cancel-by')).data, 'Free cancellation until Sun 13 Dec 04:00');

      await tester.tap(_key('class-booked-calendar'));
      await _frames(tester);
      expect(_saved.keys.single, matches(RegExp(r'^deskilo-20261214-[0-9a-f]{8}\.ics$')));
      expect(_saved.values.single, contains('DTSTART:20261214T090000Z'));
      expect(_saved.values.single, contains('LOCATION:Studio Lumière'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('a booked class offers its calendar file in the list; a waiting place offers none', (tester) async {
    final waiting = ClassListing(id: 'c3', workspace: 'ws-1', service: 'Barre', start: DateTime.utc(2026, 12, 15, 9),
        end: DateTime.utc(2026, 12, 15, 10), capacity: 4, left: 0, state: SessionBookingState.waiting, booking: 'b3');
    final directory = _Directory([ClassFeed(items: [_yoga(state: SessionBookingState.booked), waiting])]);
    await _open(tester, directory);

    expect(_key('class-calendar-c1'), findsOneWidget);
    expect(_key('class-calendar-c3'), findsNothing);
    await tester.tap(_key('class-calendar-c1'));
    await _frames(tester);
    expect(_saved, hasLength(1));
  });

  testWidgets('each act names its class, its time, its business and its teacher to a screen reader', (tester) async {
    final semantics = tester.ensureSemantics();
    final directory = _Directory([ClassFeed(items: [_yoga(state: SessionBookingState.booked), _pilates()])]);
    await _open(tester, directory);

    final cancel = tester.getSemantics(_key('class-cancel-c1')).label;
    final calendar = tester.getSemantics(_key('class-calendar-c1')).label;
    final book = tester.getSemantics(_key('class-book-c2')).label;
    expect(cancel, allOf(startsWith('Cancel booking: Yoga, '), contains('04:00'), contains('Studio Lumière'), endsWith('Ana')));
    expect(calendar, startsWith('Add to my calendar: Yoga, '));
    expect(book, allOf(startsWith('Book: Pilates, '), endsWith('Tom')));
    expect({cancel, calendar, book}, hasLength(3));
    semantics.dispose();
  });

  testWidgets('the service, the teacher and the level narrow the classes; nothing matching says so', (tester) async {
    final directory = _Directory([ClassFeed(items: [_yoga(), _pilates()])]);
    await _open(tester, directory, size: const Size(390, 844));
    expect(_key('published-class-c1'), findsOneWidget);
    expect(_key('published-class-c2'), findsOneWidget);

    await tester.tap(_key('class-filter-service-s-pilates'));
    await _frames(tester);
    expect(_key('published-class-c1'), findsNothing);
    expect(_key('published-class-c2'), findsOneWidget);
    
    await tester.tap(_key('class-filter-level-Beginner'));
    await _frames(tester);
    expect(_key('class-filter-none'), findsOneWidget);

    await tester.tap(_key('class-filter-service-all'));
    await _frames(tester);
    expect(_key('published-class-c1'), findsOneWidget, reason: 'the beginner yoga class again');
    expect(_key('published-class-c2'), findsNothing);

    await tester.tap(_key('class-filter-practitioner-p-tom'));
    await _frames(tester);
    expect(_key('class-filter-none'), findsOneWidget, reason: 'Tom gives no beginner class');
    expect(tester.takeException(), isNull);
  });

  for (final size in const [Size(390, 844), Size(1440, 900)]) {
    testWidgets('at ${size.width.toInt()}: a day chosen shows its classes alone, with the other filters, and all days '
        'again', (tester) async {
      final barre = ClassListing(id: 'c3', workspace: 'ws-1', service: 'Barre', start: DateTime.utc(2026, 12, 15, 9),
          end: DateTime.utc(2026, 12, 15, 10), capacity: 4, left: 2, serviceId: 's-barre');
      await _open(tester, _Directory([ClassFeed(items: [_yoga(), _pilates(), barre])]), size: size);
      final monday = _key('class-date-${DateTime(2026, 12, 14)}');
      final tuesday = _key('class-date-${DateTime(2026, 12, 15)}');
      expect(find.descendant(of: monday, matching: find.text('2')), findsOneWidget, reason: 'two classes on Monday');

      // the chips scroll sideways on a phone
      Future<void> choose(Finder chip) async {
        await tester.ensureVisible(chip);
        await tester.tap(chip);
        await _frames(tester);
      }

      await choose(tuesday);
      expect(_key('published-class-c3'), findsOneWidget);
      expect(_key('published-class-c1'), findsNothing);

      await choose(monday);
      expect(_key('published-class-c3'), findsNothing);
      await tester.tap(_key('class-filter-service-s-pilates'));
      await _frames(tester);
      expect(_key('published-class-c1'), findsNothing, reason: 'the day and the service narrow together');
      expect(_key('published-class-c2'), findsOneWidget);
      await tester.tap(_key('class-filter-service-all'));
      await _frames(tester);

      await choose(_key('class-date-null'));
      expect(_key('published-class-c1'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('classes of one day offer no day to choose', (tester) async {
    await _open(tester, _Directory([ClassFeed(items: [_yoga(), _pilates()])]));
    expect(_key('class-date-null'), findsNothing);
  });

  testWidgets('a manager publishes a class to members; all accounts waits for the public switch', (tester) async {
    final directory = _Directory([ClassFeed(configure: true, items: [_yoga()])]);
    await _open(tester, directory, workspace: 'ws-1');

    final registered = tester.widget<ChoiceChip>(_key('class-c1-registered'));
    expect(registered.onSelected, isNull, reason: 'a class may not be public before both consents');

    await tester.tap(_key('class-c1-members'));
    await _frames(tester);

    expect(directory.calls, ['publish ws-1 listing c1 members']);
  });

  testWidgets('the three publication choices are the kit committing controls; a refusal shows and reverts', (tester) async {
    final directory = _Directory([
      ClassFeed(
        configure: true,
        teachers: const [ClassTeacherOptIn(id: 't1', workspace: 'ws-1', name: 'Ana', enabled: false)],
        items: [_yoga()],
      ),
    ]);
    await _open(tester, directory, workspace: 'ws-1');

    expect(tester.widget(_key('workspace-public-classes')), isA<AppCommitSwitchRow>());
    expect(tester.widget(_key('class-teacher-t1')), isA<AppCommitSwitchRow>());
    expect(tester.widget(_key('class-audience-c1')), isA<AppCommitChoiceChips<ClassAudience>>());
    expect(find.byType(Switch), findsNWidgets(2));

    directory.refuse = Exception('offline');
    await tester.tap(_key('workspace-public-classes'));
    await _frames(tester);

    expect(directory.calls, ['publish ws-1 workspace null on']);
    expect(_key('kit-commit-failure'), findsOneWidget);
    final row = find.descendant(of: _key('workspace-public-classes'), matching: find.byType(SwitchListTile));
    expect(tester.widget<SwitchListTile>(row).value, isFalse);
  });
}

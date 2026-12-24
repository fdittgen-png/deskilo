// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of the first class: an empty studio puts a class, its teacher and its days on the timetable in one save.
import 'dart:async';
import 'dart:math' as math;

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/domain/first_class.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/presentation/session_timetable_day_field.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/board_finders.dart';
import '../../helpers/demo_money.dart';
import '../../helpers/mock_providers.dart';

/// A person at the form, whose every entry counts: a choice tapped, a text typed, a step at the clock.
class _Person {
  _Person(this.tester);

  final WidgetTester tester;
  final entries = <String>[];

  Future<void> tap(String what, Finder finder) async {
    entries.add(what);
    await _tap(tester, finder);
  }

  Future<void> type(String what, String text) async {
    entries.add(what);
    await tester.enterText(_key(what), text);
    await tester.pump();
  }

  /// A place on the clock's face: [turn] of the circle from the top, [out] of the way from the middle.
  Future<void> onClock(String what, double turn, {double out = 0.8}) async {
    entries.add(what);
    final face = find.byWidgetPredicate((w) => '${w.runtimeType}' == '_Dial');
    final radius = tester.getSize(face).shortestSide / 2;
    await tester.tapAt(tester.getCenter(face) + Offset.fromDirection(2 * math.pi * turn - math.pi / 2, radius * out));
    await tester.pumpAndSettle();
  }
}

Finder _key(String key) => find.byKey(ValueKey(key));

/// Taps [finder], brought to the middle of what scrolls.
Future<void> _tap(WidgetTester tester, Finder finder) async {
  // a field being typed in scrolls itself back into view
  FocusManager.instance.primaryFocus?.unfocus();
  await tester.pumpAndSettle();
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.5);
  await tester.pumpAndSettle();
  await press(tester, finder);
}

/// The studio's timetable, which makes the class and the teacher a first class lacks, keeps every request, and answers the
/// next one with [next] where it is set.
class _Timetable extends InMemorySessionTimetable {
  _Timetable() : super(today: () => DateTime(2026, 3, 2), location: () => tz.UTC);

  final requests = <({String id, FirstClass draft})>[];
  Exception? next;

  @override
  Future<TimetableSaved> saveFirstClass(String workspaceId, FirstClass draft, {required String requestId}) async {
    requests.add((id: requestId, draft: draft));
    if (next case final refusal?) {
      next = null;
      throw refusal;
    }
    return super.saveFirstClass(workspaceId, draft, requestId: requestId);
  }
}

/// The timetable's page on Monday 2 March 2026 with the form of a new class open. The studio has [teachers] and [rooms], and
/// offers [classes].
Future<_Timetable> _open(
  WidgetTester tester, {
  Size size = const Size(1440, 1000),
  List<String> classes = const [],
  List<String> teachers = const [],
  Map<String, int> rooms = const {},
  double textScale = 1,
  Locale? locale,
  bool filmed = false,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearAllTestValues);
  if (locale != null) tester.platformDispatcher.localesTestValue = [locale];
  final money = DemoMoney();
  final ids = <String>[];
  for (final name in classes) {
    final made = await money.commercialTerms.createService('ws-1', name: name, priceCents: 1500);
    await money.commercialTerms.updateService(
      made.id,
      const ServiceChange(session: ServiceSessionFacts(offeredAs: ServiceOffer.klass, usualCapacity: 12)),
    );
    ids.add(made.id);
  }
  final resources = InMemorySessionResources(
    offered: (_, _) async => true,
    rooms: {
      'ws-1': [for (final MapEntry(key: room, value: places) in rooms.entries) SessionRoom(id: room, name: room, capacity: places)],
    },
    practitioners: {
      'ws-1': [for (final name in teachers) SessionPractitioner(id: name, displayName: name, serviceIds: {...ids})],
    },
  );
  final timetable = _Timetable()
    ..firstClass = InMemoryFirstClass(
      terms: money.commercialTerms,
      vatRates: () => money.vatRates,
      dropService: (id) => money.services.removeWhere((s) => s.id == id),
      resources: resources,
      caller: () async => (memberId: 'mila', name: 'Mila', allowed: true),
    );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          money: money,
          sessionTimetable: timetable,
          sessionResources: resources,
        ),
        if (filmed) recordingPrivacyProvider.overrideWithValue(true),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet()..remove(WorkspaceFeature.recordingPrivacy),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/sessions/timetable'));
  await tester.pumpAndSettle();
  await pressBoardTool(tester, 'new');
  await tester.pumpAndSettle();
  return timetable;
}

/// Types the class's name and price, and taps [days].
Future<void> _fill(WidgetTester tester, {List<int> days = const [2], String price = '18.00'}) async {
  await tester.enterText(_key('session-timetable-class-name'), 'Vinyasa flow');
  await tester.enterText(_key('session-timetable-class-price'), price);
  for (final day in days) {
    await _tap(tester, _key('session-timetable-day-$day'));
  }
}

/// What the field of the places says.
String _places(WidgetTester tester) =>
    tester.widget<EditableText>(find.descendant(of: _key('session-timetable-capacity'), matching: find.byType(EditableText))).controller.text;

Future<void> _save(WidgetTester tester) async {
  await _tap(tester, _key('session-timetable-save'));
}

void main() {
  for (final size in const [Size(390, 844), Size(768, 1024), Size(1440, 1000)]) {
    testWidgets('an empty studio saves its first class from one form (${size.width.toInt()})', (tester) async {
      final timetable = await _open(tester, size: size);
      final person = _Person(tester);
      await person.type('session-timetable-class-name', 'Vinyasa flow');
      await person.type('session-timetable-class-price', '18.00');
      await person.tap('Tuesday', _key('session-timetable-day-2'));
      await person.tap('starts', _key('session-timetable-starts'));
      final twelve = find.text('PM').evaluate().isNotEmpty;
      if (twelve) {
        await person.onClock('six', 6 / 12);
        await person.tap('PM', find.text('PM'));
      } else {
        // the inner circle has the hours of the afternoon
        await person.onClock('eighteen', 6 / 12, out: 0.55);
      }
      await person.onClock('half past', 30 / 60);
      await person.tap('OK', find.text('OK'));
      // the save itself is not an entry
      await _save(tester);
      expect(person.entries.length, lessThanOrEqualTo(7), reason: person.entries.join(', '));

      final sent = timetable.requests.single.draft;
      expect(sent.made!.toPayload(), containsPair('name', 'Vinyasa flow'));
      expect(sent.made!.toPayload(), containsPair('price_cents', 1800));
      expect(sent.made!.toPayload(), containsPair('duration_minutes', 60));
      expect(sent.made!.toPayload(), containsPair('usual_capacity', 12));
      expect((sent.entry.practitionerId, sent.entry.roomId), (callerAsTeacher, null));
      expect(sent.weekdays, {2});
      final [entry] = await timetable.entries('ws-1');
      expect((entry.weekday, entry.startMinute, entry.roomId), (2, 18 * 60 + 30, null));
      expect(_key('session-timetable-save'), findsNothing);
      // a narrower page shows a day at a time, and this is not its day
      if (size.width > 1000) expect(find.textContaining('No room yet'), findsWidgets, reason: 'the board says it has none');
      expect(tester.takeException(), isNull);
    });
  }

  for (final (width, height) in const [(390.0, 844.0), (768.0, 1024.0), (1440.0, 1000.0)]) {
    testWidgets('all seven days stand in the form at once (${width.toInt()})', (tester) async {
      await _open(tester, size: Size(width, height));
      final form = tester.getRect(find.byType(TimetableDayField));
      for (var day = DateTime.monday; day <= DateTime.sunday; day++) {
        final chip = tester.getRect(_key('session-timetable-day-$day'));
        expect(chip.left >= form.left - 1 && chip.right <= form.right + 1, isTrue, reason: 'day $day: $chip in $form');
      }
    });
  }

  testWidgets('a studio with one room for eight saves its first class without a refusal', (tester) async {
    final timetable = await _open(tester, rooms: {'Studio': 8});
    expect(_places(tester), '8');
    await _fill(tester);
    await _save(tester);
    expect(timetable.requests.single.draft.made!.places, 8);
    expect((await timetable.entries('ws-1')).single.capacity, 8);
  });

  testWidgets('the places follow the room until a number is typed', (tester) async {
    await _open(tester, rooms: {'Studio': 8, 'Hall': 20});
    expect(_places(tester), '12');
    await _tap(tester, _key('session-timetable-room-Studio'));
    expect(_places(tester), '8');
    await _tap(tester, _key('session-timetable-room-Hall'));
    expect(_places(tester), '12');
    // twelve typed is the person's own number, though the form proposed the same
    await tester.enterText(_key('session-timetable-capacity'), '1');
    await tester.enterText(_key('session-timetable-capacity'), '12');
    await _tap(tester, _key('session-timetable-room-Studio'));
    expect(_places(tester), '12');
  });

  testWidgets('the places proposed for a room give way to those of a class that exists', (tester) async {
    await _open(tester, classes: ['Yoga', 'Pilates'], rooms: {'Studio': 8});
    await _tap(tester, find.text('New class'));
    expect(_places(tester), '8');
    await _tap(tester, find.text('Yoga'));
    expect(_places(tester), '12', reason: 'what the class usually takes');
  });

  testWidgets('one teacher and one room are chosen; of two each, none is', (tester) async {
    final timetable = await _open(tester, teachers: ['Mila'], rooms: {'Studio': 20});
    await _fill(tester);
    await _save(tester);
    final entry = timetable.requests.single.draft.entry;
    expect((entry.practitionerId, entry.roomId), ('Mila', 'Studio'));
  });

  testWidgets('of two teachers and two rooms the form asks for one', (tester) async {
    final timetable = await _open(tester, teachers: ['Mila', 'Ben'], rooms: {'Studio': 20, 'Hall': 20});
    await _fill(tester);
    await _save(tester);
    expect(timetable.requests, isEmpty);
    expect(find.text('Choose a room.'), findsOneWidget);
    expect(find.text('No room yet'), findsOneWidget);
  });

  for (final (what, scale, locale, words) in const [
    ('text twice as large', 2.0, Locale('en'), 'New class'),
    ('German', 1.0, Locale('de'), 'Neuer Kurs'),
  ]) {
    testWidgets('on a phone in $what nothing overflows, and it is saved', (tester) async {
      final timetable = await _open(tester, size: const Size(390, 844), textScale: scale, locale: locale);
      expect(find.text(words), findsOneWidget);
      await _fill(tester, price: locale.languageCode == 'de' ? '18,00' : '18.00');
      await _save(tester);
      final sent = timetable.requests.single.draft;
      expect(sent.made!.priceMinor, 1800);
      expect(sent.weekdays, {2});
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('while the app is filmed the person filling it in is not named', (tester) async {
    await _open(tester, filmed: true);
    expect(find.text('You'), findsOneWidget);
    expect(find.textContaining('You ('), findsNothing);
  });

  testWidgets('a teacher and a room taken elsewhere are said beside their fields', (tester) async {
    final timetable = await _open(tester);
    await _fill(tester);
    for (final (detail, field) in const [('room_taken', 'room'), ('practitioner_taken', 'practitioner')]) {
      timetable.next = PostgrestException(message: 'no', code: DkCode.dko02, details: detail);
      await _save(tester);
      expect(
        find.descendant(of: _key('session-timetable-$field-error'), matching: find.byType(Text)),
        findsOneWidget,
        reason: field,
      );
    }
    expect(find.text('Vinyasa flow'), findsOneWidget);
  });

  testWidgets('a class without a name or a price names both and sends nothing', (tester) async {
    final timetable = await _open(tester);
    await _save(tester);
    expect(timetable.requests, isEmpty);
    expect(find.text('Please answer this.'), findsWidgets);
  });

  testWidgets('a server that cannot do it says that nothing was saved, and the form stays', (tester) async {
    final timetable = await _open(tester)..firstClass = null;
    await _fill(tester);
    await _save(tester);
    expect(await timetable.entries('ws-1'), isEmpty);
    expect(find.text('Vinyasa flow'), findsOneWidget);
  });

  testWidgets('two days make two entries', (tester) async {
    final timetable = await _open(tester);
    await _fill(tester, days: [2, 4]);
    await _save(tester);
    expect([for (final entry in await timetable.entries('ws-1')) entry.weekday], [2, 4]);
  });

  testWidgets('a refusal is said beside its field, and what was typed is still there', (tester) async {
    final timetable = await _open(tester)
      ..next = const PostgrestException(message: 'no', code: DkCode.dko01, details: 'practitioner_name_missing');
    await _fill(tester);
    await _save(tester);
    expect(find.textContaining('Your account has no name yet'), findsWidgets);
    expect(find.text('Vinyasa flow'), findsOneWidget);
    await _save(tester);
    expect(await timetable.entries('ws-1'), hasLength(1));
  });

  testWidgets('after a lost answer the same request is sent again, after a change another one', (tester) async {
    final timetable = await _open(tester)..next = TimeoutException('lost');
    await _fill(tester);
    await _save(tester);
    timetable.next = TimeoutException('lost');
    await _save(tester);
    await tester.enterText(_key('session-timetable-class-name'), 'Yin');
    await _save(tester);
    final [first, again, changed] = [for (final request in timetable.requests) request.id];
    expect(again, first);
    expect(changed, isNot(first));
  });

  testWidgets('one day of a class and a teacher that exist is saved as an entry alone', (tester) async {
    final timetable = await _open(tester, classes: ['Yoga'], teachers: ['Mila'], rooms: {'Studio': 20});
    await tester.enterText(_key('session-timetable-duration'), '60');
    await _save(tester);
    expect(timetable.requests, isEmpty);
    expect(await timetable.entries('ws-1'), hasLength(1));
  });
}

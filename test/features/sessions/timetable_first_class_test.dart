// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The form of the first class: an empty studio puts a class, its teacher and its days on the timetable in one save.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/privacy/recording_providers.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
import 'package:deskilo/features/sessions/domain/first_class.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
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

Finder _key(String key) => find.byKey(ValueKey(key));

/// Taps [finder], brought to the middle of what scrolls.
Future<void> _tap(WidgetTester tester, Finder finder) async {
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
  List<String> rooms = const [],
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
  final timetable = _Timetable()
    ..makesClass = (workspaceId, draft) async {
      final made = draft.made;
      if (made == null) return (serviceId: draft.entry.serviceId, practitionerId: 'mila');
      final service = await money.commercialTerms.createService(workspaceId, name: made.name, priceCents: made.priceMinor);
      return (serviceId: service.id, practitionerId: 'mila');
    };
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          money: money,
          sessionTimetable: timetable,
          sessionResources: InMemorySessionResources(
            offered: (_, _) async => true,
            rooms: {
              'ws-1': [for (final room in rooms) SessionRoom(id: room, name: room, capacity: 20)],
            },
            practitioners: {
              'ws-1': [for (final name in teachers) SessionPractitioner(id: name, displayName: name, serviceIds: {...ids})],
            },
          ),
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

Future<void> _save(WidgetTester tester) async {
  await _tap(tester, _key('session-timetable-save'));
}

void main() {
  for (final size in const [Size(390, 844), Size(768, 1024), Size(1440, 1000)]) {
    testWidgets('an empty studio saves its first class from one form (${size.width.toInt()})', (tester) async {
      final timetable = await _open(tester, size: size);
      // three of the seven entries a person has: the name, the price and the day; the clock takes the rest
      await _fill(tester);
      final starts = _key('session-timetable-starts');
      await _tap(tester, starts);
      final typed = find.byIcon(Icons.keyboard_outlined);
      if (typed.evaluate().isNotEmpty) await tester.tap(typed);
      await tester.pumpAndSettle();
      final clock = find.descendant(of: find.byType(TimePickerDialog), matching: find.byType(TextField));
      final twelve = find.text('PM').evaluate().isNotEmpty;
      await tester.enterText(clock.first, twelve ? '6' : '18');
      await tester.enterText(clock.last, '30');
      if (twelve) await tester.tap(find.text('PM'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await _save(tester);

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

  testWidgets('one teacher and one room are chosen; of two each, none is', (tester) async {
    final timetable = await _open(tester, teachers: ['Mila'], rooms: ['Studio']);
    await _fill(tester);
    await _save(tester);
    final entry = timetable.requests.single.draft.entry;
    expect((entry.practitionerId, entry.roomId), ('Mila', 'Studio'));
  });

  testWidgets('of two teachers and two rooms the form asks for one', (tester) async {
    final timetable = await _open(tester, teachers: ['Mila', 'Ben'], rooms: ['Studio', 'Hall']);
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
      expect(timetable.requests.single.draft.made!.priceMinor, 1800);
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
    final timetable = await _open(tester)..makesClass = null;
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
    final timetable = await _open(tester, classes: ['Yoga'], teachers: ['Mila'], rooms: ['Studio']);
    await tester.enterText(_key('session-timetable-duration'), '60');
    await _save(tester);
    expect(timetable.requests, isEmpty);
    expect(await timetable.entries('ws-1'), hasLength(1));
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The timetable's sheet for a service offered as a course: its title, how many sessions and a price of its own are asked,
// checked beside their fields, saved with the entry and shown again; each rule of the server is said beside its field; and
// on a phone with the keyboard open the whole form is reached.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/codes/dk_code.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/money/domain/service_item.dart';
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

Finder _key(String k) => find.byKey(ValueKey('session-timetable-$k'));
Finder _text(String k) =>
    find.descendant(of: _key(k), matching: find.byType(EditableText));
String _written(WidgetTester tester, String k) =>
    tester.widget<EditableText>(_text(k)).controller.text;

Future<void> _tap(WidgetTester tester, String k) async {
  await Scrollable.ensureVisible(tester.element(_key(k)), alignment: 0.5);
  await tester.pumpAndSettle();
  await tester.tap(_key(k));
  await tester.pumpAndSettle();
}

/// A timetable whose next save is refused with [refusal], as the server raises it.
class _Refusing extends InMemorySessionTimetable {
  _Refusing({required super.today, required super.location, super.entries});

  PostgrestException? refusal;

  @override
  Future<TimetableSaved> saveEntry(
    String workspaceId,
    TimetableEntryDraft draft, {
    String? id,
    int? expectedRevision,
  }) {
    if (refusal case final e?) throw e;
    return super.saveEntry(
      workspaceId,
      draft,
      id: id,
      expectedRevision: expectedRevision,
    );
  }
}

/// The timetable's page of a studio that offers Breathing as a course at 90.00 and Yoga as a class, with [held], an entry
/// of the course, on it when given.
Future<(_Refusing, ({String course, String yoga}))> _pump(
  WidgetTester tester, {
  Size size = const Size(1440, 1000),
  TimetableCourse? held,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final money = DemoMoney();
  Future<String> service(String name, int price, ServiceOffer offer) async {
    final made = await money.commercialTerms.createService(
      'ws-1',
      name: name,
      priceCents: price,
      details: const ServiceDetails(durationMinutes: 60),
    );
    await money.commercialTerms.updateService(
      made.id,
      ServiceChange(
        session: ServiceSessionFacts(offeredAs: offer, usualCapacity: 8),
      ),
    );
    return made.id;
  }

  final ids = (
    course: await service('Breathing', 9000, ServiceOffer.course),
    yoga: await service('Yoga', 1500, ServiceOffer.klass),
  );
  final timetable = _Refusing(
    today: () => DateTime(2026, 3, 2),
    location: () => tz.UTC,
    entries: {
      'ws-1': [
        if (held != null)
          TimetableEntry(
            id: 'e1',
            serviceId: ids.course,
            practitionerId: 'ana',
            roomId: 'room-1',
            weekday: 2,
            startMinute: 1170,
            durationMinutes: 60,
            capacity: 8,
            validFrom: DateTime(2026, 3, 3),
            courseSeriesId: 'series-1',
            course: held,
          ),
      ],
    },
  )..isCourse = (_, id) async => id == ids.course;
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(
          // the day before the course begins
          clock: FixedClock(DateTime.utc(2026, 3, 2, 9)),
          money: money,
          sessionTimetable: timetable,
          sessionResources: InMemorySessionResources(
            offered: (_, _) async => true,
            rooms: {
              'ws-1': const [
                SessionRoom(id: 'room-1', name: 'Studio 1', capacity: 14),
              ],
            },
            practitioners: {
              'ws-1': [
                SessionPractitioner(
                  id: 'ana',
                  displayName: 'Ana',
                  serviceIds: {ids.course, ids.yoga},
                ),
              ],
            },
          ),
        ),
        enabledFeaturesSyncProvider.overrideWithValue(
          WorkspaceFeature.values.toSet(),
        ),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(
    GoRouter.of(tester.element(find.byType(Scaffold).first))
        .push('/sessions/timetable'),
  );
  await tester.pumpAndSettle();
  return (timetable, ids);
}

/// Opens the sheet of a new entry and chooses the course, Ana and the room.
Future<void> _new(WidgetTester tester, String course) async {
  await pressBoardTool(tester, 'new');
  await _tap(tester, 'service-$course');
  await _tap(tester, 'practitioner-ana');
  await _tap(tester, 'room-room-1');
}

void main() {
  testWidgets(
    'a course is put on the timetable with its title and its sessions, at the price of its service',
    (tester) async {
      final (timetable, ids) = await _pump(tester);
      await pressBoardTool(tester, 'new');
      await _tap(tester, 'service-${ids.yoga}');
      expect(
        _key('course-title'),
        findsNothing,
        reason: 'a class asks for none of it',
      );
      await _tap(tester, 'service-${ids.course}');
      expect(
        find.textContaining('90.00'),
        findsOneWidget,
        reason: 'the helper names what an empty price stands for',
      );
      await _tap(tester, 'practitioner-ana');
      await _tap(tester, 'room-room-1');
      await _tap(tester, 'day-2');
      await tester.enterText(_text('course-title'), '  Breathing in winter ');
      await tester.enterText(_text('course-occurrences'), '6');
      await _tap(tester, 'save');

      final entry = (await timetable.entries('ws-1')).single;
      expect(entry.course!.title, 'Breathing in winter');
      expect(entry.course!.occurrences, 6);
      expect(entry.course!.priceMinor, isNull);
      expect(entry.courseSeriesId, isNotNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'what is missing is named beside its field, and nothing is saved',
    (tester) async {
      final (timetable, ids) = await _pump(tester);
      await _new(tester, ids.course);
      await tester.enterText(_text('course-occurrences'), '201');
      await tester.enterText(_text('course-price'), 'a lot');
      await _tap(tester, 'save');
      expect(
        find.descendant(
          of: _key('course-title'),
          matching: find.text('Give the course a title.'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: _key('course-occurrences'),
          matching: find.text('A course has from 1 to 200 sessions.'),
        ),
        findsOneWidget,
      );
      expect(await timetable.entries('ws-1'), isEmpty);
    },
  );

  testWidgets(
    'an entry of a course shows what it has, and its own price is changed and taken back',
    (tester) async {
      final (timetable, _) = await _pump(
        tester,
        // the whole day in sight, to half past eight in the evening
        size: const Size(1440, 1300),
        held: const TimetableCourse(
          title: 'Breathing in winter',
          occurrences: 6,
          priceMinor: 7500,
        ),
      );
      await tester.tap(boardItem('e1'));
      await tester.pumpAndSettle();
      expect(_written(tester, 'course-title'), 'Breathing in winter');
      expect(_written(tester, 'course-occurrences'), '6');
      expect(_written(tester, 'course-price'), startsWith('75'));
      await tester.enterText(_text('course-occurrences'), '8');
      await tester.enterText(_text('course-price'), '');
      await _tap(tester, 'save');
      final entry = (await timetable.entries('ws-1')).single;
      expect(
        (
          entry.courseSeriesId,
          entry.course!.occurrences,
          entry.course!.priceMinor,
        ),
        ('series-1', 8, null),
      );
    },
  );

  testWidgets(
    'each refusal of the server is said beside its field, and any other in its words',
    (tester) async {
      final (timetable, ids) = await _pump(tester);
      await _new(tester, ids.course);
      await tester.enterText(_text('course-title'), 'Breathing');
      await tester.enterText(_text('course-occurrences'), '6');
      for (final (detail, hint, field, words) in [
        (
          'course_title',
          null,
          'course-title',
          'A course has a title of at most 120 characters.',
        ),
        (
          'course_occurrences',
          null,
          'course-occurrences',
          'A course has from 1 to 200 sessions.',
        ),
        (
          'course_occurrences_held',
          '7',
          'course-occurrences',
          '7 sessions were held or are booked already: the course has at least as many.',
        ),
        (
          'course_price',
          null,
          'course-price',
          'Write the price as an amount, or leave it empty.',
        ),
        (
          'course_malformed',
          null,
          null,
          'The course could not be read. Open the form again.',
        ),
        (
          'course_not_offered',
          null,
          null,
          'This service is not offered as a course.',
        ),
        (
          'course_series_unknown',
          null,
          null,
          'This service has no such course. Read the timetable again.',
        ),
        (
          'course_series_required',
          null,
          null,
          'A course needs its title and its number of sessions.',
        ),
      ]) {
        timetable.refusal = PostgrestException(
          message: 'refused',
          code: DkCode.dko01,
          details: detail,
          hint: hint,
        );
        await _tap(tester, 'save');
        final said = find.text(words);
        expect(
          field == null
              ? said
              : find.descendant(of: _key(field), matching: said),
          findsOneWidget,
          reason: detail,
        );
      }
      timetable.refusal = null;
      await _tap(tester, 'save');
      expect(
        (await timetable.entries('ws-1')).single.course!.title,
        'Breathing',
        reason: 'nothing written was lost',
      );
    },
  );

  testWidgets(
    'at 390 with the keyboard open every field of the course is reached and it is saved',
    (tester) async {
      final (timetable, ids) = await _pump(tester, size: const Size(390, 844));
      await _new(tester, ids.course);
      tester.view.viewInsets = const FakeViewPadding(bottom: 336);
      await tester.pumpAndSettle();
      for (final (field, value) in [
        ('course-title', 'Breathing'),
        ('course-occurrences', '6'),
        ('course-price', '75'),
      ]) {
        await Scrollable.ensureVisible(
          tester.element(_key(field)),
          alignment: 0.5,
        );
        await tester.pumpAndSettle();
        expect(
          tester.getRect(_key(field)).bottom,
          lessThanOrEqualTo(844 - 336),
          reason: '$field above the keyboard',
        );
        await tester.enterText(_text(field), value);
      }
      tester.view.resetViewInsets();
      await _tap(tester, 'save');
      expect((await timetable.entries('ws-1')).single.course!.priceMinor, 7500);
      expect(tester.takeException(), isNull);
    },
  );

  test('in memory a course keeps the rules of the server', () async {
    final timetable = InMemorySessionTimetable(
      today: () => DateTime(2026, 3, 2),
      location: () => tz.UTC,
    )..isCourse = (_, id) async => id == 'course';
    TimetableEntryDraft draft(
      String service, {
      TimetableCourse? course,
      String? series,
    }) => TimetableEntryDraft(
      serviceId: service,
      practitionerId: 'ana',
      weekday: 2,
      startMinute: 600,
      durationMinutes: 60,
      capacity: 8,
      validFrom: DateTime(2026, 3, 3),
      course: course,
      courseSeriesId: series,
    );
    const six = TimetableCourse(title: 'Breathing', occurrences: 6);
    Matcher refused(String detail) => throwsA(
      isA<PostgrestException>().having((e) => e.details, 'details', detail),
    );

    await expectLater(
      timetable.saveEntry('ws', draft('course')),
      refused('course_series_required'),
    );
    await expectLater(
      timetable.saveEntry('ws', draft('yoga', course: six)),
      refused('course_not_offered'),
    );
    await expectLater(
      timetable.saveEntry('ws', draft('course', course: six, series: 'x')),
      refused('course_series_unknown'),
    );
    final saved = await timetable.saveEntry('ws', draft('course', course: six));
    expect(saved.made, 6, reason: 'a course makes as many sessions as it has');

    timetable.booked[saved.entryId] = {
      for (var week = 0; week < 4; week++) DateTime(2026, 3, 3 + 7 * week),
    };
    await expectLater(
      timetable.saveEntry(
        'ws',
        draft(
          'course',
          course: const TimetableCourse(title: 'Breathing', occurrences: 3),
        ),
        id: saved.entryId,
        expectedRevision: 1,
      ),
      throwsA(
        isA<PostgrestException>().having(
          (e) => (e.details, e.hint),
          'details',
          ('course_occurrences_held', '4'),
        ),
      ),
    );
    final entry = (await timetable.entries('ws')).single;
    await timetable.saveEntry(
      'ws',
      entry.draft.retiredAs(retired: true),
      id: entry.id,
      expectedRevision: 1,
    );
    expect(
      (await timetable.entries('ws')).single.course!.title,
      'Breathing',
      reason: 'retired, it keeps its course',
    );
  });
}

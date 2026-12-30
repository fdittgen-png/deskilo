// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The projects and the classes led on the person's own calendar: an all-day item stands above the hours of its own day
// whatever clock its business keeps, a project has its chip and opens in its business, a class says whether the person
// teaches or organises it, and the file and the Demo say the same.
import 'dart:convert';
import 'dart:ui' show Tristate;

import 'package:deskilo/app/me_dates_wiring.dart';
import 'package:deskilo/core/calendar/class_role.dart';
import 'package:deskilo/core/demo/demo_clock.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/demo/demo_persona.dart';
import 'package:deskilo/core/demo/demo_scope.dart';
import 'package:deskilo/core/demo/demo_space_ids.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/me/data/supabase_me_calendar_repository.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/presentation/me_calendar_screen.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:deskilo/features/projects/domain/project.dart';
import 'package:deskilo_money_kernel/deskilo_money_kernel.dart' show ExactDecimal;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' show Response;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../helpers/board_finders.dart';
import '../../helpers/demo_classes.dart';
import '../../helpers/pump_app.dart';

/// A phone held upright, and a desktop window.
const _phone = Size(420, 1400);
const _desk = Size(1440, 900);

/// Wednesday 13 May 2026, 08:00.
final _now = DateTime(2026, 5, 13, 8);

/// A date of the project "Fair" of the Studio: at [at], or all day on [day] whose midnight there is [at].
MeCalendarItem _project(String key, String title, MeProjectDate date, DateTime at, {DateTime? day, DateTime? until}) =>
    MeCalendarItem(
      kind: MeCalendarKind.project,
      id: 'p-1',
      businessId: 'ws-1',
      business: 'Studio',
      member: true,
      at: at,
      until: until,
      day: day,
      title: title,
      state: date.wire,
      key: 'project:$key',
    );

/// A class the person leads as [role].
MeCalendarItem _class(String id, String title, ClassRole role, DateTime at) => MeCalendarItem(
  kind: MeCalendarKind.teaching,
  id: id,
  businessId: 'ws-2',
  business: 'Loft',
  member: true,
  at: at,
  until: at.add(const Duration(hours: 1)),
  title: title,
  role: role,
  key: 'teaching:$id',
);

// the business's midnight falls late the evening before on the person's clock, and still the day is the 13th
final _first = _project('p-1:first', 'Fair', MeProjectDate.first, DateTime(2026, 5, 12, 18), day: DateTime(2026, 5, 13));
final _posters = _project('e-2', 'Posters', MeProjectDate.entry, DateTime(2026, 5, 13, 18), day: DateTime(2026, 5, 13));
final _kickOff = _project('e-1', 'Kick-off', MeProjectDate.entry, DateTime(2026, 5, 13, 7), until: DateTime(2026, 5, 13, 8));
final _yoga = _class('s-1', 'Yoga', ClassRole.teacher, DateTime(2026, 5, 13, 9));
final _retreat = _class('s-2', 'Retreat', ClassRole.organiser, DateTime(2026, 5, 13, 11));
final _sundayBefore = _project('p-2:last', 'Old fair', MeProjectDate.last, DateTime(2026, 5, 11, 1), day: DateTime(2026, 5, 10));

/// The server's calendar over fixed items: one page of [limit] at a time in the order of (at, key), as me_calendar_page.
class _Calendar implements MeCalendarRepository {
  _Calendar(this.items, {this.pageSize});

  final List<MeCalendarItem> items;
  final int? pageSize;

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async {
    final rest = [
      for (final i in items)
        if (after == null || i.at.isAfter(after.at) || (i.at == after.at && i.key.compareTo(after.key) > 0)) i,
    ]..sort((a, b) => a.at != b.at ? a.at.compareTo(b.at) : a.key.compareTo(b.key));
    final size = pageSize ?? limit;
    if (rest.length <= size) return MeCalendarPage(rest);
    final page = rest.take(size).toList();
    return MeCalendarPage(page, next: (at: page.last.at, key: page.last.key));
  }
}

final _all = [_yoga, _kickOff, _posters, _retreat, _first, _sundayBefore];

/// Shows the calendar in a window of [size]; answers the records opened, by kind and id. A file saved lands in [saved].
Future<List<String>> _pump(WidgetTester tester, Size size, {Map<String, Uint8List>? saved}) async {
  final opened = <String>[];
  await pumpApp(
    tester,
    null,
    router: GoRouter(
      initialLocation: '/me/calendar',
      routes: [
        GoRoute(
          path: '/me/calendar',
          builder: (_, _) => MeCalendarScreen(
            openBusiness: (_, _, _) async {},
            openRecord: (_, _, item) async => opened.add('${item.kind.wire} ${item.id} in ${item.businessId}'),
          ),
        ),
      ],
    ),
    size: size,
    overrides: [
      clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
      meCalendarRepositoryProvider.overrideWithValue(_Calendar(_all)),
      fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
      typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
        saved?[fileName] = bytes;
        return SavedFile(fileName);
      }),
    ],
  );
  await tester.pumpAndSettle();
  return opened;
}

Finder _entry(MeCalendarItem i) => boardEntry(i.title);

void main() {
  test('all-day items come first on their own day, page by page, and a day outside the period is left out', () async {
    for (final size in [1, 2, 200]) {
      final read = await readMeCalendar(_Calendar(_all, pageSize: size), DateTime(2026, 5, 11), DateTime(2026, 5, 18));
      expect([for (final i in read) i.title], ['Fair', 'Posters', 'Kick-off', 'Yoga', 'Retreat'], reason: 'pages of $size');
    }
  });

  test('the server\'s answer is read as written: the day of an all-day item, the role, and a role nobody knows', () async {
    Map<String, Object?> row(String key, Map<String, Object?> more) => {
      'kind': 'teaching', 'id': 'x', 'business_id': 'ws-1', 'business': 'Studio', 'member': true, 'at': '2026-05-12T22:00:00Z',
      'title': 'T', 'state': 'scheduled', 'key': key, 'day': '2026-05-13', ...more,
    };
    final client = SupabaseClient(
      'http://localhost',
      'key',
      httpClient: MockClient((request) async => Response(
        jsonEncode({
          'items': [
            row('a', {'kind': 'project', 'state': 'last', 'all_day': true}),
            row('b', {'all_day': false, 'role': 'organiser'}),
            row('c', {'role': 'guest'}),
          ],
          'next': null,
        }),
        200,
        headers: {'content-type': 'application/json'},
        request: request,
      )),
    );
    addTearDown(client.dispose);
    final items = (await SupabaseMeCalendarRepository(client).page(DateTime(2026, 5, 11), DateTime(2026, 5, 18))).items;
    expect(items[0].day, DateTime(2026, 5, 13), reason: 'the day as written, on any clock');
    expect(items[0].projectDate, MeProjectDate.last);
    expect((items[1].allDay, items[1].role), (false, ClassRole.organiser));
    expect((items[2].allDay, items[2].role), (false, null), reason: 'an answer without the new keys is read too');
  });

  testWidgets('the calendar file writes an all-day item as its own date', (tester) async {
    final saved = <String, Uint8List>{};
    await _pump(tester, _phone, saved: saved);
    await press(tester, find.byKey(const ValueKey('me-calendar-more')));
    await press(tester, find.byKey(const ValueKey('me-calendar-download')));
    final text = utf8.decode(saved.values.single);
    expect(text, contains('DTSTART;VALUE=DATE:20260513'));
    expect(text, contains('DTEND;VALUE=DATE:20260514'));
    expect('VALUE=DATE'.allMatches(text).length, 4, reason: 'two all day; work and classes at an hour keep their hour');
  });

  testWidgets('on the phone the all-day items stand above the hours of the day, and each says what it is', (tester) async {
    await _pump(tester, _phone);
    final tops = [for (final i in [_kickOff, _yoga, _retreat]) tester.getTopLeft(_entry(i)).dy];
    expect(tops, [...tops]..sort());
    for (final allDay in [_first, _posters]) {
      expect(tester.getTopLeft(_entry(allDay)).dy, lessThan(tops.first));
    }
    expect(boardEntryWords(tester, 'Posters'), allOf(contains('All day'), contains('Studio, Project')));
    expect(boardEntryWords(tester, 'Fair'), contains('First day, Studio, Project'));
    expect(boardEntryWords(tester, 'Yoga'), contains('Loft, Class you teach'));
    expect(boardEntryWords(tester, 'Retreat'), contains('Loft, Class you organise'));
    expect(_entry(_sundayBefore), findsNothing);
  });

  for (final size in [_phone, _desk]) {
    testWidgets('the project chip leaves the projects, and no other chip does, at $size', (tester) async {
      await _pump(tester, size);
      await tester.ensureVisible(find.byKey(const ValueKey('me-calendar-group-projects')));
      await tester.tap(find.byKey(const ValueKey('me-calendar-group-projects')));
      await tester.pumpAndSettle();
      expect(_entry(_first), findsWidgets);
      expect(_entry(_kickOff), findsWidgets);
      expect(_entry(_yoga), findsNothing);
      await tester.ensureVisible(find.byKey(const ValueKey('me-calendar-group-bookings')));
      await tester.tap(find.byKey(const ValueKey('me-calendar-group-bookings')));
      await tester.pumpAndSettle();
      expect(_entry(_first), findsNothing);
      expect(_entry(_yoga), findsWidgets);
    });

    testWidgets('an all-day item is read out with its day and opens its project, at $size', (tester) async {
      final opened = await _pump(tester, size);
      expect(boardEntryWords(tester, 'Fair'), matches(RegExp('May 13.*First day, Studio, Project')));
      await tester.tap(_entry(_first).first);
      await tester.pumpAndSettle();
      expect(find.textContaining(', First day'), findsOneWidget, reason: 'the details say the day, not an hour');
      await tester.tap(find.byKey(const ValueKey('me-calendar-peek-open')));
      await tester.pumpAndSettle();
      expect(opened, ['project p-1 in ws-1']);
    });
  }

  testWidgets('the keyboard reaches an all-day item on the desk and opens it', (tester) async {
    await _pump(tester, _desk);
    // one stop of Tab for what stands above the hours: it begins at the first of its entries
    for (var n = 0; n < 40 && tester.getSemantics(_entry(_first).first).flagsCollection.isFocused != Tristate.isTrue; n++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
    }
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await tester.pumpAndSettle();
    final details = find.byKey(const ValueKey('me-calendar-peek'));
    expect(find.descendant(of: details, matching: find.text('Fair')), findsOneWidget);
  });

  test('a project book gives its work and its two days, by title, and an open-ended one its first day', () {
    final book = ProjectBook(
      projects: const [
        Project(id: 'p-1', title: 'Fair', category: 'Design', customer: 'c-1', starts: '2026-05-13', ends: '2026-05-15'),
        Project(id: 'p-2', title: 'Audit', category: 'Design', customer: 'c-1', starts: '2026-05-14'),
      ],
      entries: [
        ProjectEntry(
          id: 'e-2',
          project: 'p-1',
          kind: ProjectKind.sale,
          label: 'Posters',
          day: '2026-05-14',
          minutes: 1,
          sell: ExactDecimal.parse('120'),
        ),
      ],
    );
    final items = meProjectItems(book, 'ws-1', 'Studio', DateTime(2026, 5, 11), DateTime(2026, 5, 18));
    expect(
      {for (final i in items) i.key: '${i.id} ${i.title} ${i.state} ${i.day?.day}'},
      {
        'project:e-2': 'p-1 Posters entry 14',
        'project:p-1:first': 'p-1 Fair first 13',
        'project:p-1:last': 'p-1 Fair last 15',
        'project:p-2:first': 'p-2 Audit first 14',
      },
    );
    expect(items.every((i) => i.amountMinor == null && i.number == null), isTrue);
  });

  test('a person on the team is no date', () {
    ProjectEntry on(ProjectKind kind) => ProjectEntry(
      id: kind.name,
      project: 'p-1',
      kind: kind,
      label: kind.name,
      day: '2026-05-14',
      minutes: 60,
      doer: (member: 'm-2'),
    );
    final book = ProjectBook(entries: [on(ProjectKind.partner), on(ProjectKind.event)]);
    final items = meProjectItems(book, 'ws-1', 'Studio', DateTime(2026, 5, 11), DateTime(2026, 5, 18));
    expect([for (final i in items) i.key], ['project:event']);
  });

  test('in the Demo Bruno finds the projects of the business he owns, and Ada, who has no part in it, only her own', () async {
    Future<List<MeCalendarItem>> read(DemoPersona persona) async {
      final fixture = DemoFixture.build()..becomePersona(persona);
      final container = ProviderContainer(overrides: demoOverrides(fixture));
      addTearDown(container.dispose);
      final now = container.read(clockProvider).now();
      final items = await readMeCalendar(
        container.read(meCalendarRepositoryProvider),
        now.subtract(const Duration(days: 30)),
        now.add(const Duration(days: 30)),
      );
      return [for (final i in items) if (i.kind == MeCalendarKind.project) i];
    }

    final found = await read(DemoPersona.member);
    expect({for (final i in found) i.projectDate}, containsAll([MeProjectDate.first, MeProjectDate.entry]));
    expect(found.map((i) => i.title), contains('Vineyard website'));
    expect({for (final i in await read(DemoPersona.owner)) i.title}, everyElement(isNot(contains('Vineyard'))));
    expect({for (final i in await read(DemoPersona.owner)) i.title}, contains('Open house'), reason: 'the project she leads');
  });

  test('in the Demo Ada finds the class she organises beside its two teachers, by the id its roster has', () async {
    final container = ProviderContainer(overrides: demoOverrides(DemoFixture.build()..becomePersona(DemoPersona.owner)));
    addTearDown(container.dispose);
    final now = container.read(clockProvider).now();
    final items = await readMeCalendar(
      container.read(meCalendarRepositoryProvider),
      now.subtract(const Duration(days: 30)),
      now.add(const Duration(days: 30)),
    );
    final led = items.where((i) => i.kind == MeCalendarKind.teaching && i.id == demoStudioLedClassId(demoDateOf(demoSeedNow))).single;
    expect((led.id, led.businessId, led.role), (demoStudioLedClassId(demoDateOf(demoSeedNow)), demoStudioSpaceId, ClassRole.organiser));
    expect((led.title, led.business), ('Pilates Mat', 'Studio Brighton'));
  });
}

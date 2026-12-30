// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person asked for and what was decided on it, on their own calendar: said in words and never in the server's codes,
// in five languages, on the board and in the detail; there when the calendar is narrowed to it, and not before; never in the
// calendar file; and in the Demo in the same shape.
import 'dart:convert';
import 'dart:typed_data';

import 'package:deskilo/core/demo/data/demo_me_calendar.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/me/data/supabase_me_calendar_repository.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/presentation/me_calendar_item_peek.dart';
import 'package:deskilo/features/me/presentation/me_calendar_screen.dart';
import 'package:deskilo/features/me/presentation/me_calendar_style.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' show Response;
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show SupabaseClient;

import '../../helpers/board_finders.dart';
import '../../helpers/pump_app.dart';

/// Wednesday 13 May 2026, 08:00.
final _now = DateTime(2026, 5, 13, 8);

/// A request or a decision about [about], as the server answers it: without a title.
MeCalendarItem _asked(String id, EventType? about, {String state = 'confirmed', DateTime? at, String title = ''}) => MeCalendarItem(
  kind: state == 'pending' ? MeCalendarKind.request : MeCalendarKind.decision,
  id: id,
  businessId: 'ws-1',
  business: 'Atelier du Marché',
  member: true,
  at: at ?? DateTime(2026, 5, 13, 9),
  title: title,
  state: state,
  about: about,
  key: 'decision:$id',
);

/// A booking of the place called [place] on the [day]th of May.
MeCalendarItem _booking(String place, int day) => MeCalendarItem(
  kind: MeCalendarKind.booking,
  id: place,
  businessId: 'ws-1',
  business: 'Atelier du Marché',
  member: true,
  at: DateTime(2026, 5, day, 9),
  until: DateTime(2026, 5, day, 17),
  title: place,
  state: 'reserved',
  key: 'booking:$place',
);

/// The calendar that holds [items].
class _Calendar implements MeCalendarRepository {
  const _Calendar(this.items);

  final List<MeCalendarItem> items;

  @override
  Future<MeCalendarPage> page(DateTime from, DateTime to, {MeCalendarCursor? after, int limit = 200}) async =>
      MeCalendarPage([for (final i in items) if (!i.at.isBefore(from) && i.at.isBefore(to)) i]);
}

/// Shows the calendar of a person whose dates are [items].
/// A file saved lands in [saved].
Future<void> _pump(
  WidgetTester tester,
  List<MeCalendarItem> items, {
  Size size = const Size(1440, 900),
  Locale locale = const Locale('en'),
  Map<String, Uint8List>? saved,
}) async {
  await pumpApp(
    tester,
    MeCalendarScreen(openBusiness: (_, _, _) async {}),
    size: size,
    locale: locale,
    overrides: [
      clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
      meCalendarRepositoryProvider.overrideWithValue(_Calendar(items)),
      fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
      typedFileSaverProvider.overrideWithValue(({required bytes, required fileName}) async {
        saved?[fileName] = bytes;
        return SavedFile(fileName);
      }),
    ],
  );
  await tester.pumpAndSettle();
}

/// Narrows the calendar to alerts and messages.
Future<void> _narrow(WidgetTester tester) async {
  final chip = find.byKey(const ValueKey('me-calendar-group-activity'));
  await tester.ensureVisible(chip);
  await press(tester, chip);
}

void main() {
  final code = RegExp('[a-z]+_[a-z]+|[a-z]+[.][a-z]+');

  test('every type of event is called by its words in five languages, an unknown one by its kind', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      for (final type in EventType.values) {
        for (final state in ['pending', 'confirmed', 'rejected', 'expired', 'withdrawn', 'applied']) {
          final item = _asked('e', type, state: state, title: '${type.dbName}.created'), said = meCalendarTitleOf(l10n, item);
          expect(said, isNot(matches(code)), reason: '$locale ${type.name} $state');
          if (type == EventType.unknown) {
            expect(said, meCalendarItemKind(l10n, item));
          } else {
            expect(said, isNot(contains(l10n.eventTypeUnknown)), reason: '$locale ${type.name}');
          }
        }
      }
    }
  });

  test('how a request stands is said; without what it is about it is a request or a decision', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    String said(EventType? about, String state) => meCalendarTitleOf(l10n, _asked('e', about, state: state));
    expect(
      [for (final s in ['pending', 'confirmed', 'rejected', 'expired', 'withdrawn', 'applied']) said(EventType.expense, s)],
      ['Expense · waiting', 'Expense · accepted', 'Expense · refused', 'Expense · expired', 'Expense · withdrawn', 'Expense'],
    );
    expect([said(null, 'confirmed'), said(null, 'pending')], ['Decision', 'Request waiting']);
  });

  test('the server says what a date is about; a type a newer server writes is unknown', () async {
    Map<String, Object?> row(String kind, Object? about) => {
      'kind': kind, 'id': kind, 'business_id': 'ws-1', 'business': 'Atelier', 'member': true, 'at': '2026-05-13T09:00:00Z',
      'title': '', 'state': 'confirmed', 'key': '$kind:1', 'about': about,
    };
    final answer = {
      'items': [
        row('decision', {'type': 'expense', 'action': 'submitted'}),
        row('request', {'type': 'moon_landing', 'action': 'created'}),
        row('booking', null),
      ],
      'next': null,
    };
    final client = SupabaseClient(
      'http://localhost',
      'anon',
      httpClient: MockClient(
        (request) async => Response(jsonEncode(answer), 200, headers: {'content-type': 'application/json'}, request: request),
      ),
    );
    addTearDown(client.dispose);
    final page = await SupabaseMeCalendarRepository(client).page(DateTime(2026, 5), DateTime(2026, 6));
    expect([for (final i in page.items) i.about], [EventType.expense, EventType.unknown, null]);
  });

  final month = [
    _booking('Desk 4', 12),
    _booking('Desk 5', 14),
    for (var n = 0; n < 30; n++) _asked('d$n', EventType.reservation, at: DateTime(2026, 5, 1 + n, 10)),
  ];

  testWidgets('a month with thirty decisions shows its two bookings; narrowed to activity it shows the thirty', (tester) async {
    List<String> shown() => [
      for (final i in meCalendarShown(month, null, null)) i.title,
    ];
    expect(shown(), ['Desk 4', 'Desk 5']);
    expect(meCalendarShown(month, null, MeCalendarFilter.activity), hasLength(30));
    expect(meCalendarShown(month, 'ws-1', null), hasLength(2), reason: 'a business alone does not bring them');

    await _pump(tester, month);
    await press(tester, find.text('Month'));
    expect(boardEntry('Desk 4'), findsOneWidget);
    expect(boardEntry('Desk 5'), findsOneWidget);
    expect(boardEntry('Reservation · accepted'), findsNothing);
    await _narrow(tester);
    expect(boardEntry('Reservation · accepted'), findsNWidgets(30));
    expect(boardEntry('Desk 4'), findsNothing);
    await _narrow(tester);
    expect(boardEntry('Reservation · accepted'), findsNothing, reason: 'the choice taken back');
  });

  testWidgets('a calendar file saved while narrowed to activity holds the meeting and no decision', (tester) async {
    final saved = <String, Uint8List>{};
    final meeting = MeCalendarItem(
      kind: MeCalendarKind.meeting, id: 'm', businessId: '', business: '', member: true, at: DateTime(2026, 5, 13, 11),
      until: DateTime(2026, 5, 13, 12), title: 'Lunch', state: 'organiser', key: 'meeting:m',
    );
    await _pump(tester, [meeting, _asked('d', EventType.expense)], saved: saved);
    await _narrow(tester);
    expect(boardEntry('Expense · accepted'), findsOneWidget);
    await press(tester, find.byKey(const ValueKey('me-calendar-more')));
    await press(tester, find.byKey(const ValueKey('me-calendar-download')));
    final text = utf8.decode(saved.values.single);
    expect('BEGIN:VEVENT'.allMatches(text), hasLength(1));
    expect(text, contains('SUMMARY:Lunch'));
  });

  testWidgets('the chip says in its help line what it adds', (tester) async {
    await _pump(tester, month);
    expect(find.byTooltip('Also shows your requests and the decisions on them'), findsOneWidget);
  });

  for (final size in [const Size(390, 844), const Size(768, 1024), const Size(1440, 900)]) {
    testWidgets('board and detail say it in words, in German, at ${size.width.round()}', (tester) async {
      await _pump(tester, [_asked('d', EventType.memberStatusChange, state: 'rejected')], size: size, locale: const Locale('de'));
      await _narrow(tester);
      final said = meCalendarTitleOf(lookupAppLocalizations(const Locale('de')), _asked('d', EventType.memberStatusChange, state: 'rejected'));
      expect(said, endsWith(' · abgelehnt'));
      await press(tester, boardEntry(said).first);
      expect(find.descendant(of: find.byType(MeCalendarItemPeek), matching: find.text(said)), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  test('the Demo answers in the same shape', () async {
    final fixture = DemoFixture.build();
    final read = await readMeCalendar(
      DemoMeCalendarRepository(fixture, fixture.stores.home.billingAccess),
      DateTime(2026, 2),
      DateTime(2026, 6),
    );
    final asked = [for (final i in read) if (i.kind.onRequest) i];
    expect(asked, isNotEmpty);
    expect(asked.every((i) => i.title.isEmpty && i.about != null && i.about != EventType.unknown), isTrue);
    expect({for (final i in asked) i.kind}, {MeCalendarKind.request, MeCalendarKind.decision});
  });
}

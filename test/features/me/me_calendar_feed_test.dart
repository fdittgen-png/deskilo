// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4735 M2 -- the person's calendar elsewhere. The dates on screen save as one calendar file, every date in full, a
// date without an end as a whole day, each with the UID the feed gives it. The address another calendar subscribes to
// shows the busy times until the person asks for every date in full; it is shown once, as a webcal address to copy; a
// new one replaces it; it can be removed. Without a server (the Demo) the sheet says there is no address to copy.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:deskilo/core/calendar/calendar_uid.dart';
import 'package:deskilo/core/demo/data/demo_me_calendar_feed.dart';
import 'package:deskilo/core/files/file_saver.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/board/board_zones.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/domain/me_calendar_feed.dart';
import 'package:deskilo/features/me/presentation/me_calendar_board.dart';
import 'package:deskilo/features/me/presentation/me_calendar_feed_sheet.dart';
import 'package:deskilo/features/me/presentation/me_calendar_screen.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:schedule_board/schedule_board.dart';

import '../../helpers/board_finders.dart';
import '../../helpers/pump_app.dart';

final _now = DateTime(2026, 5, 13, 8);

MeCalendarItem _item(
  String id,
  MeCalendarKind kind,
  DateTime at, {
  DateTime? until,
  String title = '',
}) => MeCalendarItem(
  kind: kind,
  id: id,
  businessId: 'ws-1',
  business: 'Atelier du Marché',
  member: true,
  at: at,
  until: until,
  title: title,
  key: '${kind.wire}:$id',
);

final _items = [
  _item(
    'b1',
    MeCalendarKind.booking,
    DateTime.utc(2026, 5, 13, 7),
    until: DateTime.utc(2026, 5, 13, 15),
    title: 'Desk 4',
  ),
  _item(
    'i1',
    MeCalendarKind.invoiceDue,
    DateTime(2026, 5, 20),
    title: 'Rent, May',
  ),
];

class _Calendar implements MeCalendarRepository {
  @override
  Future<MeCalendarPage> page(
    DateTime from,
    DateTime to, {
    MeCalendarCursor? after,
    int limit = 200,
  }) async => MeCalendarPage(_items);
}

Future<DemoMeCalendarFeedRepository> _sheet(
  WidgetTester tester, {
  String backend = 'https://abc.supabase.co',
}) async {
  final repo = DemoMeCalendarFeedRepository();
  await pumpApp(
    tester,
    const Material(child: MeCalendarFeedSheet()),
    overrides: [
      meCalendarFeedRepositoryProvider.overrideWithValue(repo),
      meCalendarFeedBackendProvider.overrideWithValue(backend),
    ],
  );
  await tester.pumpAndSettle();
  return repo;
}

/// The change reaches the store, then the sheet reads it again.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump();
}

String _address(WidgetTester tester) => tester
    .widget<SelectableText>(
      find.byKey(const ValueKey('me-calendar-feed-address')),
    )
    .data!;

void main() {
  test('the dates as one file: in full, a date without an end as a whole day, each with the feed\'s UID', () {
    final l10n = lookupAppLocalizations(const Locale('en'));
    const format = AppFormat(locale: 'en_US', currencyCode: 'EUR', timeZoneMode: TimeZoneMode.device);
    final text = writeICalendar(
      eventsOf(
        [for (final item in _items) meBoardItem(l10n, format, item)],
        days: DayRange(Day.of(2026, 5, 1), Day.of(2026, 5, 31)),
        zone: const PersonalZone(),
        uid: (item) => meCalendarUid(item.data),
      ),
      productId: calendarProductId,
      stamp: _now,
    );
    expect(
      text,
      startsWith(
        'BEGIN:VCALENDAR\r\nVERSION:2.0\r\nPRODID:-//DesKilo//Calendar//EN\r\n',
      ),
    );
    expect(
      text,
      contains(
        'DTSTART:20260513T070000Z\r\nDTEND:20260513T150000Z\r\nSUMMARY:Desk 4\r\n',
      ),
    );
    expect(
      text,
      contains(
        'DTSTART;VALUE=DATE:20260520\r\nDTEND;VALUE=DATE:20260521\r\nSUMMARY:Rent\\, May\r\n',
      ),
    );
    expect('BEGIN:VEVENT'.allMatches(text), hasLength(2));
    expect(
      meCalendarUid(_items.first),
      '${sha256.convert(utf8.encode('deskilo-me|booking:b1'))}@deskilo.app',
      reason: 'the UID me_calendar_feed_read_v1 gives the same date',
    );
    expect(text.replaceAll('\r\n ', ''), contains('UID:${meCalendarUid(_items.first)}\r\n'));
  });

  test('the address: https at the function, webcal for the clients; none without a server or a token', () {
    final uri = meCalendarFeedUri('https://abc.supabase.co/', 'f' * 64)!;
    expect(
      uri.toString(),
      'https://abc.supabase.co/functions/v1/me-calendar-feed/${'f' * 64}.ics',
    );
    expect(
      meCalendarWebcalUri(uri).toString(),
      startsWith('webcal://abc.supabase.co/'),
    );
    expect(meCalendarFeedUri('', 'f' * 64), isNull);
    expect(meCalendarFeedUri('https://abc.supabase.co', null), isNull);
  });

  testWidgets(
    'made busy by default and shown once; full on demand; a new one replaces it; removed',
    (tester) async {
      final repo = await _sheet(tester);
      expect(
        find.byKey(const ValueKey('me-calendar-feed-no-backend')),
        findsNothing,
      );
      await tester.tap(find.byKey(const ValueKey('me-calendar-feed-make')));
      await tester.pumpAndSettle();
      final first = _address(tester);
      expect(
        first,
        matches(
          RegExp(
            r'^webcal://abc\.supabase\.co/functions/v1/me-calendar-feed/[0-9a-f]{64}\.ics$',
          ),
        ),
      );
      expect((await repo.read()).detail, MeCalendarFeedDetail.busy);
      expect(
        (await repo.read()).busyLabel,
        'Busy',
        reason: 'the busy times carry the person\'s word',
      );
      expect(
        find.byKey(const ValueKey('me-calendar-feed-copy')),
        findsOneWidget,
      );

      // #4808 -- widening asks first: cancelled, nothing changes
      await tester.tap(find.text('Every date in full'));
      await _settle(tester);
      expect(find.text('Show every detail?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('me-calendar-feed-ask-cancel')));
      await _settle(tester);
      expect((await repo.read()).detail, MeCalendarFeedDetail.busy);

      await tester.tap(find.text('Every date in full'));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('me-calendar-feed-ask-confirm')));
      await _settle(tester);
      expect((await repo.read()).detail, MeCalendarFeedDetail.full);

      // a new address asks first: cancelled, the address stays
      await tester.tap(find.byKey(const ValueKey('me-calendar-feed-rotate')));
      await _settle(tester);
      expect(find.text('Make a new address?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('me-calendar-feed-ask-cancel')));
      await _settle(tester);
      expect(_address(tester), first);

      await tester.tap(find.byKey(const ValueKey('me-calendar-feed-rotate')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('me-calendar-feed-ask-confirm')));
      await _settle(tester);
      expect(
        _address(tester),
        isNot(first),
        reason: 'a new address replaces the old one',
      );
      expect(
        (await repo.read()).detail,
        MeCalendarFeedDetail.full,
        reason: 'and keeps what it shows',
      );

      // removing asks first: cancelled, the feed stays
      await tester.tap(find.byKey(const ValueKey('me-calendar-feed-revoke')));
      await _settle(tester);
      expect(find.text('Remove the address?'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('me-calendar-feed-ask-cancel')));
      await _settle(tester);
      expect((await repo.read()).active, isTrue);

      await tester.tap(find.byKey(const ValueKey('me-calendar-feed-revoke')));
      await _settle(tester);
      await tester.tap(find.byKey(const ValueKey('me-calendar-feed-ask-confirm')));
      await _settle(tester);
      expect((await repo.read()).active, isFalse);
      expect(
        find.byKey(const ValueKey('me-calendar-feed-address')),
        findsNothing,
      );
      expect(
        find.byKey(const ValueKey('me-calendar-feed-make')),
        findsOneWidget,
      );
    },
  );

  testWidgets('without a server the sheet says there is no address to copy', (
    tester,
  ) async {
    await _sheet(tester, backend: '');
    expect(
      find.byKey(const ValueKey('me-calendar-feed-no-backend')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('me-calendar-feed-make')));
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('me-calendar-feed-address')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('me-calendar-feed-active')),
      findsOneWidget,
    );
  });

  testWidgets(
    'the calendar saves the dates on screen as a file, and opens the address sheet',
    (tester) async {
      final saved = <String, Uint8List>{};
      final router = GoRouter(
        initialLocation: '/me/calendar',
        routes: [
          GoRoute(
            path: '/me/calendar',
            builder: (_, _) =>
                MeCalendarScreen(openBusiness: (_, _, _) async {}),
          ),
        ],
      );
      await pumpApp(
        tester,
        null,
        router: router,
        size: const Size(420, 1400),
        overrides: [
          clockProvider.overrideWithValue(FixedClock(_now)), realClockProvider.overrideWithValue(FixedClock(_now)),
          meCalendarRepositoryProvider.overrideWithValue(_Calendar()),
          meCalendarFeedRepositoryProvider.overrideWithValue(
            DemoMeCalendarFeedRepository(),
          ),
          fileDeliveryModeProvider.overrideWithValue(FileDeliveryMode.direct),
          typedFileSaverProvider.overrideWithValue(({
            required bytes,
            required fileName,
          }) async {
            saved[fileName] = bytes;
            return SavedFile('/downloads/$fileName');
          }),
        ],
      );
      await tester.pumpAndSettle();
      // the file and the address stand behind the three dots of the page
      await press(tester, find.byKey(const ValueKey('me-calendar-more')));
      await press(tester, find.byKey(const ValueKey('me-calendar-download')));
      expect(saved.keys, ['calendar-2026-05-13.ics']);
      expect(
        utf8.decode(saved.values.single).replaceAll('\r\n ', ''),
        contains('UID:${meCalendarUid(_items.first)}'),
      );
      await press(tester, find.byKey(const ValueKey('me-calendar-more')));
      await press(tester, find.byKey(const ValueKey('me-calendar-subscribe')));
      expect(find.byKey(const ValueKey('me-calendar-feed')), findsOneWidget);
    },
  );
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5224 -- the person's calendar is ordered and laid out on the person's own clock, whatever clock made a date (a
// business's time arrives as a TZDateTime in its zone); a date of a business on another clock also says its time
// there; two dates at one hour are told apart by their business, seen and read out.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/time/personal_day.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/domain/me_calendar_zone.dart';
import 'package:deskilo/features/me/presentation/desk/me_calendar_desk_grid.dart';
import 'package:deskilo/features/me/presentation/me_calendar_rows.dart';
import 'package:deskilo/features/me/providers/me_calendar_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

// A zone no test machine keeps (UTC+14): its clock always differs from the device's.
const _far = 'Pacific/Kiritimati';
const _format = AppFormat(locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24, timeZoneMode: TimeZoneMode.device);

MeCalendarItem _booking(String id, String businessId, String business, DateTime at, DateTime until) => MeCalendarItem(
      kind: MeCalendarKind.booking,
      id: id,
      businessId: businessId,
      business: business,
      member: true,
      at: at,
      until: until,
      title: 'Booking',
      state: 'confirmed',
      key: 'booking:$id',
    );

void main() {
  setUpAll(() async {
    tzdata.initializeTimeZones();
    await initializeDateFormatting();
  });

  group('the person\'s own clock, whatever made the date', () {
    test('a TZDateTime of another zone lands on the device clock, as its instant', () {
      final ny = tz.TZDateTime(tz.getLocation('America/New_York'), 2026, 5, 14, 13);
      final plain = DateTime.fromMicrosecondsSinceEpoch(ny.microsecondsSinceEpoch);
      expect(deviceWall(ny), plain);
      expect(personalDateOf(ny), DateTime(plain.year, plain.month, plain.day));
      expect(_format.time(ny), _format.time(plain), reason: 'never the zone package\'s own local zone');
    });

    test('across midnight and a DST change the day follows the instant', () {
      // 23:30 in New York on the night summer time ends is the next day on a clock ahead of it
      final late = tz.TZDateTime(tz.getLocation('America/New_York'), 2026, 11, 1, 23, 30);
      final plain = DateTime.fromMicrosecondsSinceEpoch(late.microsecondsSinceEpoch);
      expect(personalDateOf(late), DateTime(plain.year, plain.month, plain.day));
    });
  });

  group('a business on another clock says its time there', () {
    test('its hours on its own clock and the place the zone is named after', () {
      final at = tz.TZDateTime(tz.getLocation(_far), 2026, 5, 14, 13);
      final until = tz.TZDateTime(tz.getLocation(_far), 2026, 5, 14, 21);
      final site = meSiteTime(at, until, _far)!;
      expect(site.from, DateTime(2026, 5, 14, 13));
      expect(site.until, DateTime(2026, 5, 14, 21));
      expect(site.place, 'Kiritimati');
      expect(meSiteTime(at, null, 'America/Argentina/Buenos_Aires')?.place ?? 'Buenos Aires', 'Buenos Aires');
    });

    test('nothing when the business keeps the device clock, has no zone or an unknown one', () {
      final at = DateTime(2026, 5, 14, 13);
      // the zone of the device's own offset at that instant, named as the database names it
      final off = at.timeZoneOffset;
      final h = off.inHours;
      final device = off.inMinutes % 60 != 0 ? null : (h == 0 ? 'Etc/UTC' : 'Etc/GMT${h > 0 ? '-' : '+'}${h.abs()}');
      expect(meSiteTime(at, null, null), isNull);
      expect(meSiteTime(at, null, ''), isNull);
      expect(meSiteTime(at, null, 'Not/AZone'), isNull);
      if (device != null) expect(meSiteTime(at, null, device), isNull);
    });
  });

  for (final width in [360.0, 1366.0]) {
    testWidgets('two bookings at one hour are told apart; one on another clock says its time there ($width wide)',
        (tester) async {
      tester.view.physicalSize = Size(width, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final far = tz.getLocation(_far);
      final at = tz.TZDateTime(far, 2026, 5, 14, 13);
      final local = deviceWall(at);
      final market = _booking('b-1', 'ws-paris', 'Atelier du Marché', local, local.add(const Duration(hours: 5)));
      final island = _booking('b-2', 'ws-far', 'Island Cooperative', at, tz.TZDateTime(far, 2026, 5, 14, 21));
      await tester.pumpWidget(ProviderScope(
        overrides: [
          personalFormatProvider.overrideWithValue(_format),
          meCalendarZonesProvider.overrideWithValue(const {'ws-far': _far}),
        ],
        child: MaterialApp(
          locale: const Locale('en'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: ListView(children: [
              if (width >= 1000) ...[
                MeCalendarChip(item: market, color: Colors.teal, picked: false, onTap: () {}),
                MeCalendarChip(item: island, color: Colors.indigo, picked: false, onTap: () {}),
              ] else ...[
                MeCalendarRow(item: market, color: Colors.teal, onOpen: (_) {}),
                MeCalendarRow(item: island, color: Colors.indigo, onOpen: (_) {}),
              ],
            ]),
          ),
        ),
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('Atelier du Marché'), findsOneWidget);
      expect(find.textContaining('Island Cooperative'), findsOneWidget);
      expect(find.textContaining('13:00 – 21:00 in Kiritimati'), findsOneWidget, reason: 'its own clock, said');
      expect(find.textContaining('in Kiritimati'), findsOneWidget, reason: 'the business on the device clock says none');

      final spoken = tester.semantics.find(find.textContaining('Island Cooperative')).label;
      expect(spoken, contains(_format.time(at)));
      expect(spoken, contains('Island Cooperative'));
      expect(spoken, contains('13:00 – 21:00 in Kiritimati'));
      expect(spoken, contains('Booking'));
      expect(tester.takeException(), isNull);
    });
  }
}

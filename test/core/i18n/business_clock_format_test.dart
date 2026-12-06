// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4688 -- a class is shown at the hour it starts where it is held: a reader who chose the device's clock, on a device
// hours away from the business, still reads a session's time and day on the business's clock. The business here keeps
// Pacific/Kiritimati (UTC+14), a clock no test machine keeps, so the device's own clock would show another time.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() => initializeDateFormatting('en_GB'));

  testWidgets('a session time is on the business\'s clock whatever clock the reader chose', (tester) async {
    WorkspaceTime.install('Pacific/Kiritimati');
    addTearDown(WorkspaceTime.reset);
    // 17:30 UTC on Sunday 6 December is 07:30 on Monday 7 December in Kiritimati
    final startsAt = DateTime.utc(2026, 12, 6, 17, 30);
    late AppFormat business;
    late AppFormat reader;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appFormatProvider.overrideWithValue(
            const AppFormat(locale: 'en_GB', currencyCode: 'EUR', clock: ClockPref.h24, timeZoneMode: TimeZoneMode.device),
          ),
        ],
        child: Builder(
          builder: (context) {
            business = businessClockFormatOf(context);
            reader = appFormatOf(context);
            return const SizedBox();
          },
        ),
      ),
    );

    expect(business.time(startsAt), '07:30');
    expect(business.dates(DateShape.weekday).format(WorkspaceTime.wall(startsAt)), 'Mon');
    expect(business.shortDate(startsAt), contains('7 Dec'));
    expect(reader.time(startsAt), isNot('07:30'), reason: 'the reader\'s own choice still holds elsewhere');
    expect(business.clock, ClockPref.h24, reason: 'only the zone is the business\'s: the reader\'s clock style stays');
  });
}

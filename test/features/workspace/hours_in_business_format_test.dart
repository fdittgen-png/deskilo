// SPDX-License-Identifier: AGPL-3.0-or-later
//
// An hour is written on the clock the business chose, not on the one the language is used to: a business on 24 hours reads
// "14:30" in English too, one on 12 hours reads "2:30 PM" in French too. A meeting of a person is written on the person's own
// clock, whatever the business chose. Checked on the working day, the week of the set-up, the server's page and the form of a
// meeting, at a phone and at a desk width, in the five languages.
import 'package:deskilo/core/backend/backend_endpoint.dart';
import 'package:deskilo/core/demo/data/demo_me_meetings.dart';
import 'package:deskilo/core/demo/demo_fixture.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_controller.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/time/work_hours.dart';
import 'package:deskilo/features/me/application/me_meeting_commands.dart';
import 'package:deskilo/features/me/presentation/me_meeting_form.dart';
import 'package:deskilo/features/profile/presentation/widgets/server_facts_card.dart';
import 'package:deskilo/features/workspace/presentation/widgets/availability_tiles.dart';
import 'package:deskilo/features/workspace/presentation/widgets/setup_week_strip.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/pump_app.dart';

/// Half past two in the afternoon, and what the working day opens and closes at.
final _at = DateTime(2026, 7, 14, 14, 30);
const _day = WorkHours(startMinutes: 13 * 60 + 15, halfBoundaryMinutes: 15 * 60, endMinutes: 18 * 60 + 45, halfDayHours: 4, fullDayHours: 8);

AppFormat _format(Locale locale, ClockPref clock) => AppFormat(locale: '$locale', currencyCode: 'EUR', clock: clock);

/// [text] with plain spaces.
String _plain(String text) => text.replaceAll(RegExp('[\u00a0\u202f]'), ' ');

/// What the page says, one text a line.
List<String> _said(WidgetTester tester) => [for (final t in tester.widgetList<Text>(find.byType(Text))) _plain(t.data ?? '')];

void main() {
  for (final size in [const Size(390, 844), const Size(1280, 900)]) {
    for (final locale in AppLocalizations.supportedLocales) {
      for (final (clock, other) in [(ClockPref.h24, ClockPref.h12), (ClockPref.h12, ClockPref.h24)]) {
        final format = _format(locale, clock);
        // on 12 hours the language names the halves of the day
        String said(int hour, int minute) =>
            clock == ClockPref.h24 ? '$hour:$minute' : _plain(format.wallTime(DateTime(2026, 1, 1, hour, minute)));
        final where = 'on a ${clock.wire} clock at ${size.width.toInt()} px in $locale';

        testWidgets('the hours of the business $where', (tester) async {
          await pumpApp(
            tester,
            Scaffold(
              body: SingleChildScrollView(
                child: Column(
                  children: [
                    WorkTimeTile(keySuffix: 'start', title: 'Opens', minutes: 14 * 60 + 30, onTap: () {}),
                    const SetupWeekStrip(open: [1, 2], workHours: _day),
                    ServerFactsCard(endpoint: const BackendEndpoint('https://a.supabase.co', 'k'), isDefault: true, lastSuccessfulTest: _at),
                  ],
                ),
              ),
            ),
            size: size,
            locale: locale,
            overrides: [
              ...standardTestOverrides(pinFormats: false),
              appFormatProvider.overrideWithValue(format),
              personalFormatProvider.overrideWithValue(_format(locale, other)),
            ],
          );
          await tester.pumpAndSettle();
          final l10n = lookupAppLocalizations(locale);
          final texts = _said(tester);
          expect(texts, contains(said(14, 30)), reason: 'the hour the working day opens');
          expect(texts, contains(_plain(l10n.setupHoursRange(said(13, 15), said(18, 45)))), reason: 'the hours of a weekday');
          expect(texts, contains(_plain(l10n.backendLastOk(said(14, 30)))), reason: 'when the server last answered');
          expect(tester.takeException(), isNull);
        });

        testWidgets('the hours of a person\'s meeting $where, the business on the other clock', (tester) async {
          await pumpApp(
            tester,
            Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showMeMeetingForm(
                    context,
                    MeMeetingCommands(DemoMeMeetings(DemoFixture.build())),
                    now: () => _at,
                    span: (start: _at, end: _at.add(const Duration(hours: 1))),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
            size: size,
            locale: locale,
            overrides: [
              ...standardTestOverrides(pinFormats: false),
              appFormatProvider.overrideWithValue(_format(locale, other)),
              personalFormatProvider.overrideWithValue(format),
            ],
          );
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          final l10n = lookupAppLocalizations(locale);
          expect(_said(tester), containsAll([_plain(l10n.meMeetingStartsAt(said(14, 30))), _plain(l10n.meMeetingEndsAt(said(15, 30)))]));
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  test('English says the afternoon as PM on 12 hours', () {
    expect(_plain(_format(const Locale('en'), ClockPref.h12).wallTime(_at)), '2:30 PM');
  });
}

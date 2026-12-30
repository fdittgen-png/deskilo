// SPDX-License-Identifier: AGPL-3.0-or-later
//
// A test business on a chosen date says so wherever Me shows it: among the places, on Today, in the calendar; a business in real
// time says nothing, and the calendar saved as a file keeps no such words.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/features/me/domain/me_calendar.dart';
import 'package:deskilo/features/me/domain/personal_workspace_refs.dart';
import 'package:deskilo/features/me/presentation/me_calendar_board.dart';
import 'package:deskilo/features/me/presentation/me_calendar_item_peek.dart';
import 'package:deskilo/features/me/providers/personal_shell_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/mock_providers.dart';
import '../../helpers/no_my_sessions.dart';
import '../../helpers/pump_app.dart';
import 'me_app.dart';

const _home = '0ea54888-a3d7-441f-a025-ee4576cf2fa9';
const _runs = '00000000-0000-4000-8000-00002554c001';
const _tests = '00000000-0000-4000-8000-00002554c002';

/// Where the date of a test business stands.
final _moment = BusinessMoment(stood: DateTime.utc(2027, 3, 2, 9), heard: kTestNow);

/// Two places of the person: one that runs and a test business; their account names both.
({FakeWorkspaceRepository workspaces, PersonalWorkspaceRefs refs}) _places() {
  final repo = twoSpaces(serverDefault: null);
  repo.workspaces[0] = repo.workspaces[0].copyWith(networkId: '$_home:$_runs', environment: 'prod');
  repo.workspaces[1] = repo.workspaces[1].copyWith(networkId: '$_home:$_tests', environment: 'dev');
  return (
    workspaces: repo,
    refs: PersonalWorkspaceRefs.fromJson({
      'home': {'installation_id': _home},
      'refs': [
        for (final (id, name) in const [(_runs, 'Pézenas'), (_tests, 'Second Space')])
          {
            'network_id': '$_home:$id', 'hosted_here': true, 'label': name, 'status': 'active', 'freshness': 'local',
            'is_default': false, 'is_favorite': false, 'audience_fields': <String>[],
          },
      ],
    }),
  );
}

void main() {
  for (final (page, row) in [('/me/spaces', 'my-space-'), ('/me', 'my-space-row-')]) {
    testWidgets('on $page the test business says its date, the real one says none', (tester) async {
      final (:workspaces, :refs) = _places();
      final router = await pumpMeApp(
        tester,
        workspace: workspaces,
        me: FakeMeRepository()..workspaceRefs = refs,
        size: const Size(390, 3000),
        opensOnPlan: false,
        extraOverrides: [
          personalShellEnabledProvider.overrideWithValue(true), noMySessions,
          datedBusinessesProvider.overrideWithValue({workspaces.workspaces[1].id: _moment}),
        ],
      );
      await goTo(tester, router, page);
      Finder said(String id) =>
          find.descendant(of: find.byKey(ValueKey('$row$_home:$id')), matching: find.textContaining(RegExp('Date there: .*2027')));
      expect(said(_tests), findsOneWidget);
      expect(said(_runs), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  final booking = MeCalendarItem(
    kind: MeCalendarKind.booking, id: 'b', businessId: 'lab', business: 'Lab', member: true, at: DateTime(2027, 3, 3, 9),
    title: 'Desk 4', key: 'booking:b',
  );

  test('a date of the calendar says the date chosen there', () {
    const format = AppFormat(locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24);
    final l10n = lookupAppLocalizations(const Locale('en'));
    expect(meBoardItem(l10n, format, booking, dateThere: 'Date there: 2 Mar 2027').detail, 'Lab, Date there: 2 Mar 2027');
    expect(meBoardItem(l10n, format, booking).detail, 'Lab');
  });

  testWidgets('a date of the calendar, looked at, says the date chosen there', (tester) async {
    for (final dated in [<String, BusinessMoment>{}, {'lab': _moment}]) {
      await pumpApp(tester, Scaffold(body: MeCalendarItemPeek(item: booking)), overrides: [datedBusinessesProvider.overrideWithValue(dated)]);
      expect(find.byKey(const ValueKey('me-calendar-peek-date-there')), dated.isEmpty ? findsNothing : findsOneWidget);
    }
  });
}

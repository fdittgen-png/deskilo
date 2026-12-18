// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #5216 -- the timetable on a phone: Add a class has a footer of its own, so at the end of the list the last class's
// details and its archive button are clear of it, in French and German, at 320, 390 and 599 wide, with five and seven
// days of classes and with enlarged text; each of the two acts does only its own thing; the calendar button is named by
// where it leads.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/locale/locale_controller.dart';
import 'package:deskilo/features/sessions/domain/session_timetable.dart';
import 'package:deskilo/features/sessions/providers/session_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:timezone/timezone.dart' as tz;

import '../../helpers/mock_providers.dart';

Finder _key(String k) => find.byKey(ValueKey(k));

class _Chosen extends LocaleController {
  _Chosen(this.locale);
  final Locale locale;
  @override
  Future<Locale?> build() async => locale;
}

TimetableEntry _entry(String id, int weekday, {bool retired = false}) => TimetableEntry(
  id: id,
  serviceId: 'yoga',
  practitionerId: 'ana',
  roomId: 'room-1',
  weekday: weekday,
  startMinute: 18 * 60,
  durationMinutes: 60,
  capacity: 12,
  validFrom: DateTime(2026, 3, 2),
  retired: retired,
);

/// The timetable on a phone [width] wide in [locale], a class on each of the first [days] days.
Future<InMemorySessionTimetable> _pump(
  WidgetTester tester, {
  required double width,
  required Locale locale,
  int days = 5,
  bool retiredToo = false,
  double textScale = 1,
}) async {
  tester.view.physicalSize = Size(width, 844);
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final timetable = InMemorySessionTimetable(
    today: () => DateTime(2026, 3, 2),
    location: () => tz.UTC,
    entries: {
      'ws-1': [
        for (var d = 1; d <= days; d++) _entry('e-$d', d),
        if (retiredToo) _entry('e-old', 2, retired: true),
      ],
    },
  );
  final resources = InMemorySessionResources(
    offered: (_, _) async => true,
    rooms: {
      'ws-1': const [SessionRoom(id: 'room-1', name: 'Grande salle du premier étage', capacity: 14)],
    },
    practitioners: {
      'ws-1': const [SessionPractitioner(id: 'ana', displayName: 'Ana', serviceIds: {'yoga'})],
    },
  );
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        ...standardTestOverrides(sessionResources: resources, sessionTimetable: timetable),
        enabledFeaturesSyncProvider.overrideWithValue(WorkspaceFeature.values.toSet()),
        localeControllerProvider.overrideWith(() => _Chosen(locale)),
      ],
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/sessions/timetable'));
  await tester.pumpAndSettle();
  return timetable;
}

/// Scrolls the list to its end.
Future<void> _toEnd(WidgetTester tester) async {
  final list = find.descendant(of: find.byType(SingleChildScrollView), matching: find.byType(Scrollable)).first;
  final position = tester.state<ScrollableState>(list).position;
  position.jumpTo(position.maxScrollExtent);
  await tester.pumpAndSettle();
}

/// The last class's card and its archive button end above Add, and are not under it.
void _clearOfAdd(WidgetTester tester, String last, String reason) {
  final add = tester.getRect(_key('session-timetable-add'));
  final card = tester.getRect(_key('session-timetable-entry-$last'));
  final archive = tester.getRect(_key('session-timetable-retire-$last'));
  expect(card.bottom, lessThanOrEqualTo(add.top), reason: '$reason: the card ends above Add');
  expect(archive.overlaps(add), isFalse, reason: '$reason: the archive button is not under Add');
  final view = tester.view.physicalSize;
  expect(add.bottom, lessThanOrEqualTo(view.height), reason: '$reason: Add is on the screen');
}

void main() {
  for (final locale in const [Locale('fr'), Locale('de')]) {
    for (final width in const [320.0, 390.0, 599.0]) {
      for (final days in const [5, 7]) {
        testWidgets('#5216 ${locale.languageCode} at $width with $days days: the last class is clear of Add', (
          tester,
        ) async {
          await _pump(tester, width: width, locale: locale, days: days);
          await _toEnd(tester);
          _clearOfAdd(tester, 'e-$days', '${locale.languageCode} $width $days');
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('#5216 with enlarged text and a retired class, the archive section ends clear of Add', (tester) async {
    await _pump(tester, width: 320, locale: const Locale('de'), days: 7, retiredToo: true, textScale: 1.5);
    await _toEnd(tester);
    _clearOfAdd(tester, 'e-old', 'de 320 at 150 %');
    expect(tester.takeException(), isNull);
  });

  testWidgets('#5216 at the end of the list, archive retires only its class and Add opens only the sheet', (
    tester,
  ) async {
    final timetable = await _pump(tester, width: 390, locale: const Locale('fr'));
    await _toEnd(tester);
    await tester.tap(_key('session-timetable-retire-e-5'));
    await tester.pumpAndSettle();
    final stored = {for (final e in await timetable.entries('ws-1')) e.id: e.retired};
    expect(stored, {'e-1': false, 'e-2': false, 'e-3': false, 'e-4': false, 'e-5': true});
    expect(_key('session-timetable-save'), findsNothing, reason: 'archiving opens no sheet');

    await tester.tap(_key('session-timetable-add'));
    await tester.pumpAndSettle();
    expect(_key('session-timetable-save'), findsOneWidget, reason: 'Add opens the sheet');
    expect(
      (await timetable.entries('ws-1')).where((e) => e.retired).map((e) => e.id),
      ['e-5'],
      reason: 'Add retires nothing',
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('#5216 the calendar button is named by where it leads, and the desk board keeps its own Add', (
    tester,
  ) async {
    await _pump(tester, width: 1366, locale: const Locale('de'));
    final l10n = lookupAppLocalizations(const Locale('de'));
    expect(find.byTooltip(l10n.sessionTimetableOpenCalendar), findsOneWidget);
    expect(find.byTooltip(l10n.sessionTimetableTitle), findsNothing);
    expect(_key('session-timetable-add'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(_key('session-timetable-column-1'), findsOneWidget, reason: 'the week board at the desk');
    expect(tester.takeException(), isNull);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What the pages say about a closure day: a public holiday by its name in the reader's language, a typed reason as it was
// typed, and a day that is closed already in words of its own.
import 'dart:async';

import 'package:deskilo/app/app.dart';
import 'package:deskilo/core/demo/data/demo_public_holidays.dart';
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/l10n/closure_reason_words.dart';
import 'package:deskilo/core/time/clock.dart';
import 'package:deskilo/core/ui/board/board_words.dart';
import 'package:deskilo/features/mcp/presentation/mcp_setup_change_text.dart';
import 'package:deskilo/features/workspace/domain/closure_day.dart';
import 'package:deskilo/features/workspace/domain/public_holidays.dart';
import 'package:deskilo/features/workspace/presentation/config_pdf_lines.dart';
import 'package:deskilo/features/workspace/presentation/widgets/holiday_import_review.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';

import '../../helpers/mock_providers.dart';

/// The general failure, which none of these cases may say.
const _general = 'Something went wrong. Please try again.';

/// Opens the availability page of [workspace] on 1 June 2026.
Future<void> _open(WidgetTester tester, FakeWorkspaceRepository workspace) async {
  await tester.binding.setSurfaceSize(const Size(800, 2900));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    ProviderScope(
      overrides: standardTestOverrides(workspace: workspace, clock: FixedClock(DateTime.utc(2026, 6, 1, 10))),
      child: const DeskiloApp(),
    ),
  );
  await tester.pumpAndSettle();
  unawaited(GoRouter.of(tester.element(find.byType(Scaffold).first)).push('/availability'));
  await tester.pumpAndSettle();
}

/// Presses the row [key] of the page.
Future<void> _press(WidgetTester tester, String key) async {
  await tester.ensureVisible(find.byKey(ValueKey(key)));
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
}

/// A closure day of the business on [day].
ClosureDay _closed(String id, DateTime day, String reason) =>
    ClosureDay(id: id, workspaceId: 'ws-1', day: day, reason: reason);

void main() {
  testWidgets('the list names a public holiday and shows a typed reason as typed', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace()
      ..closureDays.addAll([
        _closed('c1', DateTime(2027, 3, 29), 'easterMonday'),
        _closed('c2', DateTime(2027, 5), 'labourday'),
      ]);
    await _open(tester, workspace);
    expect(find.text('Easter Monday'), findsOneWidget);
    expect(find.text('easterMonday'), findsNothing);
    expect(find.text('labourday'), findsOneWidget, reason: 'typed by a person');
  });

  test('every key of the calendars has a name in every language', () {
    for (final locale in AppLocalizations.supportedLocales) {
      final l10n = lookupAppLocalizations(locale);
      for (final day in [...demoPublicHolidays('FR', 2027), ...demoPublicHolidays('DE', 2027)]) {
        expect(closureReasonText(l10n, day.key), isNot(day.key), reason: '${locale.languageCode} ${day.key}');
      }
      expect(closureReasonText(l10n, 'Labour Day at noon'), 'Labour Day at noon');
      expect(closureReasonText(l10n, ''), '');
    }
  });

  test('the printed configuration, the boards, the import and an assistant name the holiday', () async {
    await initializeDateFormatting('fr');
    final l10n = lookupAppLocalizations(const Locale('fr'));
    final format = AppFormat.fallback.copyWith(locale: 'fr');
    expect(configClosures(l10n, 'fr', [_closed('c1', DateTime(2027, 5), 'labourDay')]).single, endsWith(l10n.holidayLabourDay));
    expect(
      AppBoardWords(l10n, format, const DefaultMaterialLocalizations()).closedOn('labourDay'),
      l10n.calendarClosedDayReason(l10n.holidayLabourDay),
    );
    expect(
      holidayOriginLabel(
        (day: DateTime(2027, 5), key: 'Fête du Travail', locked: false, origin: HolidayOrigin.changed, previous: 'labourDay'),
        l10n,
      ),
      l10n.holidayImportOriginChanged(l10n.holidayLabourDay),
    );
    expect(
      McpSetupChangeText(l10n, format).change(const {'kind': 'closure_days', 'reason': 'labourDay'}),
      l10n.mcpConfirmClosureReason(l10n.holidayLabourDay),
    );
  });

  testWidgets('a day that is closed already is said to be, and stays as it is', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace()..closureDays.add(_closed('c1', DateTime(2026, 6), 'Deep clean'));
    await _open(tester, workspace);
    await _press(tester, 'availability-add-closure');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Again');
    await _press(tester, 'availability-save');
    expect(find.textContaining('is already a closure day.'), findsOneWidget);
    expect(find.text(_general), findsNothing);
    expect(workspace.closureDays.single.reason, 'Deep clean');

    // another day can be added right after
    workspace.closureDays.clear();
    await _press(tester, 'availability-add-closure');
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Again');
    await _press(tester, 'availability-save');
    expect(workspace.closureDays.single.reason, 'Again');
  });

  testWidgets('adding the public holidays leaves the days that are there and says how many of each', (tester) async {
    final workspace = FakeWorkspaceRepository.withWorkspace(featureFlags: const {'publicHolidays': true})
      ..closureDays.add(_closed('c1', DateTime(2026, 12, 25), 'Closed all week'));
    await _open(tester, workspace);
    await _press(tester, 'availability-public-holidays');
    expect(find.text('Already a closure day'), findsOneWidget);
    await _press(tester, 'holidays-confirm');
    expect(
      find.text('8 closure days created. 1 was there already and stays as it is.'),
      findsOneWidget,
    );
    expect(workspace.closureDays, hasLength(9));
    expect(workspace.closureDays.singleWhere((c) => c.day == DateTime(2026, 12, 25)).reason, 'Closed all week');
    expect(find.text('Good Friday'), findsOneWidget);
  });

  test('the days of a Demo year are those of the calendar', () {
    expect(easterSunday(2027), DateTime(2027, 3, 28));
    expect([for (final HolidayDay(:day) in demoPublicHolidays('FR', 2026)) day].take(4), [
      DateTime(2026),
      DateTime(2026, 4, 6),
      DateTime(2026, 5),
      DateTime(2026, 5, 8),
    ]);
  });
}

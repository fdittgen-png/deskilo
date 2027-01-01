// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The decisions above a calendar that has no tab for them: approvals that could not be read are said, never shown as
// nothing to decide.
import 'package:deskilo/app/shell/shell_destinations.dart';
import 'package:deskilo/features/events/presentation/widgets/calendar_decisions.dart';
import 'package:deskilo/features/events/providers/event_providers.dart';
import 'package:deskilo/features/workspace/domain/workspace_feature.dart';
import 'package:deskilo/features/workspace/providers/workspace_providers.dart';
import 'package:deskilo/l10n/app_localizations_en.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/pump_app.dart';

final _en = AppLocalizationsEn();

const _onCalendar = {WorkspaceFeature.calendarTab, WorkspaceFeature.calendarValidations};

void main() {
  test('the decisions live on the calendar with these features', () {
    expect(decisionSignalOnCalendar(_onCalendar), isTrue);
  });

  testWidgets('approvals that could not be read say so with Retry, and Retry reads them again', (tester) async {
    var reads = 0;
    await pumpApp(
      tester,
      const Scaffold(body: CalendarDecisions()),
      overrides: [
        enabledFeaturesSyncProvider.overrideWithValue(_onCalendar),
        myPendingEventsProvider.overrideWith((ref) async {
          reads++;
          if (reads == 1) throw StateError('the server did not answer');
          return const [];
        }),
      ],
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('read-failure')), findsOneWidget);
    expect(find.textContaining(_en.readStateFailed), findsOneWidget);
    await tester.tap(find.text(_en.commonRetry));
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(find.byKey(const ValueKey('read-failure')), findsNothing);
  });
}

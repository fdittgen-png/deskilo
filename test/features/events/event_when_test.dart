// SPDX-License-Identifier: AGPL-3.0-or-later
//
// The time an alert gives for what is asked: whoever decides about three weeks away has to read three weeks.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/core/i18n/format_prefs.dart';
import 'package:deskilo/core/time/workspace_time.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_when.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const format = AppFormat(
    locale: 'en_US', currencyCode: 'EUR', clock: ClockPref.h24, weekStart: WeekStartPref.monday,
  );
  final asked = DateTime.utc(2031, 7, 1, 8);

  /// What the alert says between the days and when it was asked, for a time on the clock in Paris.
  String when(DateTime starts, DateTime ends) => eventWhen(
    WorkspaceEvent(
      id: 'e', workspaceId: 'w', type: EventType.memberAbsence, action: EventAction.created, actorMemberId: 'ann', subjectMemberId: 'ann',
      payload: {'starts_at': starts.toUtc().toIso8601String(), 'ends_at': ends.toUtc().toIso8601String()},
      status: EventStatus.pending, createdAt: asked,
    ),
    format,
    now: asked,
  ).split(' · ').first;

  setUp(() => WorkspaceTime.install('Europe/Paris'));
  tearDown(() => WorkspaceTime.install(null));

  test('whole days are said as days, the last one that is taken too', () {
    expect(when(WorkspaceTime.at(2031, 8, 1), WorkspaceTime.at(2031, 9, 1)), 'Fri, Aug 1 – Sun, Aug 31');
    expect(when(WorkspaceTime.at(2031, 8, 1), WorkspaceTime.at(2031, 8, 2)), 'Fri, Aug 1');
  });

  test('a time that ends on a later day says that day as well', () {
    expect(when(WorkspaceTime.at(2031, 8, 1, 14), WorkspaceTime.at(2031, 8, 3, 10)), 'Fri, Aug 1 14:00 – Sun, Aug 3 10:00');
  });

  test('hours of one day stay as they are, also until midnight', () {
    expect(when(WorkspaceTime.at(2031, 8, 1, 9), WorkspaceTime.at(2031, 8, 1, 12)), 'Fri, Aug 1 09:00–12:00');
    expect(when(WorkspaceTime.at(2031, 8, 1, 20), WorkspaceTime.at(2031, 8, 2)), 'Fri, Aug 1 20:00–00:00');
  });
}

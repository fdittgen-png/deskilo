// SPDX-License-Identifier: AGPL-3.0-or-later
//
// Invariant: the notice that a member left says who and how many bookings were ahead, leads to the person, waits for nobody and is
// for those who manage the members.
import 'package:deskilo/core/demo/data/event_visibility.dart';
import 'package:deskilo/core/i18n/money_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_destination.dart';
import 'package:deskilo/features/events/presentation/event_lines.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// The notice as the server writes it, with [bookings] still ahead.
WorkspaceEvent _left(int bookings) => WorkspaceEvent(
  id: 'e-1',
  workspaceId: 'ws',
  type: EventType.fromDb('member_left'),
  action: EventAction.created,
  actorMemberId: 'm-1',
  subjectMemberId: 'm-1',
  payload: {'bookings': bookings},
  status: EventStatus.applied,
  createdAt: DateTime.utc(2027),
);

/// Its line in [language].
String _line(String language, int bookings) => eventLine(
  lookupAppLocalizations(Locale(language)),
  _left(bookings),
  const {'m-1': 'Tom'},
  const {},
  MoneyFormat('EUR', locale: null),
);

void main() {
  test('the line says who left and how many bookings were ahead', () {
    expect(_line('en', 0), 'Tom left.');
    expect(_line('en', 1), 'Tom left. 1 booking was still ahead.');
    expect(_line('en', 2), 'Tom left. 2 bookings were still ahead.');
    for (final language in const ['de', 'fr', 'es', 'it']) {
      expect(_line(language, 0), allOf(contains('Tom'), isNot(contains('0'))));
      expect(_line(language, 3), allOf(contains('Tom'), contains('3')));
    }
  });

  test('it leads to the person, asks nobody and is for who manages the members', () {
    expect(eventDestination(_left(1)), '/members/m-1');
    expect(_left(1).isPending, isFalse);
    expect(eventTypeViewPermissions('member_left').map((p) => p.name), ['manageMembers']);
  });
}

// SPDX-License-Identifier: AGPL-3.0-or-later
//
// What a person reads when the desk moved their booking: who did it, and the place and the times before and now.
import 'package:deskilo/core/i18n/app_format.dart';
import 'package:deskilo/features/events/domain/workspace_event.dart';
import 'package:deskilo/features/events/presentation/event_booking_changed_line.dart';
import 'package:deskilo/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

/// A change of Léa's booking by [actor]: seat 11 in the morning before, seat 12 from ten to two now.
WorkspaceEvent _change({String actor = 'flo', Map<String, dynamic>? before}) => WorkspaceEvent(
  id: 'e1',
  workspaceId: 'ws-1',
  type: EventType.reservation,
  action: EventAction.modified,
  actorMemberId: actor,
  subjectMemberId: 'lea',
  payload: {
    'seat_id': 's12',
    'starts_at': '2026-12-30T10:00:00Z',
    'ends_at': '2026-12-30T14:00:00Z',
    'moved_from': ?before,
  },
  status: EventStatus.applied,
  createdAt: DateTime.utc(2026, 12, 29),
);

/// Where the booking stood.
const _before = {'seat_id': 's11', 'starts_at': '2026-12-30T08:00:00Z', 'ends_at': '2026-12-30T12:00:00Z'};

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));
  const format = AppFormat(locale: 'en', currencyCode: 'EUR');
  String? line(WorkspaceEvent event, [Map<String, String> places = const {'s11': 'Seat 11', 's12': 'Seat 12'}]) =>
      bookingChangedLine(l10n, event, 'Flo', places, format);

  setUpAll(() => initializeDateFormatting('en'));

  test('the place and the times before and now are named', () {
    final said = line(_change(before: _before))!;
    expect(said, startsWith('Flo changed a booking: Seat 11, '));
    expect(said.split(' is now ').last, startsWith('Seat 12, '));
    final parts = said.split(' is now ');
    expect(parts.first.split(', ').last, isNot(parts.last.split(', ').last), reason: 'the hours differ');
  });

  test('a place without a name leaves the times', () {
    expect(line(_change(before: _before), const {}), isNot(contains('Seat')));
  });

  test('a change by the person themselves, or one that does not say what was before, keeps the ordinary line', () {
    expect(line(_change(actor: 'lea', before: _before)), isNull);
    expect(line(_change()), isNull);
  });
}
